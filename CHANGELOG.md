# Changelog

## 0.1.0 — 2026-12-04

First release of SocialSpecCore, extracted from socialspec-inspector@2dec9f9.

### Added
- Fetching: request headers (`get(_:headers:)`), response headers on `FetchResult`, `isNotModified`, and a per-app `User-Agent` (`URLSessionFetcher(userAgent:)`). A caller-supplied `User-Agent` header is ignored.
- `FeedItem.contentHTML`: the item's full HTML (RSS `content:encoded` else `description`; Atom `content` else `summary`; JSON `content_html` else `content_text` as paragraphs). Untrusted markup.

- `SocialSpecCore.userAgent` keeps only valid product-token characters from the app name (letters, digits, `-._`), falling back to `SocialSpecCore`. Apps should still pass `URLSessionFetcher(userAgent:)` explicitly, with their own name and version.

### Changed
- **Breaking:** `FeedItem.id` is now a stable `String` (was `UUID`): the feed's own id, else the item URL, else a `sha256:` hash of title and date.
- `FeedItem.id` is stable and scoped to its feed: key caches by (feed URL, id). Uniqueness within a feed is not guaranteed, so dedupe before using items as SwiftUI `ForEach` identities.
- Atom `content` and `summary` of type `text` (or with no type) are escaped into paragraphs in `contentHTML`; `type="html"` and `xhtml` are unchanged.
- JSON Feed ids are read leniently: strings, integers and doubles are accepted; anything else falls through to the URL.

### Fixed
- Atom `type="xhtml"` content keeps HTML void elements as `<br>`, not `<br></br>`.
- Atom `<summary type="xhtml">` is no longer lost; it feeds the plain-text summary and is the `contentHTML` fallback when there is no content.
- RSS/Atom elements are matched by namespace: Media RSS `media:content` and `media:description` and `itunes:summary` no longer overwrite `content:encoded`, `description` or `summary`, a foreign `<foo:id>` no longer replaces `<guid>` or fabricates the item URL, and an empty element never replaces a non-empty one.
- Prefixed XHTML (`<x:div><x:p>`) is emitted with local element names, and only the first wrapping `div` is unwrapped (it was a greedy match).
