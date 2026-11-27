import Foundation

public enum InspectorTab: String, CaseIterable, Sendable {
    case blog, about, following, contact

    public var label: String {
        switch self {
        case .blog: "Blog"
        case .about: "About"
        case .following: "Following"
        case .contact: "Contact"
        }
    }
}

public extension SiteProbe {
    /// The tabs this site has something for, in display order.
    var tabs: [InspectorTab] {
        InspectorTab.allCases.filter { tab in
            switch tab {
            case .blog: feedURL != nil
            case .about: about != nil
            case .following: following != nil
            case .contact: contact != nil
            }
        }
    }
}
