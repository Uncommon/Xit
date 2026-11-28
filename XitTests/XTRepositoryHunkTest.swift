import Darwin
import Rundown
import XCTest
@testable import Xit

class XTRepositoryHunkTest: XTTest
{
  var testBundle: Bundle { Bundle(for: Self.self) }
  let loremName = "lorem.txt"
  var loremURL, lorem2URL: URL!
  var loremRepoURL: URL!

  override func setUp()
  {
    super.setUp()
    loremURL = testBundle.url(forResource: "lorem", withExtension: "txt")!
    lorem2URL = testBundle.url(forResource: "lorem2", withExtension: "txt")!
    loremRepoURL = repository.repoURL +/ loremName
  }
  
  /// Returns the content of lorem.txt in the index
  func readLoremIndexText() -> String?
  {
    var encoding = String.Encoding.utf8
    guard let indexData = repository.stagedBlob(file: loremName)?.makeData()
    else { return nil }
    
    return String(data: indexData, usedEncoding: &encoding)
  }
  
  /// Tests staging the first hunk of a changed file
  func testStageHunk() throws
  {
    let data = try Data(contentsOf: lorem2URL)

    try execute(in: repository) {
      CopyFile(from: loremURL, to: loremName)
      Stage(loremName)
      WriteData(data, to: loremName)
    }

    let diffResult = try XCTUnwrap(repository.unstagedDiff(file: loremName))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = patch.hunk(at: 0)!
    
    try repository.patchIndexFile(path: loremName, hunk: hunk, stage: true)
    
    let indexText = readLoremIndexText()!

    XCTAssert(indexText.hasPrefix("""
        Lorem ipsum dolor sit amet, consectetur adipiscing elit. Donec nec maximus mauris. Quisque varius nisi ac augue rutrum ullamcorper. Sed tincidunt leo in erat commodo, tempor ultricies quam sagittis.
        Duis risus quam, malesuada vel ante at, tincidunt sagittis erat. Phasellus a ante erat. Donec tristique lorem leo, sit amet congue est convallis vitae. Vestibulum a faucibus nisl. Pellentesque vitae sem vitae enim pharetra lacinia.
        Pellentesque mattis ante eget dignissim cursus. Nullam lacinia sit amet sapien ac feugiat. Aenean sagittis eros dignissim volutpat faucibus. Proin laoreet tempus nunc in suscipit.

        """))
  }
  
  /// Tests unstaging the first hunk of a staged file
  func testUnstageHunk() throws
  {
    let loremData = try Data(contentsOf: lorem2URL)

    try execute(in: repository) {
      CommitFiles("lorem") {
        CopyFile(from: loremURL, to: loremName)
      }
      WriteData(loremData, to: loremName)
      Stage(loremName)
    }

    let diffResult = try XCTUnwrap(repository.stagedDiff(file: loremName))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = try XCTUnwrap(patch.hunk(at: 0))
    
    try repository.patchIndexFile(path: loremName, hunk: hunk, stage: false)
    
    let indexText = readLoremIndexText()!
    
    XCTAssert(indexText.hasPrefix("""
        Lorem ipsum dolor sit amet, consectetur adipiscing elit. Donec nec maximus mauris. Quisque varius nisi ac augue rutrum ullamcorper. Sed tincidunt leo in erat commodo, tempor ultricies quam sagittis.
        Duis risus quam, malesuada vel ante at, tincidunt sagittis erat. Phasellus a ante erat. Donec tristique lorem leo, sit amet congue est convallis vitae. Vestibulum a faucibus nisl. Pellentesque vitae sem vitae enim pharetra lacinia.
        Pellentesque mattis ante eget dignissim cursus. Nullam lacinia sit amet sapien ac feugiat. Aenean sagittis eros dignissim volutpat faucibus. Proin laoreet tempus nunc in suscipit.
        Cras vestibulum id neque eu imperdiet. Pellentesque a lacus ipsum. Nulla ultrices consectetur congue.
        """))
  }
  
  /// Tests staging a new file as a hunk
  func testStageNewHunk() throws
  {
    try execute(in: repository) {
      CopyFile(from: loremURL, to: loremName)
    }

    let diffResult = try XCTUnwrap(repository.unstagedDiff(file: loremName))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = try XCTUnwrap(patch.hunk(at: 0))

    try repository.patchIndexFile(path: loremName, hunk: hunk, stage: true)
    
    var encoding = String.Encoding.utf8
    let stagedText = readLoremIndexText()!
    let loremData = try Data(contentsOf: loremURL)
    let loremText = String(data: loremData, usedEncoding: &encoding)!
    
    XCTAssertEqual(stagedText, loremText)
  }
  
  /// Tests staging a deleted file as a hunk
  func testStageDeletedHunk() throws
  {
    try execute(in: repository) {
      Delete(.file1)
    }

    let diffResult = try XCTUnwrap(repository.unstagedDiff(file: TestFileName.file1.rawValue))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = try XCTUnwrap(patch.hunk(at: 0))
    
    try repository.patchIndexFile(path: TestFileName.file1.rawValue, hunk: hunk, stage: true)
    
    let status = try repository.status(file: TestFileName.file1.rawValue)
    
    XCTAssertEqual(status.0, DeltaStatus.unmodified)
    XCTAssertEqual(status.1, DeltaStatus.deleted)
  }
  
  /// Tests unstaging a new file as a hunk
  func testUnstageNewHunk() throws
  {
    try execute(in: repository) {
      CopyFile(from: loremURL, to: loremName)
      Stage(loremName)
    }

    let diffResult = try XCTUnwrap(repository.stagedDiff(file: loremName))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = try XCTUnwrap(patch.hunk(at: 0))
    
    try repository.patchIndexFile(path: loremName, hunk: hunk, stage: false)
    
    let status = try repository.status(file: loremName)
    
    XCTAssertEqual(status.0, DeltaStatus.untracked)
    XCTAssertEqual(status.1, DeltaStatus.unmodified) // There is no "absent"
  }
  
  /// Tests unstaging a deleted file as a hunk
  func testUnstageDeletedHunk() throws
  {
    try execute(in: repository) {
      Delete(.file1)
      Stage(.file1)
    }

    let diffResult = try XCTUnwrap(repository.stagedDiff(file: TestFileName.file1.rawValue))
    let patch = try XCTUnwrap(diffResult.extractPatch())
    let hunk = try XCTUnwrap(patch.hunk(at: 0))
    
    try repository.patchIndexFile(path: TestFileName.file1.rawValue, hunk: hunk, stage: false)
    
    let status = try repository.status(file: TestFileName.file1.rawValue)
    
    XCTAssertEqual(status.0, DeltaStatus.deleted)
    XCTAssertEqual(status.1, DeltaStatus.unmodified)
  }
}

@MainActor
private final class LineSelectionRepositoryFixture
{
  let repository: XTRepository
  let path = "selected.txt"
  private let controller: GitRepositoryController

  var url: URL
  { repository.repoURL.appendingPathComponent(path) }

  init() throws
  {
    XTRepository.initialize()
    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("LineSelection-" + UUID().uuidString)
    try FileManager.default.createDirectory(
      at: root,
      withIntermediateDirectories: true)
    do {
      repository = try XTRepository(emptyURL: root)
      try Data("some text".utf8).write(
        to: root.appendingPathComponent("file1.txt"))
      try repository.stage(file: "file1.txt")
      try repository.commit(message: "commit", amend: false)
    }
    catch {
      try? FileManager.default.removeItem(at: root)
      throw error
    }
    controller = GitRepositoryController(repository: repository)
  }

  func close() throws
  {
    controller.waitForQueue()
    try FileManager.default.removeItem(at: repository.repoURL)
  }

  func write(_ text: String) throws
  { try Data(text.utf8).write(to: url) }

  func seed(_ old: String, new: String?) throws
  {
    try write(old)
    try repository.stage(file: path)
    try repository.index?.refresh()
    try repository.commit(message: "baseline", amend: false)
    if let new {
      try write(new)
    }
    else {
      try FileManager.default.removeItem(at: url)
    }
  }

  func snapshot(
    _ context: LineDiffContext = .workspace,
    whitespace: WhitespaceSetting = .showAll
  ) throws -> LineDiffSnapshot
  {
    try XCTUnwrap(
      repository.lineSnapshot(
        path: path, context: context,
        whitespace: whitespace, contextLines: 2))
  }

  func request(
    _ snapshot: LineDiffSnapshot, _ action: LineDiffAction,
    hunk: Int = 0,
    type: DiffLineType? = nil,
    indices: [Int]? = nil
  ) throws -> SelectedLineRequest
  {
    let rows = snapshot.hunks[hunk].rows.enumerated().compactMap {
      index, row -> String? in
      row.isChange && (type == nil || row.key.type == type)
        && (indices == nil || indices!.contains(index))
        ? "\(hunk):\(index)" : nil
    }
    return try snapshot.request(action: action, hunk: hunk, rows: rows)
  }

  func indexBytes() -> Data? { repository.stagedBlob(file: path)?.makeData() }
}

@MainActor
final class LineSelectionRepositoryTests: Rundown.TestCase
{
  private let repositories = MainActorFixture {
    try LineSelectionRepositoryFixture()
  } cleanup: { fixture in
    try fixture.close()
  }

  func testIndexActions() throws
  {
    try spec("Selected-line index operations") {
      context("with a replacement") {
        it(
          "stages and unstages one replacement side without modifying the workspace",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, type: .addition))
          XCTAssertEqual(fixture.indexBytes(), Data("old\nnew\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
        }
      }

      context("with new or deleted files") {
        it(
          "stages partial additions and removes a fully unstaged new entry",
          using: repositories
        ) { fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("one\n".utf8))
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertNil(fixture.indexBytes())
          XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.url.path))
        }

        it(
          "stages and restores only the selected deleted lines",
          using: repositories
        ) { fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("two\n".utf8))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("one\ntwo\n".utf8))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage))
          XCTAssertNil(fixture.indexBytes())
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("one\n".utf8))
        }
      }

      context("with executable and unterminated content") {
        it("preserves executable modes and exact bytes", using: repositories) {
          fixture in
          try fixture.write("old\r\nlast")
          try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: fixture.url.path)
          try fixture.repository.stage(file: fixture.path)
          try fixture.repository.index?.refresh()
          try fixture.repository.commit(
            message: "executable baseline", amend: false)
          try fixture.write("new\r\nlast")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage))
          XCTAssertEqual(fixture.indexBytes(), Data("new\r\nlast".utf8))
          XCTAssertEqual(
            GitIndex(repository: fixture.repository.gitRepo)?.entry(
              at: fixture.path)?.gitEntry.mode, 0o100755)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("old\r\nlast".utf8))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard))
          let attrs = try FileManager.default.attributesOfItem(
            atPath: fixture.url.path)
          XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o755)
        }
      }
    }
  }

  func testWorkspaceActions() throws
  {
    try spec("Selected-line discard operations") {
      context("with replacement text") {
        it(
          "restores the deleted side while keeping the new text",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, type: .deletion))
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("old\nnew\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
        }
      }

      context("with untracked or deleted files") {
        it(
          "preserves partial additions and removes a fully discarded untracked file",
          using: repositories
        ) { fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, indices: [0]))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("two\n".utf8))
          XCTAssertNil(fixture.indexBytes())
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
          XCTAssertNil(fixture.indexBytes())
        }

        it(
          "recreates a deleted file with only the selected old lines",
          using: repositories
        ) { fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, indices: [1]))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("two\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("one\ntwo\n".utf8))
        }
      }

      context("with file metadata and write failures") {
        it(
          "preserves extended attributes and exact permissions",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "old\nfirst\nsecond\n")
          try FileManager.default.setAttributes(
            [.posixPermissions: 0o751],
            ofItemAtPath: fixture.url.path)
          let name = "com.example.xit.line-selection"
          let value = Data([0, 1, 2, 255])
          XCTAssertEqual(
            value.withUnsafeBytes {
              setxattr(fixture.url.path, name, $0.baseAddress, $0.count, 0, 0)
            }, 0)

          let operation = try fixture.request(
            fixture.snapshot(), .discard, indices: [1])
          try fixture.repository.applyLineSelection(operation)
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("old\nsecond\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          var restored = Data(count: value.count)
          let count = restored.withUnsafeMutableBytes {
            getxattr(fixture.url.path, name, $0.baseAddress, $0.count, 0, 0)
          }
          XCTAssertEqual(count, value.count)
          XCTAssertEqual(restored, value)
          let attributes = try FileManager.default.attributesOfItem(
            atPath: fixture.url.path)
          XCTAssertEqual(
            (attributes[.posixPermissions] as? NSNumber)?.intValue,
            0o751)
        }

        it(
          "leaves the original file and index unchanged when replacement fails",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          let operation = try fixture.request(fixture.snapshot(), .discard)
          let directory = fixture.repository.repoURL.path
          let attributes = try FileManager.default.attributesOfItem(
            atPath: directory)
          let permissions = try XCTUnwrap(attributes[.posixPermissions])
          try FileManager.default.setAttributes(
            [.posixPermissions: 0o555],
            ofItemAtPath: directory)
          defer {
            try? FileManager.default.setAttributes(
              [.posixPermissions: permissions],
              ofItemAtPath: directory)
          }

          XCTAssertThrowsError(
            try fixture.repository.applyLineSelection(operation))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
        }
      }
    }
  }

  func testValidation() throws
  {
    try spec("Selected-line persistence validation") {
      context("after sources change") {
        it(
          "rejects changed workspace, index, and HEAD snapshots",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          let stale = try fixture.request(fixture.snapshot(), .stage)
          try fixture.write("external\n")
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(stale))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("external\n".utf8))
          let staleIndex = try fixture.request(fixture.snapshot(), .discard)
          try fixture.repository.stage(file: fixture.path)
          XCTAssertThrowsError(
            try fixture.repository.applyLineSelection(staleIndex))
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("external\n".utf8))
          try fixture.write("more\n")
          let staleHead = try fixture.request(fixture.snapshot(), .stage)
          try fixture.repository.index?.refresh()
          try fixture.repository.commit(message: "head changed", amend: false)
          XCTAssertThrowsError(
            try fixture.repository.applyLineSelection(staleHead))
          XCTAssertEqual(fixture.indexBytes(), Data("external\n".utf8))
        }

        it(
          "rejects pending deletion after content or mode changes",
          using: repositories
        ) { fixture in
          try fixture.write("one\ntwo\n")
          let deletion = try fixture.request(fixture.snapshot(), .discard)
          XCTAssertNil(try deletion.result().version)
          try fixture.write("one\ntwo\nexternal\n")
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(deletion))
          XCTAssertEqual(
            try Data(contentsOf: fixture.url), Data("one\ntwo\nexternal\n".utf8))
          let changedMode = try fixture.request(fixture.snapshot(), .discard)
          try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: fixture.url.path)
          XCTAssertThrowsError(
            try fixture.repository.applyLineSelection(changedMode))
          XCTAssertTrue(FileManager.default.fileExists(atPath: fixture.url.path))
          XCTAssertNil(fixture.indexBytes())
        }
      }

      context("with unsupported changes") {
        it(
          "excludes filters, unsupported encodings, and symlinks",
          using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          let attributes = fixture.repository.repoURL.appendingPathComponent(
            ".gitattributes")
          try Data("selected.txt filter=example\n".utf8).write(to: attributes)
          XCTAssertNil(
            try fixture.repository.lineSnapshot(
              path: fixture.path, context: .workspace))
          try FileManager.default.removeItem(at: attributes)
          try Data([0xff, 0xfe, 0x61, 0x00]).write(to: fixture.url)
          XCTAssertNil(
            try fixture.repository.lineSnapshot(
              path: fixture.path, context: .workspace))
          try FileManager.default.removeItem(at: fixture.url)
          try FileManager.default.createSymbolicLink(
            atPath: fixture.url.path, withDestinationPath: "file1.txt")
          XCTAssertNil(
            try? fixture.repository.lineSnapshot(
              path: fixture.path, context: .workspace))
        }

        it(
          "excludes renames in workspace, index, and amend contexts",
          using: repositories
        ) { fixture in
          try fixture.seed("body\n", new: "body\n")
          let moved = fixture.repository.repoURL.appendingPathComponent(
            "moved.txt")
          try FileManager.default.moveItem(at: fixture.url, to: moved)
          XCTAssertNil(
            try fixture.repository.lineSnapshot(
              path: "moved.txt", context: .workspace))
          XCTAssertNil(
            try fixture.repository.lineSnapshot(
              path: fixture.path, context: .workspace))
          try fixture.repository.stage(file: fixture.path)
          try fixture.repository.stage(file: "moved.txt")
          XCTAssertNil(
            try fixture.repository.lineSnapshot(path: "moved.txt", context: .index)
          )
          try fixture.repository.index?.refresh()
          try fixture.repository.commit(message: "renamed", amend: false)
          XCTAssertNil(
            try fixture.repository.lineSnapshot(path: "moved.txt", context: .amend)
          )
        }
      }

      context("with a locked index") {
        it(
          "leaves index bytes and workspace content unchanged", using: repositories
        ) { fixture in
          try fixture.seed("old\n", new: "new\n")
          let operation = try fixture.request(fixture.snapshot(), .stage)
          let indexURL = fixture.repository.repoURL.appendingPathComponent(
            ".git/index")
          let originalIndex = try Data(contentsOf: indexURL)
          let lock = fixture.repository.repoURL.appendingPathComponent(
            ".git/index.lock")
          try Data().write(to: lock)
          defer { try? FileManager.default.removeItem(at: lock) }
          XCTAssertThrowsError(
            try fixture.repository.applyLineSelection(operation))
          XCTAssertEqual(try Data(contentsOf: indexURL), originalIndex)
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
        }
      }
    }
  }

  func testBaselinesAndSelectionRefresh() throws
  {
    try spec("Baselines and preserved selections") {
      context("in amend mode") {
        it("unstages against the parent of HEAD", using: repositories) { fixture in
          try fixture.seed("parent\n", new: "head\n")
          try fixture.repository.stage(file: fixture.path)
          try fixture.repository.index?.refresh()
          try fixture.repository.commit(message: "head", amend: false)
          let diff = try fixture.snapshot(.amend)
          XCTAssertEqual(diff.old?.data, Data("parent\n".utf8))
          try fixture.repository.applyLineSelection(
            fixture.request(diff, .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("parent\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("head\n".utf8))
        }
      }

      context("after staging an earlier insertion") {
        it(
          "remaps a later selection and stages it without reselecting",
          using: repositories
        ) { fixture in
          let old = (1...30).map { "line \($0)\n" }.joined()
          let new = old.replacingOccurrences(
            of: "line 2\n", with: "line 2\nextra\n"
          )
          .replacingOccurrences(of: "line 28\n", with: "changed\n")
          try fixture.seed(old, new: new)
          let before = try fixture.snapshot()
          XCTAssertEqual(before.hunks.count, 2)
          let first = try fixture.request(before, .stage)
          let later = try fixture.request(before, .stage, hunk: 1)
          let result = try first.result()
          try fixture.repository.applyLineSelection(first)
          let after = try fixture.snapshot()
          let mapping = after.remappedSelection(
            after: first, result: result, rows: Array(later.rows))
          XCTAssertEqual(mapping.count, later.rows.count)
          let next = try after.request(
            action: .stage, hunk: 0, rows: Array(mapping.values))
          try fixture.repository.applyLineSelection(next)
          XCTAssertEqual(fixture.indexBytes(), Data(new.utf8))
        }
      }
    }
  }
}
