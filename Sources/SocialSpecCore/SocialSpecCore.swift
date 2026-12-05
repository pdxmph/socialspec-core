import Foundation

/// Facts shared by every part of the app.
public enum SocialSpecCore {
    /// The default User-Agent: the host app's name and version. Sent with every request, so site owners can see what is fetching their files.
    /// A valid User-Agent product token: letters, digits and "-._" only (no spaces), "SocialSpecCore" when nothing is left.
    static func productToken(_ raw: String) -> String {
        let kept = raw.unicodeScalars.filter { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || "-._".unicodeScalars.contains($0)) }
        let token = String(String.UnicodeScalarView(kept))
        return token.isEmpty ? "SocialSpecCore" : token
    }

    public static let userAgent: String = {
        let name = productToken(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        return "\(name)/\(version) (+https://socialspec.org)"
    }()
}
