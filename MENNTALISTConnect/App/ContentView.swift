import SwiftUI

struct ContentView: View {
    @StateObject private var model = ConnectModel()
    @State private var showRestoreConfirmation = false

    private let accent = Color(red: 0.91, green: 0.10, blue: 0.22)
    private let background = Color(red: 0.035, green: 0.035, blue: 0.045)
    private let card = Color(red: 0.095, green: 0.095, blue: 0.115)

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            RadialGradient(
                colors: [accent.opacity(0.10), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 460
            )
            .ignoresSafeArea()

            if model.isPaired {
                dashboard
            } else {
                pairingScreen
            }
        }
        .tint(accent)
        .preferredColorScheme(.dark)
        .task {
            await model.bootstrap()
            await model.runPollingLoop()
        }
        .alert("Восстановить обычный статус?", isPresented: $showRestoreConfirmation) {
            Button("Отмена", role: .cancel) { }
            Button("Восстановить", role: .destructive) {
                Task { await model.restore() }
            }
        } message: {
            Text("MENNTALIST Connect вернёт сохранённый обычный текст статуса ВКонтакте.")
        }
    }

    private var brandHeader: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 0) {
                    Text("ME")
                        .foregroundStyle(.white)
                    Text("NN")
                        .foregroundStyle(accent)
                    Text("TALIST")
                        .foregroundStyle(.white)
                }
                .font(.system(size: 23, weight: .black, design: .rounded))
                .tracking(-0.7)

                Text("C O N N E C T")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .tracking(2.8)
                    .foregroundStyle(.white.opacity(0.58))
            }
            Spacer()
            Text("NATIVE 2.0.2")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .tracking(0.7)
                .foregroundStyle(.white.opacity(0.62))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.045), in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.10), lineWidth: 1))
        }
        .padding(.bottom, 7)
    }

    private var dashboard: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 15) {
                brandHeader

                statusCard
                lastValueCard
                settingsCard
                actionButtons

                HStack(spacing: 6) {
                    Circle().fill(model.isConnected ? Color.green : Color.red).frame(width: 6, height: 6)
                    Text("VPS  \(PanelConfiguration.host):\(PanelConfiguration.port)")
                    Spacer()
                    Text("API · TLS PINNING")
                }
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.42))
                .padding(.horizontal, 4)
                .padding(.top, 1)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .refreshable { await model.refresh() }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Предсказание VK")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text("My Password X → Inject → ВКонтакте")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.62))
                }
                Spacer(minLength: 8)
                statusIndicator
            }

            Rectangle().fill(.white.opacity(0.10)).frame(height: 1)

            Text(model.state?.message ?? "Ожидаем состояние сервера…")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle((model.state?.error ?? false) ? accent : .white.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Rectangle().fill(.white.opacity(0.08)).frame(height: 1)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Авторизация VK")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.65))
                    if let checked = model.state?.vkAuthAt {
                        Text("Последняя проверка: \(dateString(checked))")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    } else {
                        Text("Статус из серверной панели")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                Spacer()
                authIndicator
            }

            if let expires = model.state?.expires, (model.state?.armed ?? false) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                    Text("Осталось: \(remainingTime(expires))")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
            }

            if let error = model.errorMessage {
                Text(error)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let notice = model.noticeMessage, model.errorMessage == nil {
                Text(notice)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.green.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(17)
        .background(card, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(.white.opacity(0.085), lineWidth: 1))
    }

    private var statusIndicator: some View {
        let isBusy = model.state?.isBusy ?? false
        let isArmed = model.state?.isArmed ?? false
        let color: Color = isBusy ? .orange : (isArmed ? .green : accent)
        let label = isBusy ? "Публикация" : (isArmed ? "Активен" : "Выключен")
        return HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
                .shadow(color: color.opacity(0.55), radius: 6)
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
        }
    }

    private var authIndicator: some View {
        let auth = model.state?.vkAuth?.lowercased()
        let color: Color = auth == "authorized" ? .green : (auth == "unauthorized" ? accent : .gray)
        let title = auth == "authorized" ? "Авторизован" : (auth == "unauthorized" ? "Нет авторизации" : "Не проверена")
        return HStack(spacing: 7) {
            Circle().fill(color).frame(width: 8, height: 8)
                .shadow(color: color.opacity(0.45), radius: 5)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
        }
    }

    private var lastValueCard: some View {
        VStack(spacing: 8) {
            Text("ПОСЛЕДНЕЕ ОПУБЛИКОВАННОЕ ЗНАЧЕНИЕ")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .tracking(1.15)
                .foregroundStyle(.white.opacity(0.54))

            Text(model.state?.lastValue ?? "—")
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .tracking(5)
                .foregroundStyle(accent)
                .contentTransition(.numericText())
                .minimumScaleFactor(0.7)

            if let lastAt = model.state?.lastAt {
                Text(dateString(lastAt))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            } else {
                Text("Публикаций пока нет")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }

            if let duration = model.state?.lastDuration {
                Text("Полный цикл: \(duration, specifier: "%.1f") с")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }

            if let timings = model.state?.lastTimings, !timings.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(timings.keys.sorted(), id: \.self) { key in
                            if let value = timings[key] {
                                Text("\(timingTitle(key)): \(value, specifier: "%.1f") с")
                                    .font(.system(size: 9, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Color.black.opacity(0.30), in: Capsule())
                                    .overlay(Capsule().stroke(.white.opacity(0.08), lineWidth: 1))
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 19)
        .padding(.horizontal, 15)
        .background(card, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(.white.opacity(0.085), lineWidth: 1))
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Настройки сеанса")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 6) {
                Text("Источник данных")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.60))
                HStack(spacing: 9) {
                    Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                        .foregroundStyle(accent)
                    Text("My Password X → Inject")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
                .padding(13)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 13))
                .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.09), lineWidth: 1))
                Text("Новое значение берётся автоматически из поля value в Inject.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.48))
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("Режим")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.60))
                Picker("Режим", selection: $model.mode) {
                    Text("Однократный").tag("once")
                    Text("Повторный").tag("repeat")
                }
                .pickerStyle(.segmented)
                .disabled(model.state?.isArmed == true || model.state?.isBusy == true)
            }

            VStack(alignment: .leading, spacing: 7) {
                Text("Шаблон статуса")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.60))
                TextEditor(text: $model.template)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 82, maxHeight: 110)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.10), lineWidth: 1))
                    .disabled(model.state?.isArmed == true || model.state?.isBusy == true)
                Text("Вставь {value} в место, где должно появиться число из Inject.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.48))
            }
        }
        .padding(17)
        .background(card, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(.white.opacity(0.085), lineWidth: 1))
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 9) {
                Button {
                    Task { await model.arm() }
                } label: {
                    HStack(spacing: 8) {
                        if model.actionInProgress { ProgressView().tint(.white) }
                        else { Image(systemName: "play.fill") }
                        Text("Включить")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 51)
                    .background(accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .disabled(model.actionInProgress || model.state?.isArmed == true || model.state?.isBusy == true)
                .opacity((model.state?.isArmed == true || model.state?.isBusy == true) ? 0.42 : 1)

                Button {
                    Task { await model.stop() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "stop.fill")
                        Text("Выключить")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(maxWidth: .infinity)
                    .frame(height: 51)
                    .background(Color.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(.white.opacity(0.07), lineWidth: 1))
                }
                .disabled(model.actionInProgress || (model.state?.isArmed != true && model.state?.isBusy != true))
                .opacity((model.state?.isArmed != true && model.state?.isBusy != true) ? 0.38 : 1)
            }

            Button {
                showRestoreConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.uturn.backward")
                    Text("Восстановить обычный статус")
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.72))
                .frame(maxWidth: .infinity)
                .frame(height: 45)
                .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.09), lineWidth: 1))
            }
            .disabled(model.actionInProgress || model.state?.isBusy == true)
        }
    }

    private var pairingScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                brandHeader
                    .padding(.top, 16)

                Spacer(minLength: 24)

                Image(systemName: "server.rack")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(accent)
                    .padding(.bottom, 3)

                VStack(spacing: 8) {
                    Text("ПОДКЛЮЧЕНИЕ К VPS")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .tracking(1.5)
                        .foregroundStyle(.white)
                    Text("MENNTALIST Connect работает напрямую с сервером. Сайт и домен не используются.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.62))
                        .multilineTextAlignment(.center)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("АДРЕС СЕРВЕРА")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1.1)
                            .foregroundStyle(.white.opacity(0.48))
                        Spacer()
                        Text("DIRECT IP")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.green)
                    }
                    Text("\(PanelConfiguration.host):\(PanelConfiguration.port)")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)

                    Rectangle().fill(.white.opacity(0.09)).frame(height: 1)

                    if let fingerprint = model.observedFingerprint {
                        Text("ОТПЕЧАТОК СЕРТИФИКАТА SHA-256")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(.white.opacity(0.48))
                        Text(fingerprint)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.88))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)

                        if model.pinnedFingerprint == nil {
                            Text("Сверь этот отпечаток с SHA-256, который установщик напечатал в SSH-терминале VPS. Подтверждай только при полном совпадении.")
                                .font(.system(size: 11))
                                .foregroundStyle(.white.opacity(0.58))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("Нажми «Проверить сервер». Приложение получит сертификат и покажет его отпечаток для сверки с VPS.")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.58))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if model.pinnedFingerprint != nil && !model.isPaired {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.shield.fill").foregroundStyle(.green)
                            Text("Сертификат сервера уже подтверждён")
                                .foregroundStyle(.green)
                        }
                        .font(.system(size: 11, weight: .semibold))
                    }
                }
                .padding(16)
                .background(card, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(.white.opacity(0.085), lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    Text("ОДНОРАЗОВЫЙ КОД ПРИВЯЗКИ")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(.white.opacity(0.52))
                    SecureField("Введи код, показанный VPS", text: $model.pairingCode)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .padding(14)
                        .background(Color.black.opacity(0.30), in: RoundedRectangle(cornerRadius: 13))
                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.10), lineWidth: 1))
                }
                .padding(16)
                .background(card, in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 19, style: .continuous).stroke(.white.opacity(0.085), lineWidth: 1))

                if let error = model.errorMessage {
                    Text(error)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if model.pinMismatch {
                    Text("Подключение заблокировано: отпечаток сертификата отличается от сохранённого. Сверь сертификат с VPS перед любыми дальнейшими действиями.")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.center)
                } else if model.observedFingerprint == nil {
                    Button {
                        Task { await model.probeServer() }
                    } label: {
                        primaryButtonLabel("Проверить сервер", icon: "antenna.radiowaves.left.and.right")
                    }
                    .disabled(model.isLoading)
                } else if model.pinnedFingerprint == nil {
                    Button {
                        Task { await model.trustCertificateAndPair() }
                    } label: {
                        primaryButtonLabel("Подтвердить сертификат и привязать", icon: "checkmark.shield")
                    }
                    .disabled(model.isLoading)
                } else {
                    Button {
                        Task { await model.pairDevice() }
                    } label: {
                        primaryButtonLabel("Привязать iPhone", icon: "link")
                    }
                    .disabled(model.isLoading)
                }

                Text("После привязки ключ хранится в Keychain. Повторно вводить код не потребуется.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.42))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                Spacer(minLength: 24)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    private func primaryButtonLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 9) {
            if model.isLoading { ProgressView().tint(.white) }
            else { Image(systemName: icon) }
            Text(title)
        }
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(accent, in: Capsule())
    }

    private func dateString(_ timestamp: Double) -> String {
        let date = Date(timeIntervalSince1970: timestamp)
        return date.formatted(date: .numeric, time: .shortened)
    }

    private func remainingTime(_ expires: Double) -> String {
        let seconds = max(0, Int(expires - Date().timeIntervalSince1970))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private func timingTitle(_ key: String) -> String {
        switch key {
        case "launch": return "Chromium"
        case "navigate": return "Переход VK"
        case "field": return "Поле"
        case "open": return "Открытие"
        case "save": return "Сохранение"
        case "settle": return "Ожидание"
        case "verify": return "Проверка"
        case "total": return "Всего"
        default: return key
        }
    }
}
