import Foundation

/// The System Settings page where the user can fix a missing permission.
enum PrivacyPane: String {
    case audioCapture = "Privacy_AudioCapture"
    case automation = "Privacy_Automation"

    var url: URL {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?\(rawValue)")!
    }
}

struct BridgeError: LocalizedError {
    let message: String
    let pane: PrivacyPane?
    var errorDescription: String? { message }

    init(_ message: String, pane: PrivacyPane? = nil) {
        self.message = message
        self.pane = pane
    }
}
