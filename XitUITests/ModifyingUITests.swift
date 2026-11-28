import Rundown
import XCTest
import AppKit

/// Tests that change the repository, and must therefore get a fresh copy of
/// the test repo for each run.
class ModifyingUITests: XCTestCase
{
  var env: TestRepoEnvironment!

  override func setUp()
  {
    guard let env = TestRepoEnvironment(.testApp, testName: name)
    else {
      XCTFail("Environment setup failed")
      continueAfterFailure = false
      return
    }
    
    self.env = env
  }

  func testCommitUI()
  {
    env.open()

    XCTAssert(Window.window.waitForExistence(timeout: 2))
    Sidebar.Branches.stagingCell.click()

    XCTContext.runActivity(named: "Initial empty state") {
      _ in
      XCTAssertEqual(StagedFileList.list.cells.count, 0,
                     "staged list should be empty")
      // In practice there should be one particular file, but for this test it
      // only matters that there is at least one.
      XCTAssert(WorkspaceFileList.list.cells.firstMatch.exists,
                "needs a file to stage")
      XCTAssertFalse(CommitEntry.commitButton.isEnabled,
                     "commit button should be disabled")
    }

    XCTContext.runActivity(named: "Commit message entered") {
      _ in
      CommitEntry.messageField.click()
      CommitEntry.messageField.typeText("message")

      XCTAssertFalse(CommitEntry.commitButton.isEnabled,
                     "commit button should be disabled with no staged files")
    }

    XCTContext.runActivity(named: "File staged") {
      _ in
      WorkspaceFileList.stage(item: 0)

      wait(for: [enabling(of: CommitEntry.commitButton)], timeout: 5.0)
    }

  }
  
  func testRenameBranch() throws
  {
    env.open()
    
    let oldBranchName = "and-how"
    let newBranchName = "and-then"

    Sidebar.Branches.list.staticTexts[oldBranchName].rightClick()
    Window.window.menuItems[.BranchPopup.rename].click()
    XitApp.typeText("\(newBranchName)\r")

    XCTAssertTrue(Sidebar.Branches.list.staticTexts[newBranchName]
        .waitForExistence(timeout: 1.0))

    let branches = try env.git.branches()

    XCTAssertFalse(branches.contains(oldBranchName))
    XCTAssertTrue(branches.contains(newBranchName))
  }

  func testDeleteBranch() throws
  {
    env.open()

    let branchName = "and-how"
    let sheet = XitApp.sheets.firstMatch

    XCTAssert(Window.window.waitForExistence(timeout: 2))
    try XCTContext.runActivity(named: "Cancel delete branch") {
      _ in
      Sidebar.Branches.list.staticTexts[branchName].rightClick()
      Window.window.menuItems[.BranchPopup.delete].click()

      XCTAssertTrue(sheet.exists)
      sheet.buttons["Cancel"].click()
      XCTAssertTrue(Sidebar.Branches.list.staticTexts[branchName].exists)
      XCTAssertTrue(try env.git.branches().contains(branchName))
    }

    try XCTContext.runActivity(named: "Actually delete branch") {
      _ in
      Sidebar.Branches.list.staticTexts[branchName].rightClick()
      Window.window.menuItems[.BranchPopup.delete].click()

      sheet.buttons["Delete"].click()
      wait(for: [absence(of: Sidebar.Branches.list.staticTexts[branchName])],
           timeout: 5.0)
      XCTAssertFalse(try env.git.branches().contains(branchName))
    }
  }

  func testDeleteTag() throws
  {
    let tagName = "someTag"
    let sheet = XitApp.sheets.firstMatch
    // Menu item identifier isn't getting set, unlike in the branch list
    let deleteItem = XitApp.windows.menuItems["Delete"]
    let tagCell = Sidebar.Tags.cell(named: tagName)

    // Add a tag because the test repo doesn't have any
    try env.git.run(args: ["tag", tagName])
    env.open()

    Sidebar.Tab.tags.click()

    try XCTContext.runActivity(named: "Cancel delete tag") {
      _ in
      tagCell.rightClick()
      deleteItem.click()

      XCTAssertTrue(sheet.exists)
      sheet.buttons["Cancel"].click()
      XCTAssertTrue(tagCell.exists)
      XCTAssertTrue(try env.git.tags().contains(tagName))
    }

    try XCTContext.runActivity(named: "Actually delete tag") {
      _ in
      tagCell.rightClick()
      deleteItem.click()

      sheet.buttons["Delete"].click()
      XCTAssertFalse(try env.git.tags().contains(tagName))
      wait(for: [absence(of: tagCell)], timeout: 5.0)
    }
  }

  func testSwitchBranch() throws
  {
    env.open()

    let branchText = Sidebar.Branches.currentBranchCell.staticTexts.firstMatch
    let featureBranch = "feature"

    XCTAssertEqual(branchText.stringValue, "master")

    try env.git.checkOut(branch: featureBranch)

    wait(for: [expectation(for: .init(format: "value == %@", featureBranch),
                           evaluatedWith: branchText)],
         timeout: 5)
  }
  
  func testFilterBranchFolder() throws
  {
    let folderName = "folder"
    let subBranchName = "and-why"
    
    try env.git.run(args: ["branch", "\(folderName)/\(subBranchName)"])
    env.open()
    
    let newBranchCell = Sidebar.Branches.cell(named: "new")

    XCTAssertTrue(newBranchCell.waitForExistence(timeout: 1))
    
    Sidebar.Branches.filterField.click()
    Sidebar.Branches.filterField.typeText("a")
    wait(for: [absence(of: newBranchCell)], timeout: 5.0)

    // Expand the folder
    Sidebar.Branches.list.disclosureTriangles.firstMatch.click()

    let subBranchCell = Sidebar.Branches.cell(named: subBranchName)

    XCTAssertTrue(subBranchCell.waitForExistence(timeout: 1.0))

    Sidebar.Branches.filterField.typeText("s")

    wait(for: [absence(of: subBranchCell)], timeout: 5.0)
    // folder cell is harder to find in SwiftUI version
  }
  
  func reset(modeButton: XCUIElement) throws
  {
    try XCTContext.runActivity(named: "Resetting") { _ in
      env.write("some stuff", to: "README1.txt")
      env.write("other stuff", to: "REAME_")
      try env.git.run(args: ["add", "REAME_"])

      HistoryList.row(2).rightClick()
      HistoryList.ContextMenu.resetItem.click()
      XCTAssertTrue(ResetSheet.window.waitForExistence(timeout: 0.5))
      modeButton.click()
      ResetSheet.resetButton.click()
    }
  }
  
  func testResetSoft() throws
  {
    env.open()
    
    try reset(modeButton: ResetSheet.softButton)
    Sidebar.Branches.stagingCell.click()

    // Temporary workaround
    StagedFileList.refreshButton.click()
    
    XCTAssertTrue(StagedFileList.list.outlineRows.element(boundBy: 3)
                                .waitForExistence(timeout: 1.0),
                  "list did not update")
    
    // Files added in the old HEAD are now staged, plus the file that was
    // explicitly staged before the reset
    StagedFileList.assertFiles(["README.md", "REAME_", "hero_slide1.png", "jquery-1.8.1.min.js"])
    WorkspaceFileList.assertFiles(["README1.txt", "UntrackedImage.png"])
  }
  
  func testResetMixed() throws
  {
    env.open()
    
    try reset(modeButton: ResetSheet.mixedButton)
    Sidebar.Branches.stagingCell.click()

    // Temporary workaround
    StagedFileList.refreshButton.click()

    StagedFileList.assertFiles([])
    WorkspaceFileList.assertFiles(["README.md", "README1.txt", "REAME_",
                                   "UntrackedImage.png", "hero_slide1.png",
                                   "jquery-1.8.1.min.js"])
  }
  
  func testResetHard() throws
  {
    env.open()
    
    try reset(modeButton: ResetSheet.hardButton)
    Sidebar.Branches.stagingCell.click()
    
    // Temporary workaround
    StagedFileList.refreshButton.click()

    StagedFileList.assertFiles([])
    // Untracked files survive a hard reset
    WorkspaceFileList.assertFiles(["UntrackedImage.png"])
  }
  
  func modifyAndStage(file: String, text: String) throws
  {
    env.write(text, to: file)
    try env.git.run(args: ["add", file])
  }
  
  func testFilterComments() throws
  {
    let enteredText = """
          First line
          # comment line
          Second line
          """
    let expectedText = """
          First line
          Second line
          """
    
    try modifyAndStage(file: "README1.txt", text: "some stuff")

    env.open()
    
    Sidebar.Branches.stagingCell.click()
    if (CommitEntry.stripCheck.value as? Int) == 0 {
      CommitEntry.stripCheck.click()
    }
    CommitEntry.messageField.click()
    CommitEntry.messageField.typeText(enteredText)
    CommitEntry.commitButton.click()
    HistoryList.row("First line ⋯").click()
    XCTAssertEqual(CommitHeader.messageField.stringValue, expectedText)
  }
  
  func testDontFilterComments() throws
  {
    let enteredText = """
          First line
          # comment line
          Second line
          """

    try modifyAndStage(file: "README1.txt", text: "some stuff")

    env.open()
    
    Sidebar.Branches.stagingCell.click()
    if (CommitEntry.stripCheck.value as? Int) != 0 {
      CommitEntry.stripCheck.click()
    }
    CommitEntry.messageField.click()
    CommitEntry.messageField.typeText(enteredText)
    CommitEntry.commitButton.click()
    HistoryList.row("First line ⋯").click()
    XCTAssertEqual(CommitHeader.messageField.stringValue, enteredText)
  }

  func testClean()
  {
    env.open()

    Toolbar.clean.click()
    CleanSheet.fileMode.click()
    CleanSheet.FileMode.ignored.click()

    XCTContext.runActivity(named: "Clean selected") { _ in
      let firstIgnoredURL = env.repoURL.appendingPathComponent(".DS_Store")

      XCTAssertTrue(FileManager.default.fileExists(atPath: firstIgnoredURL.path))

      CleanSheet.window.cells.firstMatch.click()
      CleanSheet.cleanSelectedButton.click()
      XitApp.sheets.buttons["Delete"].click()

      XCTAssertFalse(FileManager.default.fileExists(atPath: firstIgnoredURL.path))
      CleanSheet.assertCleanFiles(["joshaber.pbxuser", "joshaber.perspectivev3"])
      XCTAssertTrue(CleanSheet.window.cells.firstMatch.isEnabled)
      XCTAssertTrue(CleanSheet.cleanSelectedButton.isEnabled)
    }

    XCTContext.runActivity(named: "Clean all") { _ in
      CleanSheet.cleanAllButton.click()
      XitApp.sheets.buttons["Delete"].click()

      CleanSheet.assertCleanFiles([])
      XCTAssertFalse(CleanSheet.cleanAllButton.isEnabled)
    }
  }

  func testRenameFile() throws
  {
    env.open()

    let oldName = "README1.txt"
    let newName = "RENAMED.txt"
    let oldURL = env.repoURL.appendingPathComponent(oldName)
    let newURL = env.repoURL.appendingPathComponent(newName)

    try XCTContext.runActivity(named: "Rename") { _ in
      try FileManager.default.moveItem(at: oldURL, to: newURL)

      Sidebar.Branches.stagingCell.click()
      StagedFileList.assertFiles([])
      WorkspaceFileList.assertFiles([newName, "UntrackedImage.png"])
    }

    XCTContext.runActivity(named: "Stage") { _ in
      WorkspaceFileList.stage(item: 0)

      Thread.sleep(forTimeInterval: 0.5)
      StagedFileList.assertFiles([newName])
      WorkspaceFileList.assertFiles(["UntrackedImage.png"])
    }

    XCTContext.runActivity(named: "Unstage") { _ in
      StagedFileList.unstage(item: 0)

      Thread.sleep(forTimeInterval: 0.5)
      StagedFileList.assertFiles([])
      WorkspaceFileList.assertFiles([newName, "UntrackedImage.png"])
    }
  }
}

@MainActor
private final class LineSelectionUIFixture
{
  let env: TestRepoEnvironment

  init() throws
  {
    env = try XCTUnwrap(
      TestRepoEnvironment(
        .testApp,
        testName: "LineSelection-" + UUID().uuidString))
  }

  func close()
  {
    XitApp.terminate()
  }

  func openLineSelectionFile(_ name: String) throws
  {
    env.open()
    XCTAssertTrue(Window.window.waitForExistence(timeout: 5))
    Sidebar.Branches.stagingCell.click()
    let row = WorkspaceFileList.fileRow(named: name)
    XCTAssertTrue(row.waitForExistence(timeout: 5))
    row.click()
  }

  func lineAction(_ title: String) -> XCUIElementQuery
  {
    Window.window.webViews.buttons.matching(
      NSPredicate(format: "label BEGINSWITH %@", title))
  }

  func expectIndex(
    _ expected: String, path: String,
    file: StaticString = #filePath, line: UInt = #line
  )
  {
    let updated = XCTNSPredicateExpectation(
      predicate: NSPredicate { [self] _, _ in
        (try? env.git.run(args: ["show", ":\(path)"]))
          == expected.trimmingCharacters(in: .newlines)
      }, object: nil)
    XCTAssertEqual(
      XCTWaiter.wait(for: [updated], timeout: 5), .completed, file: file,
      line: line)
  }
}

@MainActor
final class LineSelectionUITests: Rundown.TestCase
{
  private let repositories = MainActorFixture {
    try LineSelectionUIFixture()
  } cleanup: { fixture in
    fixture.close()
  }

  func testSelectedLineActions() throws
  {
    try spec("Selected-line workflows") {
      context("with selected lines across hunks") {
        it(
          "stages only the action hunk and unstages its subset",
          using: repositories
        ) { fixture in
          let name = "line-selection.txt"
          let url = fixture.env.repoURL.appendingPathComponent(name)
          let old = (1...30).map { "line \($0)\n" }.joined()
          let new = old.replacingOccurrences(
            of: "line 2\n", with: "first replacement\n"
          )
          .replacingOccurrences(of: "line 28\n", with: "second replacement\n")
          try old.write(to: url, atomically: true, encoding: .utf8)
          try fixture.env.git.run(args: ["add", name])
          try fixture.env.git.run(args: [
            "-c", "user.name=Xit Tests", "-c", "user.email=xit@example.invalid",
            "commit", "-m", "line selection baseline",
          ])
          try new.write(to: url, atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 2"]
          let second = Window.window.webViews.checkBoxes["Added line 28"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          XCUIElement.perform(withKeyModifiers: .command) { second.click() }
          let actions = fixture.lineAction("Stage Lines")
          XCTAssertEqual(actions.count, 2)
          actions.element(boundBy: 0).click()
          let expected = old.replacingOccurrences(
            of: "line 2\n", with: "line 2\nfirst replacement\n")
          fixture.expectIndex(expected, path: name)
          XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), new)
          XCTAssertTrue(
            fixture.lineAction("Stage Lines").firstMatch.waitForExistence(
              timeout: 5))
          XCTAssertEqual(
            fixture.lineAction("Stage Lines").count, 1,
            "the second hunk's selection must survive the first hunk's action")
          let staged = StagedFileList.fileRow(named: name)
          XCTAssertTrue(staged.waitForExistence(timeout: 5))
          staged.click()
          let added = Window.window.webViews.checkBoxes["Added line 3"]
          XCTAssertTrue(added.waitForExistence(timeout: 5))
          added.click()
          fixture.lineAction("Unstage Lines").firstMatch.click()
          fixture.expectIndex(old, path: name)
          XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), new)
        }
      }

      context("while discarding changes") {
        it(
          "preserves canceled selections and requires explicit file deletion",
          using: repositories
        ) { fixture in
          let name = "line-selection-untracked.txt"
          let url = fixture.env.repoURL.appendingPathComponent(name)
          try "one\ntwo\n".write(to: url, atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 1"]
          let second = Window.window.webViews.checkBoxes["Added line 2"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          fixture.lineAction("Discard Lines").firstMatch.click()
          let sheet = Window.window.sheets.firstMatch
          XCTAssertTrue(sheet.waitForExistence(timeout: 3))
          XCTAssertTrue(sheet.buttons["Discard"].exists)
          sheet.buttons["Cancel"].click()
          XCTAssertTrue(sheet.waitForNonExistence(timeout: 3))
          XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8), "one\ntwo\n")
          XCTAssertTrue(
            fixture.lineAction("Discard Lines").firstMatch.exists)
          XCUIElement.perform(withKeyModifiers: .command) { second.click() }
          XCTAssertTrue(
            fixture.lineAction("Discard Lines: 2").firstMatch.exists)
          fixture.lineAction("Discard Lines").firstMatch.click()
          XCTAssertTrue(sheet.waitForExistence(timeout: 3))
          XCTAssertTrue(sheet.buttons["Delete File"].exists)
          XCTAssertTrue(
            sheet.staticTexts.containing(
              NSPredicate(format: "value CONTAINS %@", name)
            ).firstMatch.exists)
          sheet.buttons["Cancel"].click()
          XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
          fixture.lineAction("Discard Lines").firstMatch.click()
          XCTAssertTrue(sheet.buttons["Delete File"].waitForExistence(timeout: 3))
          sheet.buttons["Delete File"].click()
          let deleted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
              !FileManager.default.fileExists(atPath: url.path)
            }, object: nil)
          XCTAssertEqual(XCTWaiter.wait(for: [deleted], timeout: 5), .completed)
        }

        it(
          "allows new actions after an external edit invalidates confirmation",
          using: repositories
        ) { fixture in
          let name = "line-selection-external.txt"
          let url = fixture.env.repoURL.appendingPathComponent(name)
          try "one\ntwo\n".write(to: url, atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 1"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          fixture.lineAction("Discard Lines").firstMatch.click()
          let sheet = Window.window.sheets.firstMatch
          XCTAssertTrue(sheet.waitForExistence(timeout: 3))

          try "one\ntwo\nexternal\n".write(
            to: url, atomically: true, encoding: .utf8)
          let added = Window.window.webViews.checkBoxes["Added line 3"]
          XCTAssertTrue(added.waitForExistence(timeout: 5))
          sheet.buttons["Cancel"].click()
          XCTAssertTrue(sheet.waitForNonExistence(timeout: 3))

          added.click()
          fixture.lineAction("Stage Lines").firstMatch.click()
          fixture.expectIndex("external\n", path: name)
          XCTAssertEqual(
            try String(contentsOf: url, encoding: .utf8),
            "one\ntwo\nexternal\n")
        }

        it("ignores an outdated file deletion confirmation and permits a new action",
           using: repositories) {
          fixture in
          let name = "line-selection-stale-delete.txt"
          let url = fixture.env.repoURL.appendingPathComponent(name)
          try "one\ntwo\n".write(to: url, atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 1"]
          let second = Window.window.webViews.checkBoxes["Added line 2"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          XCUIElement.perform(withKeyModifiers: .command) { second.click() }
          fixture.lineAction("Discard Lines").firstMatch.click()
          let sheet = Window.window.sheets.firstMatch
          XCTAssertTrue(sheet.buttons["Delete File"].waitForExistence(timeout: 3))

          let external = "one\ntwo\nexternal\n"
          try external.write(to: url, atomically: true, encoding: .utf8)
          let added = Window.window.webViews.checkBoxes["Added line 3"]
          XCTAssertTrue(added.waitForExistence(timeout: 5))
          sheet.buttons["Delete File"].click()
          XCTAssertTrue(sheet.waitForNonExistence(timeout: 3))
          XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), external)
          XCTAssertTrue(
            fixture.lineAction("Stage Lines").firstMatch.waitForNonExistence(
              timeout: 3))
          let staged = StagedFileList.fileRow(named: name)
          XCTAssertFalse(staged.exists)

          added.click()
          fixture.lineAction("Stage Lines").firstMatch.click()
          fixture.expectIndex("external\n", path: name)
          XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), external)
        }
      }
    }
  }

  func testSelectionGestures() throws
  {
    try spec("Line-selection gestures") {
      context("while selecting and copying text") {
        it(
          "preserves native copy and keyboard behavior with contained line selections",
          using: repositories
        ) { fixture in
          let name = "line-selection-copy.txt"
          let url = fixture.env.repoURL.appendingPathComponent(name)
          try "one\ntwo\nthree\n".write(to: url, atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 1"]
          let second = Window.window.webViews.checkBoxes["Added line 2"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          let pasteboard = NSPasteboard.general
          XitApp.typeKey(.downArrow, modifierFlags: .shift)
          XitApp.typeKey(" ", modifierFlags: [])
          XCTAssertEqual(String(describing: first.value ?? ""), "1")
          XCTAssertEqual(String(describing: second.value ?? ""), "1")
          let saved =
            pasteboard.pasteboardItems?.map { item -> NSPasteboardItem in
              let copy = NSPasteboardItem()
              for type in item.types {
                if let data = item.data(forType: type) {
                  copy.setData(data, forType: type)
                }
              }
              return copy
            } ?? []
          defer {
            pasteboard.clearContents()
            pasteboard.writeObjects(saved)
          }
          let firstText = Window.window.webViews.staticTexts["one"]
          let secondText = Window.window.webViews.staticTexts["two"]
          firstText.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
            .click(
              forDuration: 0.1,
              thenDragTo:
                secondText.coordinate(
                  withNormalizedOffset: CGVector(dx: 1, dy: 0.5)))
          XitApp.typeKey("c", modifierFlags: .command)
          XCTAssertEqual(pasteboard.string(forType: .string), "one\ntwo")
          XCTAssertTrue(
            fixture.lineAction("Stage Lines: 2").firstMatch.exists)
          firstText.doubleClick()
          XitApp.typeKey("c", modifierFlags: .command)
          XCTAssertEqual(pasteboard.string(forType: .string), "one")
          XCTAssertTrue(
            fixture.lineAction("Stage Lines: 2").firstMatch.exists)
          firstText.rightClick()
          let copy = XitApp.menuItems["Copy"].firstMatch
          XCTAssertTrue(copy.waitForExistence(timeout: 3))
          copy.click()
          XCTAssertEqual(pasteboard.string(forType: .string), "one")
          Window.window.webViews.staticTexts["three"].doubleClick()
          XCTAssertTrue(
            fixture.lineAction("Stage Lines: 1").firstMatch
              .waitForExistence(timeout: 3))
          XitApp.typeKey("a", modifierFlags: .command)
          XitApp.typeKey("c", modifierFlags: .command)
          XCTAssertEqual(
            pasteboard.string(forType: .string)?
              .trimmingCharacters(in: .whitespacesAndNewlines), "one\ntwo\nthree")
          XCTAssertTrue(
            fixture.lineAction("Stage Lines: 3").firstMatch.exists)
        }
      }

      context("while dragging in the gutter") {
        it("selects the changed-line range under the mouse", using: repositories) {
          fixture in
          let name = "line-selection-drag.txt"
          try "one\ntwo\nthree\n".write(
            to: fixture.env.repoURL.appendingPathComponent(name),
            atomically: true, encoding: .utf8)
          try fixture.openLineSelectionFile(name)
          let first = Window.window.webViews.checkBoxes["Added line 1"]
          let third = Window.window.webViews.checkBoxes["Added line 3"]
          XCTAssertTrue(first.waitForExistence(timeout: 5))
          first.click()
          first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(
              forDuration: 0.1,
              thenDragTo:
                third.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
          XCTAssertTrue(
            fixture.lineAction("Stage Lines: 3").firstMatch
              .waitForExistence(timeout: 3))
          XitApp.typeKey(.upArrow, modifierFlags: .shift)
          XCTAssertTrue(fixture.lineAction("Stage Lines: 2").firstMatch.exists)

          third.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .click(forDuration: 0.1, thenDragTo:
              first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
          XCTAssertTrue(fixture.lineAction("Stage Lines: 3").firstMatch.exists)
          XitApp.typeKey(.downArrow, modifierFlags: .shift)
          XCTAssertTrue(fixture.lineAction("Stage Lines: 2").firstMatch.exists)
        }
      }
    }
  }
}
