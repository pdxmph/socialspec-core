# SocialSpecCore

A Swift package for [SocialSpec](https://socialspec.org), a small convention for publishing who you are on your own site: an `about.md`, a `following.opml` and a `contact.vcf` under `/.well-known/`, plus a feed.

## What it does

- Probes a site for the three well-known files and a feed.
- Parses each one: `about.md`, `following.opml`, `contact.vcf` and RSS/Atom/JSON feeds.
- Fetches with caps on size and time, so a slow or huge site cannot stall the caller.

Platforms: iOS 26 and macOS 26, Swift tools 6.2.

## Using it

- **Fetching.** `Fetching.get(_:headers:)` sends request headers (for example `If-None-Match` and `If-Modified-Since`) and returns response headers on `FetchResult`. `FetchResult.isNotModified` is true for a 304, which is how an app does a conditional GET. A caller-supplied `User-Agent` header is ignored.
- **User-Agent.** Apps should pass their own, with `URLSessionFetcher(userAgent: "MyApp/1.2 (+https://example.com)")`. The default is derived from the bundle name and version, sanitized to a valid product token, and is only a fallback.
- **Caches.** The default session has no cache. If you pass your own `URLSession` (`URLSessionFetcher(session:)`) with a URL cache, the cache can revalidate for you and turn a 304 into a 200, so `isNotModified` never fires. Use `urlCache = nil` and `.reloadIgnoringLocalCacheData` when you rely on it.
- **Feeds.** `FeedParser.parse` reads RSS, Atom and JSON Feed. `FeedItem.summary` is plain text, at most 280 characters. `FeedItem.contentHTML` is the full HTML, untrusted: sanitize it before rendering.
- **Item ids.** `FeedItem.id` is a stable `String`, scoped to its feed: key caches by (feed URL, id). Uniqueness within a feed is not guaranteed, so dedupe before a SwiftUI `ForEach`.

## Apps that use it

- SocialSpec Inspector
- SocialReader

## Tests

```
swift test
```

## Origin

Extracted from pdxmph/socialspec-inspector at 2dec9f9, with history.

## License

MIT. See LICENSE.
