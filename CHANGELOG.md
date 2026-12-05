# Changelog

## 0.1.0 — 2026-12-04

First release of SocialSpecCore, extracted from socialspec-inspector@2dec9f9.

### Added
- Fetching: request headers (`get(_:headers:)`), response headers on `FetchResult`, `isNotModified`, and a per-app `User-Agent` (`URLSessionFetcher(userAgent:)`). A caller-supplied `User-Agent` header is ignored.
- `FeedItem.contentHTML`: the item's full HTML (RSS `content:encoded` else `description`; Atom `content` else `summary`; JSON `content_html` else `content_text` as paragraphs). Untrusted markup.

### Changed
- **Breaking:** `FeedItem.id` is now a stable `String` (was `UUID`): the feed's own id, else the item URL, else a `sha256:` hash of title and date.
- JSON Feed ids are read leniently: strings, integers and doubles are accepted; anything else falls through to the URL.

### Fixed
- Atom `type="xhtml"` content keeps HTML void elements as `<br>`, not `<br></br>`.
- Atom `<summary type="xhtml">` is no longer lost; it feeds the plain-text summary and is the `contentHTML` fallback when there is no content.
