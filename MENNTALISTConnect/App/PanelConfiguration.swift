import Foundation

enum PanelConfiguration {
    /// Public HTTPS address of the MENNTALIST Connect web panel.
    /// The server-side Nginx/HTTPS setup must be completed before the panel can load.
    static let baseURL = URL(string: "https://connect.menntalist.ru/")!
    static let allowedHost = "connect.menntalist.ru"
}
