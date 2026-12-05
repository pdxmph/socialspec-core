# SocialSpecCore

A Swift package for [SocialSpec](https://socialspec.org), a small convention for publishing who you are on your own site: an `about.md`, a `following.opml` and a `contact.vcf` under `/.well-known/`, plus a feed.

## What it does

- Probes a site for the three well-known files and a feed.
- Parses each one: `about.md`, `following.opml`, `contact.vcf` and RSS/Atom/JSON feeds.
- Fetches with caps on size and time, so a slow or huge site cannot stall the caller.

Platforms: iOS 26 and macOS 26, Swift tools 6.2.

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
