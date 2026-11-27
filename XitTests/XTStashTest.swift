import Rundown
import XCTest
@testable import Xit

final class XTStashTest: XTTest
{
  private func checkDiffResult(_ result: PatchMaker.PatchResult?) -> PatchMaker?
  {
    guard case .diff(let maker) = result else { return nil }

    return maker
  }

  @MainActor
  func testChanges() throws
  {
    let stashes = MainActorFixture {
      GitStash(repo: self.repository, index: 0, message: "stash 0")
    }

    try spec("Stashed text changes") {
      beforeAll("save staged, modified, and untracked files") {
        try self.makeStash()
      }

      context("in the working directory") {
        for file in [TestFileName.added, .untracked] {
          it("removes \(file.rawValue)") {
            XCTAssertFalse(FileManager.default.fileExists(
              atPath: self.repository.fileURL(file.rawValue).path))
          }
        }
      }

      context("in the saved index") {
        it("contains the staged addition", using: stashes) { stash in
          let changes = stash.indexChanges()

          XCTAssertEqual(changes.count, 1)
          let change = try XCTUnwrap(changes.first)

          XCTAssertEqual(change.path, TestFileName.added.rawValue)
          XCTAssertEqual(change.status, DeltaStatus.added)
        }
      }

      context("in the saved workspace") {
        it("contains the modified and untracked files",
           using: stashes) { stash in
          let changes = stash.workspaceChanges()

          XCTAssertEqual(changes.count, 2)
          let modified = try XCTUnwrap(changes.first)
          let untracked = try XCTUnwrap(changes.dropFirst().first)

          XCTAssertEqual(modified.path, TestFileName.file1.rawValue)
          XCTAssertEqual(modified.status, DeltaStatus.modified)
          XCTAssertEqual(untracked.path, TestFileName.untracked.rawValue)
          XCTAssertEqual(untracked.status, DeltaStatus.added)
        }

        it("retains the original committed blob", using: stashes) { stash in
          XCTAssertNotNil(stash.headBlobForPath(TestFileName.file1.rawValue))
        }
      }

      describe("patches") {
        for (file, staged, deletedLines) in [
          (TestFileName.file1, false, 1),
          (.untracked, false, 0),
          (.added, true, 0),
        ] {
          context("for \(staged ? "staged" : "unstaged") \(file.rawValue)") {
            it("contains one added line and \(deletedLines) deleted lines",
               using: stashes) { stash in
              let result = staged
                ? stash.stagedDiffForFile(file.rawValue)
                : stash.unstagedDiffForFile(file.rawValue)
              let maker = try XCTUnwrap(self.checkDiffResult(result))
              let patch = try XCTUnwrap(maker.makePatch())

              XCTAssertEqual(patch.addedLinesCount, 1)
              XCTAssertEqual(patch.deletedLinesCount, deletedLines)
            }
          }
        }
      }
    }
  }

  @MainActor
  func testBinaryDiff() throws
  {
    let imageName = TestFileName.tiff
    let stashes = MainActorFixture {
      GitStash(repo: self.repository, index: 0, message: "stash 0")
    }
    let selections = MainActorFixture {
      StashSelection(repository: self.repository, index: 0)
    }

    try spec("Stashed binary changes") {
      beforeAll("save an image") {
        try execute(in: self.repository) {
          MakeTiffFile(imageName)
          Stage(imageName)
          SaveStash()
        }
      }

      for staged in [true, false] {
        context("for \(staged ? "staged" : "unstaged") changes") {
          it("reports a binary diff from GitStash", using: stashes) { stash in
            let result = staged
              ? stash.stagedDiffForFile(imageName.rawValue)
              : stash.unstagedDiffForFile(imageName.rawValue)

            XCTAssertEqual(try XCTUnwrap(result), .binary)
          }

          it("reports a binary diff from StashSelection",
             using: selections) { selection in
            let files = staged ? selection.fileList : selection.unstagedFileList

            XCTAssertEqual(try XCTUnwrap(files.diffForFile(imageName.rawValue)),
                           .binary)
          }
        }
      }
    }
  }
}
