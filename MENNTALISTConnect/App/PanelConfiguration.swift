import Foundation

enum PanelConfiguration {
    // Direct connection to the VPS. No website, DNS name, or WebView is used.
    static let host = "78.17.240.16"
    static let port = 18766
    static let baseURL = URL(string: "https://\(host):\(port)")!
    // Separate credentials by server so a previous VPS pin/token cannot be reused.
    static let keychainService = "com.menntalist.connect.native.\(host).\(port)"
    static let defaultTemplate = "Сегодня мой зритель выберет число {value}."
}
