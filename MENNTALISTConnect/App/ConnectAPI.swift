import Foundation
import Combine
import CryptoKit
import Security

struct PanelState: Decodable {
    let armed: Bool?
    let busy: Bool?
    let expires: Double?
    let message: String?
    let error: Bool?
    let template: String?
    let mode: String?
    let lastValue: String?
    let lastAt: Double?
    let lastEvent: Int?
    let source: String?
    let lastDuration: Double?
    let lastTimings: [String: Double]?
    let vkAuth: String?
    let vkAuthAt: Double?
    let now: Double?
    let version: String?
    let pollInterval: Double?

    enum CodingKeys: String, CodingKey {
        case armed, busy, expires, message, error, template, mode, source, now, version
        case lastValue = "last_value"
        case lastAt = "last_at"
        case lastEvent = "last_event"
        case lastDuration = "last_duration"
        case lastTimings = "last_timings"
        case vkAuth = "vk_auth"
        case vkAuthAt = "vk_auth_at"
        case pollInterval = "poll_interval"
    }

    var isArmed: Bool { armed ?? false }
    var isBusy: Bool { busy ?? false }
}

private struct PairResponse: Decodable {
    let token: String
}

private struct ServerError: Decodable {
    let error: String?
}

private enum ConnectError: LocalizedError {
    case invalidResponse
    case http(Int, String)
    case missingToken
    case missingFingerprint

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Сервер вернул некорректный ответ."
        case let .http(code, message):
            return message.isEmpty ? "Ошибка сервера (\(code))." : message
        case .missingToken:
            return "Нет ключа привязки. Выпусти новый код на VPS."
        case .missingFingerprint:
            return "Сначала проверь сертификат сервера."
        }
    }
}

final class PinnedServerTrustDelegate: NSObject, URLSessionTaskDelegate {
    var onObservedFingerprint: ((String) -> Void)?
    var onPinMismatch: (() -> Void)?

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              challenge.protectionSpace.host == PanelConfiguration.host,
              challenge.protectionSpace.port == PanelConfiguration.port,
              let trust = challenge.protectionSpace.serverTrust,
              let certificate = SecTrustGetCertificateAtIndex(trust, 0) else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        let certificateData = SecCertificateCopyData(certificate) as Data
        let digest = SHA256.hash(data: certificateData)
        let fingerprint = digest.map { String(format: "%02X", $0) }.joined(separator: ":")
        DispatchQueue.main.async { [weak self] in
            self?.onObservedFingerprint?(fingerprint)
        }

        let expected = KeychainStore.read("server-fingerprint")
        guard let expected, Self.normalized(expected) == Self.normalized(fingerprint) else {
            if KeychainStore.read("server-fingerprint") != nil {
                DispatchQueue.main.async { [weak self] in self?.onPinMismatch?() }
            }
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    // Never redirect a request carrying a pairing code or bearer token.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    private static func normalized(_ value: String) -> String {
        value.uppercased().filter { $0.isHexDigit }
    }
}

@MainActor
final class ConnectModel: ObservableObject {
    @Published var state: PanelState?
    @Published var isLoading = false
    @Published var isConnected = false
    @Published var isPaired = false
    @Published var pairingCode = ""
    @Published var observedFingerprint: String?
    @Published var pinnedFingerprint: String?
    @Published var pinMismatch = false
    @Published var errorMessage: String?
    @Published var noticeMessage: String?
    @Published var template = PanelConfiguration.defaultTemplate
    @Published var mode = "once"
    @Published var actionInProgress = false

    private let trustDelegate = PinnedServerTrustDelegate()
    private var session: URLSession!
    private var deviceToken: String?
    private var hasLoadedInitialState = false

    init() {
        pinnedFingerprint = KeychainStore.read("server-fingerprint")
        deviceToken = KeychainStore.read("device-token")
        isPaired = deviceToken != nil && pinnedFingerprint != nil
        trustDelegate.onObservedFingerprint = { [weak self] fingerprint in
            self?.observedFingerprint = fingerprint
            if self?.pinnedFingerprint == nil {
                self?.errorMessage = nil
            }
        }
        trustDelegate.onPinMismatch = { [weak self] in
            self?.errorMessage = "Сертификат сервера изменился. Не подтверждай подключение, пока не сверишь новый отпечаток с VPS."
            self?.pinMismatch = true
            self?.isConnected = false
        }
        resetSession()
    }

    private func resetSession() {
        session?.finishTasksAndInvalidate()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.timeoutIntervalForRequest = 18
        configuration.timeoutIntervalForResource = 25
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration, delegate: trustDelegate, delegateQueue: nil)
    }

    func bootstrap() async {
        isLoading = true
        errorMessage = nil
        if pinnedFingerprint == nil || deviceToken == nil {
            await probeServer()
        } else {
            await refresh()
        }
        isLoading = false
    }

    func probeServer() async {
        do {
            _ = try await request(path: "/api/ping", method: "GET", body: nil, authenticated: false)
            isConnected = true
            errorMessage = nil
        } catch {
            isConnected = false
            if pinnedFingerprint != nil || observedFingerprint == nil {
                errorMessage = diagnostic(error)
            }
        }
    }

    func trustCertificateAndPair() async {
        guard let fingerprint = observedFingerprint else {
            errorMessage = ConnectError.missingFingerprint.localizedDescription
            return
        }
        guard !pairingCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Введи одноразовый код привязки, который показал установщик на VPS."
            return
        }

        guard KeychainStore.save(fingerprint, account: "server-fingerprint") else {
            errorMessage = "Не удалось сохранить отпечаток сертификата в Keychain."
            return
        }
        pinnedFingerprint = fingerprint
        pinMismatch = false
        errorMessage = nil
        await pairDevice()
    }

    func pairDevice() async {
        guard pinnedFingerprint != nil else {
            errorMessage = ConnectError.missingFingerprint.localizedDescription
            return
        }
        let code = pairingCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else {
            errorMessage = "Введи одноразовый код привязки с VPS."
            return
        }
        guard !pinMismatch else { return }
        // Force a new TLS handshake after the initially rejected trust challenge.
        resetSession()
        isLoading = true
        errorMessage = nil
        do {
            let body = try JSONSerialization.data(withJSONObject: ["code": code])
            let data = try await request(path: "/api/pair", method: "POST", body: body, authenticated: false)
            let response = try JSONDecoder().decode(PairResponse.self, from: data)
            deviceToken = response.token
            guard KeychainStore.save(response.token, account: "device-token") else {
                throw NSError(domain: "MENNTALISTKeychain", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось сохранить защищённый ключ в Keychain."])
            }
            pairingCode = ""
            isPaired = true
            isConnected = true
            noticeMessage = "Устройство привязано. Защищённая сессия сохранена на iPhone."
            await refresh()
        } catch {
            errorMessage = diagnostic(error)
            isConnected = false
        }
        isLoading = false
    }

    func refresh() async {
        guard isPaired, deviceToken != nil else { return }
        do {
            let data = try await request(path: "/api/state", method: "GET", body: nil, authenticated: true)
            let snapshot = try JSONDecoder().decode(PanelState.self, from: data)
            state = snapshot
            pinMismatch = false
            isConnected = true
            errorMessage = nil
            if !hasLoadedInitialState {
                template = snapshot.template ?? template
                mode = snapshot.mode ?? mode
                hasLoadedInitialState = true
            }
        } catch {
            isConnected = false
            if let apiError = error as? ConnectError, case .http(401, _) = apiError {
                deviceToken = nil
                KeychainStore.delete("device-token")
                isPaired = false
                errorMessage = "Привязка устройства отозвана. Введи новый одноразовый код с VPS."
            } else {
                errorMessage = diagnostic(error)
            }
        }
    }

    func arm() async {
        guard template.contains("{value}") else {
            errorMessage = "В шаблоне обязательно должен быть маркер {value}."
            return
        }
        await sendAction([
            "action": "arm",
            "template": template,
            "mode": mode
        ])
    }

    func stop() async {
        await sendAction(["action": "stop"])
    }

    func restore() async {
        await sendAction(["action": "restore"])
    }

    func runPollingLoop() async {
        while !Task.isCancelled {
            if isPaired { await refresh() }
            try? await Task.sleep(nanoseconds: 2_000_000_000)
        }
    }

    private func sendAction(_ payload: [String: Any]) async {
        actionInProgress = true
        errorMessage = nil
        do {
            let body = try JSONSerialization.data(withJSONObject: payload)
            let data = try await request(path: "/api/action", method: "POST", body: body, authenticated: true)
            state = try JSONDecoder().decode(PanelState.self, from: data)
            isConnected = true
            hasLoadedInitialState = true
            noticeMessage = state?.message
        } catch {
            errorMessage = diagnostic(error)
        }
        actionInProgress = false
    }

    private func diagnostic(_ error: Error) -> String {
        if pinMismatch { return "Отпечаток сертификата изменился. Подключение заблокировано." }
        let e = error as NSError
        if e.domain == NSURLErrorDomain {
            return "Ошибка соединения (\(e.code)): \(e.localizedDescription)"
        }
        return error.localizedDescription
    }

    private func request(path: String, method: String, body: Data?, authenticated: Bool) async throws -> Data {
        var request = URLRequest(url: URL(string: path, relativeTo: PanelConfiguration.baseURL)!.absoluteURL)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if authenticated {
            guard let token = deviceToken else { throw ConnectError.missingToken }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        return try await withCheckedThrowingContinuation { continuation in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let response = response as? HTTPURLResponse else {
                    continuation.resume(throwing: ConnectError.invalidResponse)
                    return
                }
                let payload = data ?? Data()
                guard (200...299).contains(response.statusCode) else {
                    let message = (try? JSONDecoder().decode(ServerError.self, from: payload).error) ?? ""
                    continuation.resume(throwing: ConnectError.http(response.statusCode, message))
                    return
                }
                continuation.resume(returning: payload)
            }.resume()
        }
    }
}
