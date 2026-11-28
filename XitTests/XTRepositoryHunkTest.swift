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

private struct SelectionRefresh
{
  let old, new: String
  let before, after: LineDiffSnapshot
  let first, later: SelectedLineRequest
  let result: SelectedLineResult

  var mapping: [String: String]
  {
    after.remappedSelection(after: first, result: result,
                            rows: Array(first.rows.union(later.rows)))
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

  init(initialCommit: Bool = true) throws
  {
    XTRepository.initialize()

    let root = FileManager.default.temporaryDirectory
      .appendingPathComponent("LineSelection-" + UUID().uuidString)

    try FileManager.default.createDirectory(
      at: root,
      withIntermediateDirectories: true)
    do {
      repository = try XTRepository(emptyURL: root)
      if initialCommit {
        try Data("some text".utf8).write(
          to: root.appendingPathComponent("file1.txt"))
        try repository.stage(file: "file1.txt")
        try repository.commit(message: "commit", amend: false)
      }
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

  func seedExecutableReplacement() throws
  {
    try write("old\r\nlast")
    try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                         ofItemAtPath: url.path)
    try repository.stage(file: path)
    try repository.index?.refresh()
    try repository.commit(message: "executable baseline", amend: false)
    try write("new\r\nlast")
  }

  func discardWithMetadata() throws -> (name: String, value: Data)
  {
    let name = "com.example.xit.line-selection"
    let value = Data([0, 1, 2, 255])

    try seed("old\n", new: "old\nfirst\nsecond\n")
    try FileManager.default.setAttributes([.posixPermissions: 0o751],
                                         ofItemAtPath: url.path)
    XCTAssertEqual(value.withUnsafeBytes {
      setxattr(url.path, name, $0.baseAddress, $0.count, 0, 0)
    }, 0)
    try repository.applyLineSelection(
      request(snapshot(), .discard, indices: [1]))
    return (name, value)
  }

  func withReadOnlyDirectory(_ body: () throws -> Void) throws
  {
    let directory = repository.repoURL.path
    let attributes = try FileManager.default.attributesOfItem(atPath: directory)
    let permissions = try XCTUnwrap(attributes[.posixPermissions])

    try FileManager.default.setAttributes([.posixPermissions: 0o555],
                                         ofItemAtPath: directory)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: permissions],
                                             ofItemAtPath: directory)
    }
    try body()
  }

  func renameFile(context: LineDiffContext) throws -> String
  {
    let name = "moved.txt"
    let moved = repository.repoURL.appendingPathComponent(name)

    try seed("body\n", new: "body\n")
    try FileManager.default.moveItem(at: url, to: moved)
    if context != .workspace {
      try repository.stage(file: path)
      try repository.stage(file: name)
    }
    if context == .amend {
      try repository.index?.refresh()
      try repository.commit(message: "renamed", amend: false)
    }
    return name
  }

  func selectionRefresh(_ action: LineDiffAction) throws -> SelectionRefresh
  {
    let old = (1...30).map {
      $0.isMultiple(of: 7) ? "repeat\n" : "line \($0)\n"
    }.joined()
    let new = old.replacingOccurrences(of: "line 2\n",
                                       with: "line 2\nrepeat\n")
                 .replacingOccurrences(of: "line 27\n",
                                       with: "repeat\n")
    let context: LineDiffContext = action == .unstage ? .index : .workspace

    try seed(old, new: new)
    if action == .unstage {
      try repository.stage(file: path)
      try repository.index?.refresh()
    }

    let before = try snapshot(context)
    let first = try request(before, action)
    let later = try request(before, action, hunk: 1)
    let result = try first.result()

    try repository.applyLineSelection(first)

    let after = try snapshot(context)

    return .init(old: old, new: new, before: before, after: after,
                 first: first, later: later, result: result)
  }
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
        it("stages only the added side without modifying the workspace",
           using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, type: .addition))
          XCTAssertEqual(fixture.indexBytes(), Data("old\nnew\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
        }

        it("unstages the added side without modifying the workspace",
           using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, type: .addition))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
        }
      }

      context("with a new file") {
        it("stages only the selected addition", using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("one\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
        }

        it("removes the entry when all staged lines are unstaged",
           using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertNil(fixture.indexBytes())
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
        }
      }

      context("with a deleted file") {
        it("stages only the selected deletion", using: repositories) {
          fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("two\n".utf8))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
        }

        it("restores a partially staged deletion to the index",
           using: repositories) {
          fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("one\ntwo\n".utf8))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
        }

        it("removes a fully staged deletion from the index",
           using: repositories) {
          fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage))
          XCTAssertNil(fixture.indexBytes())
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
        }

        it("restores only the selected line from a fully staged deletion",
           using: repositories) {
          fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("one\n".utf8))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
        }
      }

      context("with executable and unterminated content") {
        it("preserves the mode and exact bytes when staging",
           using: repositories) {
          fixture in
          try fixture.seedExecutableReplacement()
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage))
          XCTAssertEqual(fixture.indexBytes(), Data("new\r\nlast".utf8))
          XCTAssertEqual(GitIndex(repository: fixture.repository.gitRepo)?.entry(
            at: fixture.path)?.gitEntry.mode, 0o100755)
        }

        it("preserves the mode and exact bytes when unstaging",
           using: repositories) {
          fixture in
          try fixture.seedExecutableReplacement()
          try fixture.repository.stage(file: fixture.path)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(.index), .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("old\r\nlast".utf8))
          XCTAssertEqual(GitIndex(repository: fixture.repository.gitRepo)?.entry(
            at: fixture.path)?.gitEntry.mode, 0o100755)
        }
      }
    }
  }

  func testWorkspaceActions() throws
  {
    try spec("Selected-line discard operations") {
      context("with replacement text") {
        it("restores the deleted side while keeping the new text",
           using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, type: .deletion))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("old\nnew\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
        }
      }

      context("with an untracked file") {
        it("preserves the unselected additions", using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, indices: [0]))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("two\n".utf8))
          XCTAssertNil(fixture.indexBytes())
        }

        it("removes the file when its remaining lines are discarded",
           using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, indices: [0]))
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard))
          XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.url.path))
          XCTAssertNil(fixture.indexBytes())
        }
      }

      context("with a deleted file") {
        it("recreates the file with only the selected old lines",
           using: repositories) {
          fixture in
          try fixture.seed("one\ntwo\n", new: nil)
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard, indices: [1]))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("two\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("one\ntwo\n".utf8))
        }
      }

      context("with executable and unterminated content") {
        it("preserves the mode and exact bytes when discarding",
           using: repositories) {
          fixture in
          try fixture.seedExecutableReplacement()
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .discard))

          let attributes = try FileManager.default.attributesOfItem(
            atPath: fixture.url.path)

          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("old\r\nlast".utf8))
          XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o755)
        }
      }

      context("with file metadata") {
        it("preserves extended attributes while replacing only the selected lines",
           using: repositories) {
          fixture in
          let attribute = try fixture.discardWithMetadata()
          var restored = Data(count: attribute.value.count)
          let count = restored.withUnsafeMutableBytes {
            getxattr(fixture.url.path, attribute.name, $0.baseAddress, $0.count, 0, 0)
          }

          XCTAssertEqual(count, attribute.value.count)
          XCTAssertEqual(restored, attribute.value)
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("old\nsecond\n".utf8))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
        }

        it("preserves exact file permissions", using: repositories) {
          fixture in
          _ = try fixture.discardWithMetadata()

          let attributes = try FileManager.default.attributesOfItem(
            atPath: fixture.url.path)

          XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o751)
        }
      }

      context("when replacement fails") {
        it("leaves the original file and index unchanged",
           using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")

          let operation = try fixture.request(fixture.snapshot(), .discard)

          try fixture.withReadOnlyDirectory {
            XCTAssertThrowsError(try fixture.repository.applyLineSelection(operation))
            XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
            XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          }
        }
      }
    }
  }

  func testValidation() throws
  {
    try spec("Selected-line persistence validation") {
      context("after sources change") {
        it("rejects a changed workspace snapshot", using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")

          let stale = try fixture.request(fixture.snapshot(), .stage)

          try fixture.write("external\n")
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(stale))
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("external\n".utf8))
        }

        it("rejects a changed index snapshot", using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "external\n")

          let stale = try fixture.request(fixture.snapshot(), .discard)

          try fixture.repository.stage(file: fixture.path)
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(stale))
          XCTAssertEqual(fixture.indexBytes(), Data("external\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("external\n".utf8))
        }

        it("rejects a changed HEAD snapshot", using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "external\n")
          try fixture.repository.stage(file: fixture.path)
          try fixture.write("more\n")

          let stale = try fixture.request(fixture.snapshot(), .stage)

          try fixture.repository.index?.refresh()
          try fixture.repository.commit(message: "head changed", amend: false)
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(stale))
          XCTAssertEqual(fixture.indexBytes(), Data("external\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("more\n".utf8))
        }
      }

      context("with a pending untracked-file deletion") {
        it("rejects changed content", using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")

          let deletion = try fixture.request(fixture.snapshot(), .discard)

          XCTAssertNil(try deletion.result().version)
          try fixture.write("one\ntwo\nexternal\n")
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(deletion))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\nexternal\n".utf8))
          XCTAssertNil(fixture.indexBytes())
        }

        it("rejects a changed mode", using: repositories) {
          fixture in
          try fixture.write("one\ntwo\n")

          let deletion = try fixture.request(fixture.snapshot(), .discard)

          XCTAssertNil(try deletion.result().version)
          try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                               ofItemAtPath: fixture.url.path)
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(deletion))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
          XCTAssertNil(fixture.indexBytes())
        }
      }

      context("with unsupported changes") {
        it("excludes content filters", using: repositories) {
          fixture in
          let attributes = fixture.repository.repoURL.appendingPathComponent(".gitattributes")

          try fixture.seed("old\n", new: "new\n")
          try Data("selected.txt filter=example\n".utf8).write(to: attributes)
          XCTAssertNil(try fixture.repository.lineSnapshot(path: fixture.path,
                                                          context: .workspace))
        }

        it("excludes unsupported encodings", using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")
          try Data([0xff, 0xfe, 0x61, 0x00]).write(to: fixture.url)
          XCTAssertNil(try fixture.repository.lineSnapshot(path: fixture.path,
                                                          context: .workspace))
        }

        it("excludes symlinks", using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")
          try FileManager.default.removeItem(at: fixture.url)
          try FileManager.default.createSymbolicLink(atPath: fixture.url.path,
                                                    withDestinationPath: "file1.txt")
          XCTAssertNil(try fixture.repository.lineSnapshot(path: fixture.path,
                                                          context: .workspace))
        }

        for diffContext in [LineDiffContext.workspace, .index, .amend] {
          context("with a rename in the \(diffContext.rawValue) diff") {
            it("excludes the renamed file", using: repositories) {
              fixture in
              let moved = try fixture.renameFile(context: diffContext)

              XCTAssertNil(try fixture.repository.lineSnapshot(path: moved,
                                                              context: diffContext))
              if diffContext == .workspace {
                XCTAssertNil(try fixture.repository.lineSnapshot(path: fixture.path,
                                                                context: diffContext))
              }
            }
          }
        }
      }

      context("with a locked index") {
        it("leaves index bytes and workspace content unchanged",
           using: repositories) {
          fixture in
          try fixture.seed("old\n", new: "new\n")

          let operation = try fixture.request(fixture.snapshot(), .stage)
          let indexURL = fixture.repository.repoURL.appendingPathComponent(".git/index")
          let originalIndex = try Data(contentsOf: indexURL)
          let lock = fixture.repository.repoURL.appendingPathComponent(".git/index.lock")

          try Data().write(to: lock)
          defer { try? FileManager.default.removeItem(at: lock) }
          XCTAssertThrowsError(try fixture.repository.applyLineSelection(operation))
          XCTAssertEqual(try Data(contentsOf: indexURL), originalIndex)
          XCTAssertEqual(fixture.indexBytes(), Data("old\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("new\n".utf8))
        }
      }
    }
  }

  func testEmptyBaselines() throws
  {
    let emptyRepositories = MainActorFixture {
      try LineSelectionRepositoryFixture(initialCommit: false)
    } cleanup: { fixture in
      try fixture.close()
    }

    try spec("Line selections without a parent commit") {
      context("before the first commit") {
        it("stages selected additions against an absent baseline", using: emptyRepositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.applyLineSelection(
            fixture.request(fixture.snapshot(), .stage, indices: [0]))
          XCTAssertEqual(fixture.indexBytes(), Data("one\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
        }

        it("unstages additions back to an absent entry", using: emptyRepositories) {
          fixture in
          try fixture.write("one\ntwo\n")
          try fixture.repository.stage(file: fixture.path)

          let snapshot = try fixture.snapshot(.index)

          XCTAssertNil(snapshot.old)
          try fixture.repository.applyLineSelection(fixture.request(snapshot, .unstage))
          XCTAssertNil(fixture.indexBytes())
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("one\ntwo\n".utf8))
        }
      }

      context("when amending the root commit") {
        it("unstages against an absent parent baseline", using: emptyRepositories) {
          fixture in
          try fixture.seed("root\n", new: "root\n")

          let snapshot = try fixture.snapshot(.amend)

          XCTAssertNil(snapshot.old)
          try fixture.repository.applyLineSelection(fixture.request(snapshot, .unstage))
          XCTAssertNil(fixture.indexBytes())
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("root\n".utf8))
        }
      }
    }
  }

  func testBaselinesAndSelectionRefresh() throws
  {
    try spec("Baselines and preserved selections") {
      context("in amend mode") {
        it("unstages against the parent of HEAD", using: repositories) {
          fixture in
          try fixture.seed("parent\n", new: "head\n")
          try fixture.repository.stage(file: fixture.path)
          try fixture.repository.index?.refresh()
          try fixture.repository.commit(message: "head", amend: false)

          let diff = try fixture.snapshot(.amend)

          XCTAssertEqual(diff.old?.data, Data("parent\n".utf8))
          try fixture.repository.applyLineSelection(fixture.request(diff, .unstage))
          XCTAssertEqual(fixture.indexBytes(), Data("parent\n".utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data("head\n".utf8))
        }
      }

      context("after staging an earlier insertion") {
        it("preserves the later selection after hunk renumbering",
           using: repositories) {
          fixture in
          let refresh = try fixture.selectionRefresh(.stage)

          XCTAssertEqual(refresh.before.hunks.count, 2)
          XCTAssertEqual(refresh.after.hunks.count, 1)
          XCTAssertEqual(Set(refresh.mapping.keys), refresh.later.rows)
        }

        it("stages the remapped selection without selecting again",
           using: repositories) {
          fixture in
          let refresh = try fixture.selectionRefresh(.stage)
          let next = try refresh.after.request(action: .stage, hunk: 0,
                                               rows: Array(refresh.mapping.values))

          try fixture.repository.applyLineSelection(next)
          XCTAssertEqual(fixture.indexBytes(), Data(refresh.new.utf8))
          XCTAssertEqual(try Data(contentsOf: fixture.url), Data(refresh.new.utf8))
        }
      }
    }
  }

  func testReverseSelectionRefresh() throws
  {
    try spec("Selections after reversing an edit") {
      for action in [LineDiffAction.unstage, .discard] {
        let operation = action == .unstage ? "unstaging" : "discarding"

        context("after \(operation) an earlier insertion") {
          it("preserves only the other hunk's selection after renumbering",
             using: repositories) {
            fixture in
            let refresh = try fixture.selectionRefresh(action)

            XCTAssertEqual(refresh.before.hunks.count, 2)
            XCTAssertEqual(refresh.after.hunks.count, 1)
            XCTAssertEqual(Set(refresh.mapping.keys), refresh.later.rows)
          }

          it("maps repeated text to the same changed lines",
             using: repositories) {
            fixture in
            let refresh = try fixture.selectionRefresh(action)
            let mapping = refresh.mapping

            for id in refresh.later.rows {
              let original = try XCTUnwrap(refresh.before.row(id))
              let mappedID = try XCTUnwrap(mapping[id])
              let mapped = try XCTUnwrap(refresh.after.row(mappedID))

              XCTAssertEqual(mapped.data, original.data)
              XCTAssertEqual(mapped.key.type, original.key.type)
              XCTAssertEqual(mapped.key.oldLine, original.key.oldLine)
              XCTAssertEqual(mapped.key.newLine,
                             original.key.newLine > 0 ? original.key.newLine - 1 : -1)
            }
          }

          it("applies the remapped selection without selecting again",
             using: repositories) {
            fixture in
            let refresh = try fixture.selectionRefresh(action)
            let next = try refresh.after.request(action: action, hunk: 0,
                                                 rows: Array(refresh.mapping.values))

            try fixture.repository.applyLineSelection(next)
            XCTAssertEqual(fixture.indexBytes(), Data(refresh.old.utf8))
            XCTAssertEqual(try Data(contentsOf: fixture.url),
                           Data((action == .unstage ? refresh.new : refresh.old).utf8))
          }

          it("drops the selection when an external edit shifts identical text",
             using: repositories) {
            fixture in
            let refresh = try fixture.selectionRefresh(action)
            let expected = try XCTUnwrap(refresh.result.version)

            try fixture.write("repeat\n" + String(decoding: expected.data, as: UTF8.self))
            if action == .unstage {
              try fixture.repository.stage(file: fixture.path)
              try fixture.repository.index?.refresh()
            }

            let changed = try fixture.snapshot(refresh.before.context)
            let mapping = changed.remappedSelection(after: refresh.first,
                                                    result: refresh.result,
                                                    rows: Array(refresh.later.rows))

            XCTAssertTrue(mapping.isEmpty)
          }
        }
      }
    }
  }
}
