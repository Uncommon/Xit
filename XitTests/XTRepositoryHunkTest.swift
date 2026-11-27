import Darwin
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

final class LineSelectionRepositoryTests: XTTest
{
  private let path = "selected.txt"
  private var url: URL { repository.repoURL.appendingPathComponent(path) }

  private func write(_ text: String) throws
  { try Data(text.utf8).write(to: url) }

  private func seed(_ old: String, new: String?) throws
  {
    try write(old)
    try repository.stage(file: path)
    try repository.index?.refresh()
    try repository.commit(message: "baseline", amend: false)
    if let new { try write(new) }
    else { try FileManager.default.removeItem(at: url) }
  }

  private func snapshot(_ context: LineDiffContext = .workspace,
                        whitespace: WhitespaceSetting = .showAll) throws -> LineDiffSnapshot
  {
    try XCTUnwrap(repository.lineSnapshot(path: path, context: context,
                                          whitespace: whitespace, contextLines: 2))
  }

  private func request(_ snapshot: LineDiffSnapshot, _ action: LineDiffAction,
                       hunk: Int = 0,
                       type: DiffLineType? = nil,
                       indices: [Int]? = nil) throws -> SelectedLineRequest
  {
    let rows = snapshot.hunks[hunk].rows.enumerated().compactMap { index, row -> String? in
      row.isChange && (type == nil || row.key.type == type) && (indices == nil || indices!.contains(index))
        ? "\(hunk):\(index)" : nil
    }
    return try snapshot.request(action: action, hunk: hunk, rows: rows)
  }

  private func indexBytes() -> Data?
  { repository.stagedBlob(file: path)?.makeData() }

  func testStageAndUnstageOnlySelectedReplacementSide() throws
  {
    try seed("old\n", new: "new\n")
    try repository.applyLineSelection(request(snapshot(), .stage, type: .addition))
    XCTAssertEqual(indexBytes(), Data("old\nnew\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("new\n".utf8))
    try repository.applyLineSelection(request(snapshot(.index), .unstage))
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("new\n".utf8))
  }

  func testDiscardRestoresOnlySelectedDeletion() throws
  {
    try seed("old\n", new: "new\n")
    try repository.applyLineSelection(request(snapshot(), .discard, type: .deletion))
    XCTAssertEqual(try Data(contentsOf: url), Data("old\nnew\n".utf8))
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
  }

  func testPartialNewFileAndFullUnstage() throws
  {
    try write("one\ntwo\n")
    try repository.applyLineSelection(request(snapshot(), .stage, indices: [0]))
    XCTAssertEqual(indexBytes(), Data("one\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("one\ntwo\n".utf8))
    try repository.applyLineSelection(request(snapshot(.index), .unstage))
    XCTAssertNil(indexBytes())
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
  }

  func testPartialAndCompleteUntrackedDiscard() throws
  {
    try write("one\ntwo\n")
    try repository.applyLineSelection(request(snapshot(), .discard, indices: [0]))
    XCTAssertEqual(try Data(contentsOf: url), Data("two\n".utf8))
    XCTAssertNil(indexBytes())
    try repository.applyLineSelection(request(snapshot(), .discard))
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    XCTAssertNil(indexBytes())
  }

  func testPartialDeletedFileStageAndUnstage() throws
  {
    try seed("one\ntwo\n", new: nil)
    try repository.applyLineSelection(request(snapshot(), .stage, indices: [0]))
    XCTAssertEqual(indexBytes(), Data("two\n".utf8))
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    try repository.applyLineSelection(request(snapshot(.index), .unstage))
    XCTAssertEqual(indexBytes(), Data("one\ntwo\n".utf8))
    XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    try repository.applyLineSelection(request(snapshot(), .stage))
    XCTAssertNil(indexBytes())
    try repository.applyLineSelection(request(snapshot(.index), .unstage, indices: [0]))
    XCTAssertEqual(indexBytes(), Data("one\n".utf8))
  }

  func testPartialDeletedFileDiscardCreatesOnlySelectedLines() throws
  {
    try seed("one\ntwo\n", new: nil)
    try repository.applyLineSelection(request(snapshot(), .discard, indices: [1]))
    XCTAssertEqual(try Data(contentsOf: url), Data("two\n".utf8))
    XCTAssertEqual(indexBytes(), Data("one\ntwo\n".utf8))
  }

  func testExecutableModeAndUnterminatedBytesSurvive() throws
  {
    try write("old\r\nlast")
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    try repository.stage(file: path)
    try repository.index?.refresh()
    try repository.commit(message: "executable baseline", amend: false)
    try write("new\r\nlast")
    try repository.applyLineSelection(request(snapshot(), .stage))
    XCTAssertEqual(indexBytes(), Data("new\r\nlast".utf8))
    XCTAssertEqual(GitIndex(repository: repository.gitRepo)?.entry(at: path)?.gitEntry.mode, 0o100755)
    try repository.applyLineSelection(request(snapshot(.index), .unstage))
    XCTAssertEqual(indexBytes(), Data("old\r\nlast".utf8))
    try repository.applyLineSelection(request(snapshot(), .discard))
    let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
    XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o755)
  }

  func testStaleWorkspaceIndexAndHeadRejectWithoutWrites() throws
  {
    try seed("old\n", new: "new\n")
    let stale = try request(snapshot(), .stage)
    try write("external\n")
    XCTAssertThrowsError(try repository.applyLineSelection(stale))
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("external\n".utf8))
    let staleIndex = try request(snapshot(), .discard)
    try repository.stage(file: path)
    XCTAssertThrowsError(try repository.applyLineSelection(staleIndex))
    XCTAssertEqual(try Data(contentsOf: url), Data("external\n".utf8))
    try write("more\n")
    let staleHead = try request(snapshot(), .stage)
    try repository.index?.refresh()
    try repository.commit(message: "head changed", amend: false)
    XCTAssertThrowsError(try repository.applyLineSelection(staleHead))
    XCTAssertEqual(indexBytes(), Data("external\n".utf8))
  }

  func testAmendUsesParentInsteadOfHead() throws
  {
    try seed("parent\n", new: "head\n")
    try repository.stage(file: path)
    try repository.index?.refresh()
    try repository.commit(message: "head", amend: false)
    let diff = try snapshot(.amend)
    XCTAssertEqual(diff.old?.data, Data("parent\n".utf8))
    try repository.applyLineSelection(request(diff, .unstage))
    XCTAssertEqual(indexBytes(), Data("parent\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("head\n".utf8))
  }

  func testUnsupportedAttributesEncodingAndSymlinks() throws
  {
    try seed("old\n", new: "new\n")
    let attributes = repository.repoURL.appendingPathComponent(".gitattributes")
    try Data("selected.txt filter=example\n".utf8).write(to: attributes)
    XCTAssertNil(try repository.lineSnapshot(path: path, context: .workspace))
    try FileManager.default.removeItem(at: attributes)
    try Data([0xff, 0xfe, 0x61, 0x00]).write(to: url)
    XCTAssertNil(try repository.lineSnapshot(path: path, context: .workspace))
    try FileManager.default.removeItem(at: url)
    try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: "file1.txt")
    XCTAssertNil(try? repository.lineSnapshot(path: path, context: .workspace))
  }

  func testSelectionPreservationAcrossAnEarlierInsertion() throws
  {
    let old = (1...30).map { "line \($0)\n" }.joined()
    let new = old.replacingOccurrences(of: "line 2\n", with: "line 2\nextra\n")
      .replacingOccurrences(of: "line 28\n", with: "changed\n")
    try seed(old, new: new)
    let before = try snapshot()
    XCTAssertEqual(before.hunks.count, 2)
    let first = try request(before, .stage)
    let later = try request(before, .stage, hunk: 1)
    let result = try first.result()
    try repository.applyLineSelection(first)
    let after = try snapshot()
    let mapping = after.remappedSelection(after: first, result: result, rows: Array(later.rows))
    XCTAssertEqual(mapping.count, later.rows.count)
    let next = try after.request(action: .stage, hunk: 0, rows: Array(mapping.values))
    try repository.applyLineSelection(next)
    XCTAssertEqual(indexBytes(), Data(new.utf8))
  }
}

extension LineSelectionRepositoryTests
{
  func testPartialDiscardPreservesExtendedAttributesAndPermissions() throws
  {
    try seed("old\n", new: "old\nfirst\nsecond\n")
    try FileManager.default.setAttributes([.posixPermissions: 0o751],
                                         ofItemAtPath: url.path)
    let name = "com.example.xit.line-selection"
    let value = Data([0, 1, 2, 255])
    XCTAssertEqual(value.withUnsafeBytes {
      setxattr(url.path, name, $0.baseAddress, $0.count, 0, 0)
    }, 0)

    let operation = try request(snapshot(), .discard, indices: [1])
    try repository.applyLineSelection(operation)
    XCTAssertEqual(try Data(contentsOf: url), Data("old\nsecond\n".utf8))
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
    var restored = Data(count: value.count)
    let count = restored.withUnsafeMutableBytes {
      getxattr(url.path, name, $0.baseAddress, $0.count, 0, 0)
    }
    XCTAssertEqual(count, value.count)
    XCTAssertEqual(restored, value)
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue,
                   0o751)
  }

  func testFailedWorkspaceReplacementLeavesOriginalAndIndexUnchanged() throws
  {
    try seed("old\n", new: "new\n")
    let operation = try request(snapshot(), .discard)
    let directory = repository.repoURL.path
    let attributes = try FileManager.default.attributesOfItem(atPath: directory)
    let permissions = try XCTUnwrap(attributes[.posixPermissions])
    try FileManager.default.setAttributes([.posixPermissions: 0o555],
                                         ofItemAtPath: directory)
    defer {
      try? FileManager.default.setAttributes([.posixPermissions: permissions],
                                            ofItemAtPath: directory)
    }

    XCTAssertThrowsError(try repository.applyLineSelection(operation))
    XCTAssertEqual(try Data(contentsOf: url), Data("new\n".utf8))
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
  }

  func testRenamesAreExcludedInWorkspaceIndexAndAmend() throws
  {
    try seed("body\n", new: "body\n")
    let moved = repository.repoURL.appendingPathComponent("moved.txt")
    try FileManager.default.moveItem(at: url, to: moved)
    XCTAssertNil(try repository.lineSnapshot(path: "moved.txt", context: .workspace))
    XCTAssertNil(try repository.lineSnapshot(path: path, context: .workspace))
    try repository.stage(file: path)
    try repository.stage(file: "moved.txt")
    XCTAssertNil(try repository.lineSnapshot(path: "moved.txt", context: .index))
    try repository.index?.refresh()
    try repository.commit(message: "renamed", amend: false)
    XCTAssertNil(try repository.lineSnapshot(path: "moved.txt", context: .amend))
  }
}


extension LineSelectionRepositoryTests
{
  func testLockedIndexDoesNotPersistSelectedChanges() throws
  {
    try seed("old\n", new: "new\n")
    let operation = try request(snapshot(), .stage)
    let indexURL = repository.repoURL.appendingPathComponent(".git/index")
    let originalIndex = try Data(contentsOf: indexURL)
    let lock = repository.repoURL.appendingPathComponent(".git/index.lock")
    try Data().write(to: lock)
    defer { try? FileManager.default.removeItem(at: lock) }
    XCTAssertThrowsError(try repository.applyLineSelection(operation))
    XCTAssertEqual(try Data(contentsOf: indexURL), originalIndex)
    XCTAssertEqual(indexBytes(), Data("old\n".utf8))
    XCTAssertEqual(try Data(contentsOf: url), Data("new\n".utf8))
  }

  func testPendingFileDeletionRejectsChangedContentAndMode() throws
  {
    try write("one\ntwo\n")
    let deletion = try request(snapshot(), .discard)
    XCTAssertNil(try deletion.result().version)
    try write("one\ntwo\nexternal\n")
    XCTAssertThrowsError(try repository.applyLineSelection(deletion))
    XCTAssertEqual(try Data(contentsOf: url), Data("one\ntwo\nexternal\n".utf8))
    let changedMode = try request(snapshot(), .discard)
    try FileManager.default.setAttributes([.posixPermissions: 0o755],
                                         ofItemAtPath: url.path)
    XCTAssertThrowsError(try repository.applyLineSelection(changedMode))
    XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    XCTAssertNil(indexBytes())
  }
}
