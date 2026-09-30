import Foundation

/// Parses a deep link into a route. PURE code with no state — tested with a table,
/// no `Store` needed. Mapping a route to navigation lives in `AppFeature+Deeplink.swift`.
///
/// Three outcomes, not two:
/// - a route case — we know what to open;
/// - `.unsupported` — our link, but the app has no screen for it (a no-op, not garbage);
/// - `nil` — a foreign host/scheme or garbage.
///
/// Supported formats (all reduce to the same path segments):
/// - `tcastarter://posts/5` — custom scheme (the first segment ends up in `host`);
/// - `https://example.com/posts/5` — universal link (host from the allowlist);
/// - `/posts/5` — relative path (backends often send links this way in pushes).
public enum DeeplinkRoute: Equatable, Sendable {
  case post(id: Int)
  case search(query: String)
  case tab(AppTab)
  case tag(String)
  case unsupported

  public static let scheme = "tcastarter"
  public static let hosts: Set<String> = ["example.com", "www.example.com"]

  public init?(url: URL) {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
    var segments = components.path.split(separator: "/").map(String.init)
    switch components.scheme?.lowercased() {
    case Self.scheme?:
      if let host = components.host, !host.isEmpty { segments.insert(host, at: 0) }
    case "https"?, "http"?:
      guard let host = components.host?.lowercased(), Self.hosts.contains(host) else { return nil }
    case nil:
      guard components.host == nil else { return nil }
    default:
      return nil
    }
    self.init(segments: segments, queryItems: components.queryItems ?? [])
  }

  /// Table-test entry point: a route from already normalized segments.
  public init?(segments: [String], queryItems: [URLQueryItem] = []) {
    let segments = segments.map { $0.lowercased() }
    switch segments.first {
    case nil, "feed"?:
      self = segments.count <= 1 ? .tab(.feed) : .unsupported
    case "settings"?:
      self = .tab(.settings)
    case "search"?:
      let query = queryItems.first { $0.name == "q" }?.value?.trimmingCharacters(in: .whitespaces) ?? ""
      self = query.isEmpty ? .tab(.search) : .search(query: query)
    case "posts"?:
      guard segments.count == 2 else {
        self = segments.count == 1 ? .tab(.feed) : .unsupported
        return
      }
      // Slugs like `5-my-post-title`: the id is only an ENTIRELY numeric prefix before `-`.
      guard let id = segments[1].split(separator: "-").first.flatMap({ Int($0) }), id > 0 else {
        self = .unsupported
        return
      }
      self = .post(id: id)
    case "tags"?:
      guard segments.count == 2, !segments[1].isEmpty else {
        self = .unsupported
        return
      }
      self = .tag(segments[1])
    default:
      self = .unsupported
    }
  }
}
