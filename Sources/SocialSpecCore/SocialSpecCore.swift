import Foundation

/// Facts shared by every part of the app.
public enum SocialSpecCore {
    /// Sent with every request, so site owners can see what is fetching their files.
    public static let userAgent: String = {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "SocialSpecInspector/\(version) (+https://socialspec.org)"
    }()
}
