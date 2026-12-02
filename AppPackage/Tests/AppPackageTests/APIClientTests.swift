import ComposableArchitecture
import Core
import CustomDump
import Foundation
import Models
import Testing

@testable import APIClient

extension BaseSuite {
  /// The network layer without a network: request building and response parsing on fixtures.
  @Suite
  struct APIClientTests {
    let baseURL = URL(string: "https://api.example.com")!

    @Test
    func endpointBuildsURL() {
      let request = Endpoint.searchPosts(query: "hello world", skip: 20, limit: 10)
        .urlRequest(baseURL: baseURL)
      expectNoDifference(
        request.url?.absoluteString,
        "https://api.example.com/posts/search?q=hello%20world&skip=20&limit=10"
      )
      #expect(request.httpMethod == "GET")
      #expect(Endpoint.deletePost(id: 3).urlRequest(baseURL: baseURL).httpMethod == "DELETE")
    }

    /// Regression: `+` in a query value is encoded, otherwise servers read it as a space.
    @Test
    func queryEncodesPlus() {
      let request = Endpoint.searchPosts(query: "c++ & more", skip: 0, limit: 10).urlRequest(baseURL: baseURL)
      expectNoDifference(
        request.url?.absoluteString,
        "https://api.example.com/posts/search?q=c%2B%2B%20%26%20more&skip=0&limit=10"
      )
    }

    @Test
    func decodesPostsPage() throws {
      let json = """
        {"posts":[{"id":1,"title":"T","body":"B","tags":["a"],"reactions":{"likes":2,"dislikes":1},"views":5,"userId":9}],
         "total":30,"skip":0,"limit":1}
        """
      let page = try decodeResponse(PostsPage.self, data: Data(json.utf8), response: response(200))
      expectNoDifference(
        page,
        PostsPage(
          posts: [
            Post(id: 1, body: "B", reactions: .init(dislikes: 1, likes: 2), tags: ["a"], title: "T", userID: 9, views: 5)
          ],
          skip: 0,
          total: 30
        )
      )
      #expect(page.hasMore)
    }

    @Test
    func decodesServerError() {
      let json = #"{"message":"Post with id '9' not found"}"#
      #expect(throws: APIError.server(status: 404, message: "Post with id '9' not found")) {
        try decodeResponse(Post.self, data: Data(json.utf8), response: response(404))
      }
    }

    @Test
    func decodingFailureIsTyped() {
      #expect {
        try decodeResponse(Post.self, data: Data("{}".utf8), response: response(200))
      } throws: { error in
        if case .decoding = error as? APIError { true } else { false }
      }
    }

    @Test
    func dataContainerUnwraps() throws {
      let json = #"{"data":{"id":1,"title":"T","body":"B","tags":[],"reactions":{"likes":0,"dislikes":0},"views":0,"userId":1}}"#
      let post = try decodeResponse(DataContainer<Post>.self, data: Data(json.utf8), response: response(200)).data
      #expect(post.id == 1)
    }

    @Test
    func transportErrorsMapping() {
      let serverError = APIError.server(status: 500, message: nil)
      expectNoDifference(APIError(URLError(.notConnectedToInternet)), .noInternet)
      expectNoDifference(APIError(URLError(.timedOut)), .timeout)
      expectNoDifference(APIError(serverError), serverError)
    }

    /// Regression guard: a duplicate on a page boundary doesn't crash `IdentifiedArray`.
    @Test
    func identifiedArrayFromAPIToleratesDuplicates() {
      var posts = IdentifiedArray(fromAPI: [Post.fixture(1), .fixture(2), .fixture(1, tags: ["new"])])
      expectNoDifference(posts, [.fixture(1, tags: ["new"]), .fixture(2)])
      posts.appendPage([.fixture(2), .fixture(3)])
      expectNoDifference(posts, [.fixture(1, tags: ["new"]), .fixture(2), .fixture(3)])
    }

    @Test
    func mockClientPaginatesAndDeletes() async throws {
      let client = APIClient.mock(posts: (1...5).map { Post.fixture($0) }, latency: .zero)
      let first = try await client.posts(skip: 0, limit: 3)
      expectNoDifference(first, .fixture(1...3, skip: 0, total: 5))
      #expect(first.hasMore)
      try await client.deletePost(id: 2)
      let rest = try await client.posts(skip: 2, limit: 3)
      expectNoDifference(rest, .fixture(4...5, skip: 2, total: 4))
      #expect(!rest.hasMore)
    }

    /// Regression: an endpoint without a response body (`DELETE` → `204 No Content`)
    /// must not turn a successful request into a decoding error.
    @Test
    func emptyBodyPassesValidation() throws {
      try validateResponse(data: Data(), response: response(204))
      #expect(throws: APIError.server(status: 500, message: nil)) {
        try validateResponse(data: Data(), response: response(500))
      }
    }

    private func response(_ status: Int) -> HTTPURLResponse {
      HTTPURLResponse(url: baseURL, statusCode: status, httpVersion: nil, headerFields: nil)!
    }
  }
}
