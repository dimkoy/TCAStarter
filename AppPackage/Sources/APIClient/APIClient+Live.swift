import Dependencies
import Foundation
import Models

/// Environment configuration. Point `baseURL` at your backend (or add
/// stage/prod variants via build configurations).
public struct APIConfiguration: Sendable {
  public var baseURL: URL
  public var timeout: TimeInterval

  public init(baseURL: URL, timeout: TimeInterval = Endpoint.defaultTimeout) {
    self.baseURL = baseURL
    self.timeout = timeout
  }

  public static let production = Self(baseURL: URL(string: "https://dummyjson.com")!)
}

extension APIClient: DependencyKey {
  public static var liveValue: Self { .live(configuration: .production) }

  public static func live(
    configuration: APIConfiguration,
    session: URLSession = .shared
  ) -> Self {
    let transport = Transport(configuration: configuration, session: session)
    return Self(
      deletePost: { id in
        try await transport.send(.deletePost(id: id))
      },
      post: { id in
        try await transport.send(.post(id: id))
      },
      posts: { skip, limit in
        try await transport.send(.posts(skip: skip, limit: limit))
      },
      postsByTag: { tag, skip, limit in
        try await transport.send(.postsByTag(tag, skip: skip, limit: limit))
      },
      searchPosts: { query, skip, limit in
        try await transport.send(.searchPosts(query: query, skip: skip, limit: limit))
      }
    )
  }
}

/// The only place that knows about `URLSession`, headers, auth and error mapping.
/// This is also where token injection, a retry on an expired token (once,
/// single-flight) and logging belong.
private struct Transport: Sendable {
  let configuration: APIConfiguration
  let session: URLSession

  func send<T: Decodable>(_ endpoint: Endpoint) async throws(APIError) -> T {
    let (data, response) = try await perform(endpoint)
    return try decodeResponse(T.self, data: data, response: response)
  }

  /// For endpoints whose body the app doesn't need (`DELETE` → `204 No Content`):
  /// only the status is checked, so an empty body isn't a decoding error.
  func send(_ endpoint: Endpoint) async throws(APIError) {
    let (data, response) = try await perform(endpoint)
    try validateResponse(data: data, response: response)
  }

  private func perform(_ endpoint: Endpoint) async throws(APIError) -> (Data, URLResponse) {
    let request = endpoint.urlRequest(baseURL: configuration.baseURL, timeout: configuration.timeout)
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await session.data(for: request)
    } catch {
      throw APIError(error)
    }
    #if DEBUG
      if let http = response as? HTTPURLResponse {
        print("🌐 \(endpoint.method.rawValue) \(request.url?.absoluteString ?? "") → \(http.statusCode)")
      }
    #endif
    return (data, response)
  }
}
