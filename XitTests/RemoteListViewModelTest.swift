import Foundation
import RundownSwiftTesting
import Testing
@testable import Xit

@Suite(.rundownPaths)
struct RemoteListViewModelTest: MainActorSwiftTestingSuite
{
  enum WaitError: Error
  {
    case remotesStreamEnded
    case timedOut
  }

  private final class RemoteListFixture
  {
    typealias Model = RemoteListViewModel<TestRemoteManager, TestBrancher>

    let publisher = TestRepositoryPublisher()
    let manager: TestRemoteManager
    let brancher: TestBrancher
    let model: Model

    init(remotes: [(name: String, branches: [String])])
    {
      manager = TestRemoteManager(remoteNames: remotes.map(\.name))
      brancher = TestBrancher(remoteBranches: remotes.flatMap { remote in
        remote.branches.map {
          TestRemoteBranch(remoteName: remote.name, name: $0)
        }
      })
      model = Model(manager: manager, brancher: brancher, publisher: publisher)
    }
  }

  @Test
  func hierarchy() throws
  {
    try spec("Remote branch hierarchy") {
      context("with one remote") {
        it("includes that remote and its branch") {
          let fixture = RemoteListFixture(remotes: [("origin", ["main"])])
          let remotes = fixture.model.remotes

          try #require(remotes.count == 1)
          #expect(remotes[0].name == "origin")
          #expect(remotes[0].branches.count == 1)
        }
      }

      context("with two remotes") {
        it("sorts the remotes and groups each one's branches") {
          let fixture = RemoteListFixture(remotes: [
            ("origin1", ["main1", "work/things1"]),
            ("origin2", ["feature", "main2", "work/things2"]),
          ])
          let remotes = fixture.model.remotes

          try #require(remotes.count == 2)
          #expect(remotes[0].name == "origin1")
          #expect(remotes[1].name == "origin2")
          #expect(remotes[0].branches.count == 2)
          #expect(remotes[1].branches.count == 3)
        }
      }

      context("when a branch is also a parent of another branch") {
        it("keeps the parent branch as an item with a child") {
          let fixture = RemoteListFixture(remotes: [
            ("origin", ["main", "superBranch", "superBranch/subBranch"]),
          ])
          let remotes = fixture.model.remotes

          try #require(remotes.count == 1)
          #expect(remotes[0].name == "origin")
          try #require(remotes[0].branches.count == 2)
          #expect(remotes[0].branches[0].item?.name == "origin/main")
          #expect(remotes[0].branches[1].item?.name == "origin/superBranch")
          #expect(remotes[0].branches[1].children?.count == 1)
        }
      }
    }
  }

  @Test
  func searching() throws
  {
    let lists = MainActorFixture {
      RemoteListFixture(remotes: [
        ("genesis", ["main1", "work/things1"]),
        ("origin", ["feature", "main2", "work/things2"]),
      ])
    }

    try spec("Remote list searching") {
      context("searching remote names") {
        it("keeps only the matching remote", using: lists) { fixture in
          fixture.model.searchScope = .remotes
          // Exercise filtering directly, without waiting for the UI debounce.
          fixture.model.filterChanged("gen")

          let remotes = fixture.model.remotes

          try #require(remotes.count == 1)
          #expect(remotes[0].name == "genesis")
          #expect(remotes[0].branches.map(\.path) == [
            "refs/remotes/genesis/main1",
            "refs/remotes/genesis/work",
          ])
        }
      }

      context("searching branch names") {
        it("keeps each matching branch under its remote and folder",
           using: lists) { fixture in
          fixture.model.searchScope = .branches
          fixture.model.filterChanged("things")

          let remotes = fixture.model.remotes

          try #require(remotes.count == 2)
          #expect(remotes[0].name == "genesis")
          #expect(remotes[1].name == "origin")
          try #require(remotes[0].branches.count == 1)
          try #require(remotes[1].branches.count == 1)

          for (index, remote) in remotes.enumerated() {
            let work = remote.branches[0]

            #expect(work.path == "refs/remotes/\(remote.name)/work")
            #expect(work.children?.first?.path
                      == "refs/remotes/\(remote.name)/work/things\(index + 1)")
          }
        }
      }
    }
  }

  @Test
  func publisherRefreshes() async throws
  {
    let lists = MainActorFixture {
      let fixture = RemoteListFixture(remotes: [("origin", ["main"])])

      try #require(fixture.model.remotes.map(\.name) == ["origin"])
      #expect(fixture.model.remotes[0].branches.count == 1)
      return fixture
    }

    try await spec("Remote list publisher refreshes") {
      context("when references change") {
        it("publishes the refreshed branch hierarchy",
           using: lists) { fixture in
          let update = Task { @MainActor in
            try await self.waitForRemotesUpdate(in: fixture.model) {
              $0.count == 1 && $0[0].branches.count == 2
            }
          }

          fixture.brancher.remoteBranchArray = [
            .init(remoteName: "origin", name: "main"),
            .init(remoteName: "origin", name: "feature"),
          ]
          fixture.publisher.refsSubject.send()
          let updatedRemotes = try await update.value

          try #require(updatedRemotes.count == 1)
          #expect(updatedRemotes[0].branches.count == 2)
          #expect(updatedRemotes[0].branches.compactMap { $0.item?.name }.sorted()
                    == ["origin/feature", "origin/main"])
        }
      }

      context("when remote configuration changes") {
        it("publishes the new remote and its branches",
           using: lists) { fixture in
          let update = Task { @MainActor in
            try await self.waitForRemotesUpdate(in: fixture.model) {
              $0.map(\.name) == ["origin", "upstream"]
            }
          }

          fixture.manager.remoteNameList = ["origin", "upstream"]
          fixture.brancher.remoteBranchArray = [
            .init(remoteName: "origin", name: "main"),
            .init(remoteName: "upstream", name: "develop"),
          ]
          fixture.publisher.configSubject.send()
          let updatedRemotes = try await update.value

          try #require(updatedRemotes.map(\.name) == ["origin", "upstream"])
          #expect(updatedRemotes[1].branches.compactMap { $0.item?.name }.sorted()
                    == ["upstream/develop"])
        }
      }
    }
  }

  /// Waits for the published value, with the same bounded wait as before the
  /// Rundown conversion. The stream's initial value also avoids a startup race.
  private func waitForRemotesUpdate<Manager: RemoteManagement, Brancher: Branching>(
      in model: RemoteListViewModel<Manager, Brancher>,
      timeout: Duration = .seconds(1),
      matching predicate: @escaping @MainActor ([RemoteListViewModel<Manager, Brancher>.RemoteItem]) -> Bool)
    async throws -> [RemoteListViewModel<Manager, Brancher>.RemoteItem]
  {
    try await withThrowingTaskGroup(
        of: [RemoteListViewModel<Manager, Brancher>.RemoteItem].self) {
      group in
      group.addTask { @MainActor in
        for await remotes in model.$remotes.values {
          if predicate(remotes) {
            return remotes
          }
        }
        throw WaitError.remotesStreamEnded
      }
      group.addTask {
        try await Task.sleep(for: timeout)
        throw WaitError.timedOut
      }

      let remotes = try await group.next()
      group.cancelAll()
      return try #require(remotes)
    }
  }
}
