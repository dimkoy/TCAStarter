import Foundation

/// Describes a single HTTP request. Endpoints are defined as `static func`s in an
/// `extension Endpoint` next to the client (see `APIClient.swift`) — no giant
/// `enum Api` with a hundred cases.
public struct Endpoint: Equatable, Sendable {
  public enum Method: String, Sendable {
    case delete = "DELETE"
    case get = "GET"
    case patch = "PATCH"
    case post = "POST"
    case put = "PUT"
  }

  /// The one default request timeout, in seconds (`APIConfiguration` uses it too).
  public static let defaultTimeout: TimeInterval = 20

  public var body: Data?
  public var method: Method
  public var path: String
  public var query: [URLQueryItem]

  public init(
    _ method: Method = .get,
    _ path: String,
    query: [URLQueryItem] = [],
    body: Data? = nil
  ) {
    self.body = body
    self.method = method
    self.path = path
    self.query = query
  }

  /// Builds the `URLRequest`. A pure function, covered by tests without a network.
  public func urlRequest(baseURL: URL, timeout: TimeInterval = Self.defaultTimeout) -> URLRequest {
    var components = URLComponents(
      url: baseURL.appending(path: path),
      resolvingAgainstBaseURL: false
    )!
    if !query.isEmpty {
      components.queryItems = query
      // `URLComponents` leaves `+` as is, and most servers decode it as a space
      // ("c++" would arrive as "c  ").
      components.percentEncodedQuery = components.percentEncodedQuery?
        .replacingOccurrences(of: "+", with: "%2B")
    }
    var request = URLRequest(url: components.url!, timeoutInterval: timeout)
    request.httpMethod = method.rawValue
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let body {
      request.httpBody = body
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    return request
  }
}

/// The single network error type. Features never inspect `URLError`/status codes
/// themselves — only this enum (and usually they just show the generic toast).
public enum APIError: Error, Equatable, Sendable {
  /// A response arrived but it's not 2xx. `message` is the backend's error text, if any.
  case server(status: Int, message: String?)
  case decoding(String)
  case noInternet
  case timeout
  case unknown(String)

  public var isNotFound: Bool {
    if case .server(status: 404, _) = self { return true }
    return false
  }
}

/// Generic wrapper for `{"data": T}` responses. If the backend wraps payloads in
/// `data`, use this instead of creating a `FooEnvelope` per endpoint. A dedicated
/// type is justified only when `data` has sibling fields the code needs
/// (pagination, meta).
public struct DataContainer<T: Decodable>: Decodable {
  public let data: T
}

/// Backend error body. dummyjson returns `{"message": "..."}`; adapt it to your backend here.
struct ErrorBody: Decodable {
  let message: String?
}

extension JSONDecoder {
  /// One configured decoder for the whole app (dates, key strategies).
  public static let api: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }()
}

extension JSONEncoder {
  public static let api: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }()
}

/// Side-effect-free status check: 2xx passes, otherwise `APIError.server`. On its
/// own it serves endpoints without a response body (`DELETE` → `204 No Content`).
public func validateResponse(data: Data, response: URLResponse) throws(APIError) {
  guard let http = response as? HTTPURLResponse else {
    throw .unknown("Not an HTTP response")
  }
  guard (200..<300).contains(http.statusCode) else {
    let message = (try? JSONDecoder.api.decode(ErrorBody.self, from: data))?.message
    throw .server(status: http.statusCode, message: message)
  }
}

/// Side-effect-free response parsing: 2xx → `T`, otherwise `APIError.server`.
/// Extracted from the live client so it can be tested against fixtures.
public func decodeResponse<T: Decodable>(
  _ type: T.Type = T.self,
  data: Data,
  response: URLResponse
) throws(APIError) -> T {
  try validateResponse(data: data, response: response)
  do {
    return try JSONDecoder.api.decode(T.self, from: data)
  } catch {
    throw .decoding(String(describing: error))
  }
}

extension APIError {
  /// Maps `URLSession` transport errors.
  public init(_ error: any Error) {
    if let apiError = error as? APIError {
      self = apiError
      return
    }
    switch (error as? URLError)?.code {
    case .notConnectedToInternet?, .networkConnectionLost?, .dataNotAllowed?:
      self = .noInternet
    case .timedOut?:
      self = .timeout
    default:
      self = .unknown(String(describing: error))
    }
  }
}
