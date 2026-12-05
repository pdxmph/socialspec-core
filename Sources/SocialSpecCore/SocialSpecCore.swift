import Foundation

/// Facts shared by every part of the app.
public enum SocialSpecCore {
    /// The default User-Agent: the host app's name and version. Sent with every request, so site owners can see what is fetching their files.
    public static let userAgent: String = {
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "SocialSpecCore"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "\(name)/\(version) (+https://socialspec.org)"
    }()
}
