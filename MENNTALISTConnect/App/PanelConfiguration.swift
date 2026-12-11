import Foundation

enum PanelConfiguration {
    // Direct connection to the VPS. No website, DNS name, or WebView is used.
    static let host = "208.123.185.184"
    static let port = 18766
    static let baseURL = URL(string: "https://\(host):\(port)")!
    static let keychainService = "com.menntalist.connect.native"
    static let defaultTemplate = "Сегодня мой зритель выберет число {value}."
}
