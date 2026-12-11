import SwiftUI
import UIKit
import WebKit

struct PanelWebView: UIViewRepresentable {
    @Binding var isLoading: Bool
    @Binding var errorMessage: String?
    let reloadID: UUID

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self, reloadID: reloadID)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        // The default store persists secure session cookies between app launches.
        configuration.websiteDataStore = .default()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.035, green: 0.035, blue: 0.045, alpha: 1)
        webView.scrollView.backgroundColor = webView.backgroundColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never

        let refreshControl = UIRefreshControl()
        refreshControl.tintColor = UIColor(red: 0.88, green: 0.12, blue: 0.22, alpha: 1)
        refreshControl.addTarget(context.coordinator, action: #selector(Coordinator.refresh), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        context.coordinator.webView = webView
        webView.load(URLRequest(url: PanelConfiguration.baseURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastReloadID != reloadID {
            context.coordinator.lastReloadID = reloadID
            webView.load(URLRequest(url: PanelConfiguration.baseURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: PanelWebView
        weak var webView: WKWebView?
        var lastReloadID: UUID

        init(parent: PanelWebView, reloadID: UUID) {
            self.parent = parent
            self.lastReloadID = reloadID
        }

        @objc func refresh(_ sender: UIRefreshControl) {
            webView?.reload()
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = true
                self.parent.errorMessage = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.errorMessage = nil
                webView.scrollView.refreshControl?.endRefreshing()
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            show(error: error, in: webView)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            show(error: error, in: webView)
        }

        private func show(error: Error, in webView: WKWebView) {
            let nsError = error as NSError
            let message: String
            if nsError.code == NSURLErrorNotConnectedToInternet || nsError.code == NSURLErrorCannotFindHost || nsError.code == NSURLErrorCannotConnectToHost || nsError.code == NSURLErrorSecureConnectionFailed {
                message = "Не удалось связаться с сервером. Проверь интернет или попробуй немного позже."
            } else if nsError.code == NSURLErrorCancelled {
                return
            } else {
                message = "Не удалось загрузить панель. Попробуй повторить подключение."
            }

            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.errorMessage = message
                webView.scrollView.refreshControl?.endRefreshing()
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            if url.scheme == "about" {
                decisionHandler(.allow)
                return
            }

            if url.scheme == "https", url.host == PanelConfiguration.allowedHost {
                decisionHandler(.allow)
                return
            }

            if url.scheme == "mailto" || url.scheme == "tel" {
                UIApplication.shared.open(url)
            } else if navigationAction.navigationType == .linkActivated {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            if navigationResponse.isForMainFrame,
               let response = navigationResponse.response as? HTTPURLResponse,
               response.url?.host == PanelConfiguration.allowedHost,
               response.statusCode == 401 {
                DispatchQueue.main.async {
                    self.parent.isLoading = false
                    self.parent.errorMessage = "Защищённый вход на сервере ещё не настроен. Когда подключим HTTPS и авторизацию, панель появится здесь автоматически."
                    webView.scrollView.refreshControl?.endRefreshing()
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if let url = navigationAction.request.url {
                UIApplication.shared.open(url)
            }
            return nil
        }
    }
}
