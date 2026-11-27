import Rundown
import XCTest
@testable import Xit

final class PullRequestCacheTest: Rundown.TestCase
{
  struct TestPullRequest: PullRequest
  {
    var serviceID: UUID
    var availableActions: PullRequestActions
    var sourceBranch: String
    var sourceRepo: URL?
    var displayName: String
    var id: String
    var authorName: String?
    var status: PullRequestStatus
    var webURL: URL?

    func reviewerStatus(userID: String) -> PullRequestApproval
    {
      .unreviewed
    }

    mutating func setReviewerStatus(userID: String, status: PullRequestApproval) {}
  }

  final class ClientSpy: PullRequestClient
  {
    var updates: [(branch: String, requestIDs: [String])] = []

    func pullRequestUpdated(branch: String, requests: [PullRequest])
    {
      updates.append((branch: branch, requestIDs: requests.map(\.id)))
    }
  }

  @MainActor
  private final class CacheFixture
  {
    let repository = TestRemoteManager(remoteNames: [])
    let client = ClientSpy()
    let cache: PullRequestCache

    init()
    {
      cache = PullRequestCache(repository: repository)
      cache.requests = [TestPullRequest(
        serviceID: .init(),
        availableActions: [],
        sourceBranch: "refs/heads/branch1",
        sourceRepo: URL(string: "https://example.com/repo1.git"),
        displayName: "PR1",
        id: "1",
        authorName: "Author",
        status: .open,
        webURL: URL(string: "https://example.com/pr/1"))]
    }
  }

  @MainActor
  private func cacheFixture(
      registrations: Int = 0,
      updates: [(id: String, status: PullRequestStatus)] = [])
    -> MainActorFixture<CacheFixture>
  {
    MainActorFixture {
      let fixture = CacheFixture()

      for _ in 0..<registrations {
        fixture.cache.add(client: fixture.client)
      }
      for update in updates {
        fixture.cache.update(pullRequestID: update.id, status: update.status)
      }
      return fixture
    }
  }

  @MainActor
  func testStatusUpdates() throws
  {
    try spec("Pull request status updates") {
      for registrations in [1, 2] {
        context("with a client registered \(registrations) time(s)") {
          let registered = cacheFixture(registrations: registrations)

          it("updates the matching request", using: registered) { fixture in
            fixture.cache.update(pullRequestID: "1", status: .merged)

            XCTAssertEqual(fixture.cache.requests.first?.status, .merged)
          }

          it("notifies the client once with the branch and request ID",
             using: registered) { fixture in
            fixture.cache.update(pullRequestID: "1", status: .merged)

            XCTAssertEqual(fixture.client.updates.count, 1)
            let update = try XCTUnwrap(fixture.client.updates.first)

            XCTAssertEqual(update.branch, "refs/heads/branch1")
            XCTAssertEqual(update.requestIDs, ["1"])
          }

          context("when a later update names an unknown request") {
            let updated = cacheFixture(
              registrations: registrations,
              updates: [("1", .merged), ("404", .inactive)])

            it("preserves the matching request's status",
               using: updated) { fixture in
              XCTAssertEqual(fixture.cache.requests.first?.status, .merged)
            }

            it("does not send another notification", using: updated) { fixture in
              XCTAssertEqual(fixture.client.updates.count, 1)
            }
          }
        }
      }
    }
  }

  @MainActor
  func testClientLifetime() throws
  {
    let caches = cacheFixture()

    try spec("Pull request client lifetime") {
      context("after removing a registered client") {
        it("updates the request without notifying that client",
           using: caches) { fixture in
          fixture.cache.add(client: fixture.client)
          fixture.cache.remove(client: fixture.client)
          fixture.cache.update(pullRequestID: "1", status: .merged)

          XCTAssertEqual(fixture.cache.requests.first?.status, .merged)
          XCTAssertTrue(fixture.client.updates.isEmpty)
        }
      }

      context("after releasing a registered client") {
        it("does not keep the client alive", using: caches) { fixture in
          var client: ClientSpy? = ClientSpy()
          let registeredClient = { [weak client] in client }

          fixture.cache.add(client: try XCTUnwrap(client))
          client = nil

          XCTAssertNil(registeredClient())
          fixture.cache.update(pullRequestID: "1", status: .merged)
          XCTAssertEqual(fixture.cache.requests.first?.status, .merged)
        }
      }
    }
  }
}
