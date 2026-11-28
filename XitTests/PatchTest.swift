import Rundown
import XCTest
import WebKit
@testable import Xit

class PatchTest: XCTestCase
{
  var testBundle: Bundle { Bundle(for: Self.self) }
  var loremURL, lorem2URL: URL!
  var loremData, lorem2Data: Data!
  var loremText, lorem2Text: String!
  var patch: (any Patch)!

  override func setUpWithError() throws
  {
    try super.setUpWithError()
    
    XTRepository.initialize()

    loremURL = testBundle.url(forResource: "lorem",
                              withExtension: "txt")!
    lorem2URL = testBundle.url(forResource: "lorem2",
                               withExtension: "txt")!
    loremData = try Data(contentsOf: loremURL)
    loremText = try XCTUnwrap(String(data: loremData, encoding: .utf8))
    lorem2Data = try Data(contentsOf: lorem2URL)
    lorem2Text = try XCTUnwrap(String(data: lorem2Data, encoding: .utf8))
    patch = GitPatch(oldData: loremData, newData: lorem2Data)
    if patch == nil {
      XCTFail("failed to create patch")
      continueAfterFailure = false
    }
  }

  func testApplyFirst()
  {
    guard let hunk1 = patch?.hunk(at: 0)
    else {
      XCTFail("no hunk")
      return
    }
    let applied = hunk1.applied(to: loremText, reversed: false)!
    
    XCTAssert(applied.hasPrefix(
        "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Donec nec maximus mauris. Quisque varius nisi ac augue rutrum ullamcorper. Sed tincidunt leo in erat commodo, tempor ultricies quam sagittis.\n" +
        "Duis risus quam, malesuada vel ante at, tincidunt sagittis erat. Phasellus a ante erat. Donec tristique lorem leo, sit amet congue est convallis vitae. Vestibulum a faucibus nisl. Pellentesque vitae sem vitae enim pharetra lacinia.\n" +
        "Pellentesque mattis ante eget dignissim cursus. Nullam lacinia sit amet sapien ac feugiat. Aenean sagittis eros dignissim volutpat faucibus. Proin laoreet tempus nunc in suscipit.\n\n"))
  }
  
  func testDiscardFirst()
  {
    guard let hunk1 = patch?.hunk(at: 0)
    else {
      XCTFail("no hunk")
      return
    }
    let applied = hunk1.applied(to: lorem2Text, reversed: true)!
    
    XCTAssert(applied.hasPrefix(
        "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Donec nec maximus mauris. Quisque varius nisi ac augue rutrum ullamcorper. Sed tincidunt leo in erat commodo, tempor ultricies quam sagittis.\n" +
        "Duis risus quam, malesuada vel ante at, tincidunt sagittis erat. Phasellus a ante erat. Donec tristique lorem leo, sit amet congue est convallis vitae. Vestibulum a faucibus nisl. Pellentesque vitae sem vitae enim pharetra lacinia.\n" +
        "Pellentesque mattis ante eget dignissim cursus. Nullam lacinia sit amet sapien ac feugiat. Aenean sagittis eros dignissim volutpat faucibus. Proin laoreet tempus nunc in suscipit.\n" +
        "Cras vestibulum id neque eu imperdiet. Pellentesque a lacus ipsum. Nulla ultrices consectetur congue.\n"))
  }
  
  func testApplyLast()
  {
    guard let hunk = patch?.hunk(at: patch.hunkCount-1)
    else {
      XCTFail("no hunk")
      return
    }
    let applied = hunk.applied(to: loremText, reversed: false)!
    
    XCTAssert(applied.hasSuffix(
        "Cras et rutrum dolor awk.\n" +
        "Thistledown.\n" +
        "Proin sit amet justo egestas, pulvinar mauris sit amet, ultrices tellus.\n" +
        "Ut molestie elit justo, at pellentesque metus lacinia eu. Duis vitae hendrerit justo. Nam porta in augue viverra blandit.\n" +
        "Phasellus id aliquam quam, gravida volutpat nunc. Aliquam at ligula sem. Mauris in luctus ante, sit amet lacinia nunc.\n" +
        "Maecenas dictum, ipsum vitae iaculis dignissim, nulla ligula rhoncus tortor, eget rutrum velit lacus fringilla dui. Nulla facilisis urna eu facilisis ornare.\n" +
        "Mauris iaculis metus nibh, et dapibus ante ultricies quis.\n"))
  }
  
  func testDiscardLast()
  {
    guard let hunk = patch?.hunk(at: patch.hunkCount-1)
    else {
      XCTFail("no hunk")
      return
    }
    let applied = hunk.applied(to: lorem2Text, reversed: true)!
    
    XCTAssert(applied.hasSuffix(
        "Cras et rutrum dolor.\n" +
        "Proin sit amet justo egestas, pulvinar mauris sit amet, ultrices tellus.\n" +
        "Ut molestie elit justo, at pellentesque metus lacinia eu. Duis vitae hendrerit justo. Nam porta in augue viverra blandit.\n" +
        "Phasellus id aliquam quam, gravida volutpat nunc. Aliquam at ligula sem. Mauris in luctus ante, sit amet lacinia nunc.\n" +
        "Maecenas dictum, ipsum vitae iaculis dignissim, nulla ligula rhoncus tortor, eget rutrum velit lacus fringilla dui. Nulla facilisis urna eu facilisis ornare.\n" +
        "Mauris iaculis metus nibh, et dapibus ante ultricies quis.\n"))
  }
  
  func testNotApplied()
  {
    let lorem2Text = String(data: lorem2Data, encoding: .utf8)!
    guard let hunk1 = patch?.hunk(at: 0)
    else {
      XCTFail("no hunk")
      return
    }
    
    XCTAssertNil(hunk1.applied(to: lorem2Text, reversed: false))
  }
}

/// Selection operations use owned bytes, independently of display strings.
@MainActor
final class LineDiffTests: Rundown.TestCase
{
  override class func setUp()
  {
    super.setUp()
    XTRepository.initialize()
  }

  private func snapshot(
    _ old: String?, _ new: String?,
    whitespace: WhitespaceSetting = .showAll,
    context: UInt = 3
  ) throws -> LineDiffSnapshot
  {
    try .init(
      path: "file.txt", old: old.map { .init(data: Data($0.utf8)) },
      new: new.map { .init(data: Data($0.utf8)) },
      whitespace: whitespace, contextLines: context)
  }

  private func ids(
    _ snapshot: LineDiffSnapshot, hunk: Int = 0,
    where predicate: (LineDiffRow) -> Bool = { $0.isChange }
  ) -> [String] {
    snapshot.hunks[hunk].rows.enumerated().compactMap {
      predicate($0.element) ? "\(hunk):\($0.offset)" : nil
    }
  }

  func testLiteralEdits() throws
  {
    try spec("Selected-line transformation") {
      context("with independent replacement sides") {
        let cases: [(LineDiffAction, DiffLineType?, String)] = [
          (.stage, .addition, "before\nold\nnew\nafter\n"),
          (.stage, .deletion, "before\nafter\n"),
          (.discard, .addition, "before\nafter\n"),
          (.discard, .deletion, "before\nold\nnew\nafter\n"),
          (.stage, nil, "before\nnew\nafter\n"),
          (.discard, nil, "before\nold\nafter\n"),
        ]

        for (action, type, expected) in cases {
          let side =
            type.map { $0 == .addition ? "additions" : "deletions" }
            ?? "both sides"
          let verb = action == .stage ? "stages" : "discards"

          it("\(verb) \(side) independently") {
            let diff = try self.snapshot(
              "before\nold\nafter\n",
              "before\nnew\nafter\n")
            let rows = self.ids(diff) { row in
              row.isChange && (type == nil || row.key.type == type)
            }
            let request = try diff.request(action: action, hunk: 0, rows: rows)

            XCTAssertEqual(
              try request.result().version?.data,
              Data(expected.utf8))
          }
        }
      }

      context("with disjoint additions and deletions") {
        for mask in 0..<16 {
          it("applies subset \(mask) independently in both directions") {
            let diff = try self.snapshot("a\nb\nc\nd\n", "a\nB\nc\nD\n")
            let rows = self.ids(diff)

            XCTAssertEqual(rows.count, 4)

            let selected = rows.enumerated().compactMap {
              mask & (1 << $0.offset) != 0 ? $0.element : nil
            }
            var forward = ["a\n"]
            var reverse = ["a\n"]

            for (old, new, offset) in [("b\n", "B\n", 0), ("d\n", "D\n", 2)] {
              if offset == 2 {
                forward.append("c\n")
                reverse.append("c\n")
              }
              if mask & (1 << offset) == 0 { forward.append(old) }
              if mask & (1 << (offset + 1)) != 0 { forward.append(new) }
              if mask & (1 << offset) != 0 { reverse.append(old) }
              if mask & (1 << (offset + 1)) == 0 { reverse.append(new) }
            }
            XCTAssertEqual(
              try diff.request(action: .stage, hunk: 0, rows: selected).result()
                .version?.data,
              Data(forward.joined().utf8), "subset \(mask)")
            XCTAssertEqual(
              try diff.request(action: .discard, hunk: 0, rows: selected).result()
                .version?.data,
              Data(reverse.joined().utf8), "reverse subset \(mask)")
          }
        }
      }
    }
  }

  func testLineBoundaries() throws
  {
    try spec("Logical line boundaries") {
      context("with existing terminators") {
        for (index, pair) in [
          ("", "new"), ("old", ""), ("old", "new\n"),
          ("head\r\nold", "head\r\nnew\r\n"),
          ("a\r\nb\nc", "a\r\nB\nc"),
          ("🍎\n\nlast", "🍎\n\nlast\n"), ("old\r\n", "new"),
        ].enumerated() {
          it("preserves exact bytes in both directions for boundary case \(index)") {
            let diff = try self.snapshot(pair.0, pair.1)
            let all = self.ids(diff)

            XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: all).result().version?.data,
                           Data(pair.1.utf8))
            XCTAssertEqual(try diff.request(action: .discard, hunk: 0, rows: all).result().version?.data,
                           Data(pair.0.utf8))
            XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: []).result().version?.data,
                           Data(pair.0.utf8))
          }
        }

        for (old, new, expected) in [
          ("old", "new\n", "old\nnew\n"),
          ("head\r\nold", "head\r\nnew\r\n", "head\r\nold\r\nnew\r\n"),
        ] {
          it("uses the existing separator when appending to \(old.debugDescription)") {
            let diff = try self.snapshot(old, new)
            let additions = self.ids(diff) { $0.key.type == .addition }

            XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: additions).result().version?.data,
                           Data(expected.utf8))
          }
        }
      }

      context("without a terminator in either source") {
        for action in [LineDiffAction.stage, .discard] {
          it("inserts only the necessary separator for \(action.rawValue)") {
            let diff = try self.snapshot("old", "new")
            let type: DiffLineType = action == .stage ? .addition : .deletion
            let rows = self.ids(diff) { $0.key.type == type }

            XCTAssertEqual(try diff.request(action: action, hunk: 0, rows: rows).result().version?.data,
                           Data("old\nnew".utf8))
          }
        }
      }

      context("with malformed row IDs") {
        for id in ["00:1", "0:-1", "0:1:2", "0:01"] {
          it("rejects \(id)") {
            let diff = try self.snapshot("old", "new")

            XCTAssertNil(LineDiffRowID(id))
            XCTAssertThrowsError(try diff.request(action: .stage, hunk: 0, rows: [id]))
          }
        }
      }
    }
  }

  func testFileExistenceAndValidation() throws
  {
    try spec("Selected-line request policy") {
      context("with an added file") {
        it("stages only the selected addition") {
          let diff = try self.snapshot(nil, "one\ntwo\n")
          let rows = self.ids(diff)

          XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: [rows[0]]).result().version?.data,
                         Data("one\n".utf8))
        }

        it("discards only the selected addition") {
          let diff = try self.snapshot(nil, "one\ntwo\n")
          let rows = self.ids(diff)

          XCTAssertEqual(try diff.request(action: .discard, hunk: 0, rows: [rows[0]]).result().version?.data,
                         Data("two\n".utf8))
        }

        it("removes the file when all additions are discarded") {
          let diff = try self.snapshot(nil, "one\ntwo\n")

          XCTAssertNil(try diff.request(action: .discard, hunk: 0, rows: self.ids(diff)).result().version)
        }
      }

      context("with a deleted file") {
        it("restores only the selected old line") {
          let diff = try self.snapshot("one\ntwo\n", nil)
          let rows = self.ids(diff)

          XCTAssertEqual(try diff.request(action: .discard, hunk: 0, rows: [rows[1]]).result().version?.data,
                         Data("two\n".utf8))
        }

        it("removes the file when all deletions are staged") {
          let diff = try self.snapshot("one\ntwo\n", nil)

          XCTAssertNil(try diff.request(action: .stage, hunk: 0, rows: self.ids(diff)).result().version)
        }
      }

      context("with an existing empty file") {
        it("preserves existence when staging the empty content") {
          let diff = try self.snapshot("one\n", "")

          XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: self.ids(diff)).result().version?.data,
                         Data())
        }
      }

      context("with multiple hunks") {
        it("limits changes to the requested hunk") {
          let diff = try self.twoHunkSnapshot()
          let expected = self.originalLines.replacingOccurrences(of: "line 2\n", with: "two\n")

          XCTAssertEqual(diff.hunks.count, 2)
          XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: self.ids(diff)).result().version?.data,
                         Data(expected.utf8))
        }

        for (hunk, rows, action) in [
          (0, ["1:0"], LineDiffAction.stage), (-1, [], .stage),
          (0, ["0:999"], .stage), (0, ["0:0"], .unstage),
        ] {
          it("rejects \(action.rawValue) of \(rows) in hunk \(hunk)") {
            let diff = try self.twoHunkSnapshot()

            XCTAssertThrowsError(try diff.request(action: action, hunk: hunk, rows: rows))
          }
        }

        it("deduplicates selected row IDs") {
          let diff = try self.twoHunkSnapshot()
          let rows = self.ids(diff)

          XCTAssertEqual(try diff.request(action: .stage, hunk: 0, rows: rows + rows).result().version?.data,
                         try diff.request(action: .stage, hunk: 0, rows: rows).result().version?.data)
        }
      }
    }
  }

  func testWhitespaceFiltering() throws
  {
    try spec("Filtered diff hunks") {
      for setting in [WhitespaceSetting.ignoreAll, .ignoreEOL] {
        context("with \(setting) filtering") {
          it("allows line actions when no changes are hidden") {
            let diff = try self.snapshot("a\nold\nz\n", "a\nnew\nz\n", whitespace: setting)

            XCTAssertFalse(diff.hunks[0].hiddenWhitespace)
            XCTAssertNoThrow(try diff.request(action: .stage, hunk: 0, rows: self.ids(diff)))
          }

          it("blocks line actions when whitespace changes are hidden") {
            let diff = try self.snapshot("a \nold\nz\n", "a\nnew\nz\n", whitespace: setting)

            XCTAssertTrue(diff.hunks[0].hiddenWhitespace)
            XCTAssertThrowsError(try diff.request(action: .stage, hunk: 0, rows: self.ids(diff)))
          }

          it("retains a placeholder when the entire hunk is hidden") {
            let diff = try self.snapshot("a \n", "a\n", whitespace: setting)

            XCTAssertEqual(diff.hunks.count, 1)
            XCTAssertTrue(diff.hunks[0].placeholder)
          }
        }
      }

      context("with hidden changes in another hunk") {
        it("preserves hidden edits when staging a visible hunk") {
          let diff = try self.filteredSnapshot()
          let result = try diff.request(action: .stage, hunk: 1, rows: self.ids(diff, hunk: 1)).result()
          let expected = self.originalLines.replacingOccurrences(of: "line 28\n", with: "changed\n")

          XCTAssertEqual(diff.hunks.count, 2)
          XCTAssertTrue(diff.hunks[0].placeholder)
          XCTAssertFalse(diff.hunks[1].hiddenWhitespace)
          XCTAssertEqual(result.version?.data, Data(expected.utf8))
        }

        it("orders fully hidden placeholders by source position") {
          let diff = try self.filteredSnapshot(allHidden: true)

          XCTAssertEqual(diff.hunks.count, 2)
          XCTAssertTrue(diff.hunks.allSatisfy(\.placeholder))
          XCTAssertLessThan(diff.hunks[0].sourcePosition, diff.hunks[1].sourcePosition)
        }
      }
    }
  }

  private var originalLines: String
  { (1...30).map { "line \($0)\n" }.joined() }

  private func twoHunkSnapshot() throws -> LineDiffSnapshot
  {
    let new = originalLines.replacingOccurrences(of: "line 2\n", with: "two\n")
                           .replacingOccurrences(of: "line 28\n", with: "twenty eight\n")

    return try snapshot(originalLines, new, context: 0)
  }

  private func filteredSnapshot(allHidden: Bool = false) throws -> LineDiffSnapshot
  {
    let lastLine = allHidden ? "line 28 \n" : "changed\n"
    let new = originalLines.replacingOccurrences(of: "line 2\n", with: "line 2 \n")
                           .replacingOccurrences(of: "line 28\n", with: lastLine)

    return try snapshot(originalLines, new, whitespace: .ignoreEOL, context: 2)
  }

}

@MainActor
private final class LineSelectionWebFixture
{
  let testCase: XCTestCase
  var web: WKWebView!
  var window: NSWindow!
  var renderer: FileDiffController!
  private var navigation: Navigation!

  private final class Navigation: NSObject, WKNavigationDelegate
  {
    var loaded: XCTestExpectation!

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!)
    {
      loaded.fulfill()
    }
  }

  init(testCase: XCTestCase)
  {
    self.testCase = testCase
  }

  func close()
  {
    if let sheet = window?.attachedSheet {
      NSApp.endSheet(sheet, returnCode: NSApplication.ModalResponse.alertSecondButtonReturn.rawValue)
    }
    window?.orderOut(nil)
    web?.navigationDelegate = nil
    renderer = nil
    window = nil
    web = nil
    navigation = nil
  }

  func load(
    old: String = "a\nb\nc\nd\n", new: String = "a\nB\nc\nD\n",
    context: UInt = 3, whitespace: WhitespaceSetting = .showAll,
    oldExists: Bool = true
  ) async throws -> LineDiffSnapshot
  {
    XTRepository.initialize()

    let snapshot = try LineDiffSnapshot(
      path: "file.txt", old: oldExists ? .init(data: Data(old.utf8)) : nil,
      new: .init(data: Data(new.utf8)),
      whitespace: whitespace, contextLines: context)
    let controller = FileDiffController()

    renderer = controller
    web = WKWebView(frame: .init(x: 0, y: 0, width: 950, height: 650))
    navigation = Navigation()
    web.navigationDelegate = navigation
    window = NSWindow(
      contentRect: web.frame, styleMask: [.titled], backing: .buffered,
      defer: false)
    window.contentView = web
    controller.view = NSView(frame: web.frame)
    controller.webView = web
    window.makeKeyAndOrderFront(nil)
    try await display(snapshot)
    // Synthetic events exercise the browser's listeners and native DOM ranges;
    // OS pointer capture is covered by the application UI workflows.
    _ = try await web.evaluateJavaScript(
      """
      Element.prototype.setPointerCapture = function() {};
      Element.prototype.hasPointerCapture = function() { return false; };
      window.testGutter = (id, meta = false, shift = false) => {
        const target = document.querySelector(`[data-row="${id}"] .gutter-control`);
        const rect = target.getBoundingClientRect();
        const options = { bubbles: true, pointerId: 1, button: 0, metaKey: meta,
                          shiftKey: shift, clientY: rect.top + rect.height / 2 };
        target.dispatchEvent(new PointerEvent('pointerdown', options));
        target.dispatchEvent(new PointerEvent('pointerup', options));
      };
      window.testText = (first, start, last, end) => {
        const target = document.querySelector(`[data-row="${first}"] .text`);
        target.dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, pointerId: 2, button: 0 }));
        const range = document.createRange();
        range.setStart(target.firstChild, start);
        range.setEnd(document.querySelector(`[data-row="${last}"] .text`).firstChild, end);
        getSelection().removeAllRanges(); getSelection().addRange(range);
        target.dispatchEvent(new PointerEvent('pointerup', { bubbles: true, pointerId: 2, button: 0 }));
      };
      window.testDrag = (first, last) => {
        const start = document.querySelector(`[data-row="${first}"] .gutter-control`);
        const end = document.querySelector(`[data-row="${last}"]`).getBoundingClientRect();
        const rect = start.getBoundingClientRect();
        const options = { bubbles: true, pointerId: 1, button: 0,
                          clientY: rect.top + rect.height / 2 };
        start.dispatchEvent(new PointerEvent('pointerdown', options));
        options.clientY = end.top + end.height / 2;
        document.dispatchEvent(new PointerEvent('pointermove', options));
        document.dispatchEvent(new PointerEvent('pointerup', options));
      };
      void 0;
      """)
    return snapshot
  }

  func display(_ snapshot: LineDiffSnapshot) async throws
  {
    await navigate {
      web.loadHTMLString(renderer.lineDiffHTML(snapshot),
                         baseURL: WebViewController.baseURL)
    }
    
    let ready =
      try await web.evaluateJavaScript("Boolean(window.diffLineSelection)")
      as? Bool
    
    XCTAssertEqual(ready, true)
  }

  func navigate(_ load: () -> Void) async
  {
    navigation.loaded = testCase.expectation(description: "Diff HTML loaded")
    load()
    await testCase.fulfillment(of: [navigation.loaded], timeout: 10)
  }

  func connectController(snapshot: LineDiffSnapshot, delegate: any HunkStaging)
  {
    renderer.lineSnapshot = snapshot
    renderer.stagingDelegate = delegate
    
    let handler = WebViewController.ControllerMessageHandler()
    
    handler.controller = renderer
    web.configuration.userContentController.add(handler, name: "controller")
  }

  func run(_ script: String) async throws
  {
    _ = try await web.callAsyncJavaScript(
      """
      \(script);
      await new Promise(resolve => setTimeout(resolve, 0));
      """, in: nil, contentWorld: .page)
  }

  func assertRows(
    _ expected: [String], file: StaticString = #filePath,
    line: UInt = #line
  ) async throws
  {
    let selected =
      try await web.evaluateJavaScript("window.diffLineSelection.state().rows")
      as? [String]
    XCTAssertEqual(Set(selected ?? []), Set(expected), file: file, line: line)
  }
}

@MainActor
final class DiffSelectionWebTests: Rundown.TestCase
{
  func testGutterAndTextSelection() async throws
  {
    let pages = MainActorFixture {
      LineSelectionWebFixture(testCase: self)
    } cleanup: { page in
      page.close()
    }

    try await spec("Gutter and text selection") {
      context("with gutter modifiers") {
        it("replaces, extends, and toggles selected rows", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("testGutter('0:1'); testGutter('0:5', true)")
          try await page.assertRows(["0:1", "0:5"])
          try await page.run("testGutter('0:1'); testGutter('0:5', false, true)")
          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          try await page.run("testGutter('0:2', true)")
          try await page.assertRows(["0:1", "0:4", "0:5"])
          try await page.run("testGutter('0:1')")
          try await page.assertRows(["0:1"])
        }
      }

      context("with native text selection") {
        it("preserves contained selections and replaces selections outside them", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("testGutter('0:1'); testGutter('0:5', true); testText('0:1', 0, '0:1', 1)")

          let text = try await page.web.evaluateJavaScript("getSelection().toString()") as? String

          XCTAssertEqual(text, "b")
          try await page.assertRows(["0:1", "0:5"])
          try await page.run("testText('0:2', 0, '0:2', 1)")
          try await page.assertRows(["0:2"])
        }

        it("selects a changed line by clicking its text", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("testText('0:1', 0, '0:1', 0)")
          try await page.assertRows(["0:1"])
        }

        it("excludes a range endpoint at the next row's start", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("testText('0:2', 0, '0:4', 0)")

          let text = try await page.web.evaluateJavaScript("getSelection().toString()") as? String

          try await page.assertRows(["0:2"])
          XCTAssertTrue(text?.contains("B") == true)
          XCTAssertFalse(text?.contains("D") == true)
        }

        it("selects changed rows across gaps without changing copied text", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("testGutter('0:1'); testGutter('0:5', true); testText('0:1', 0, '0:5', 1)")

          let text = try await page.web.evaluateJavaScript("getSelection().toString()") as? String

          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          XCTAssertEqual(text, "b\nB\nc\nd\nD")
        }
      }

      context("with dragging and keyboard ranges") {
        for (first, last) in [("0:1", "0:5"), ("0:5", "0:1")] {
          it("focuses the endpoint after dragging from \(first) to \(last)", using: pages) {
            page in
            _ = try await page.load()
            try await page.run("testDrag('\(first)', '\(last)')")

            let focused = try await page.web.evaluateJavaScript(
              "document.activeElement.closest('[data-row]').dataset.row") as? String

            try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
            XCTAssertEqual(focused, last)
          }
        }

        it("extends the selected range with Shift and arrow keys", using: pages) {
          page in
          _ = try await page.load()
          try await page.run("""
            testGutter('0:1');
            document.querySelector('[data-row="0:1"] .gutter-control').dispatchEvent(
              new KeyboardEvent('keydown', {key:'ArrowDown', shiftKey:true, bubbles:true}));
            """)

          let focused = try await page.web.evaluateJavaScript(
            "document.activeElement.closest('[data-row]').dataset.row") as? String

          try await page.assertRows(["0:1", "0:2"])
          XCTAssertEqual(focused, "0:2")
        }

        for event in ["pointercancel", "lostpointercapture"] {
          it("ends the drag on \(event) and allows a new gesture", using: pages) {
            page in
            _ = try await page.load()
            try await page.run("""
              const gutter = document.querySelector('[data-row="0:1"] .gutter-control');
              const start = gutter.getBoundingClientRect();
              gutter.dispatchEvent(new PointerEvent('pointerdown',
                {bubbles:true, pointerId:1, button:0, clientY:start.top + start.height / 2}));
              gutter.dispatchEvent(new PointerEvent('\(event)', {bubbles:true, pointerId:1}));
              document.dispatchEvent(new PointerEvent('pointermove',
                {bubbles:true, pointerId:1, clientY:innerHeight}));
              """)
            try await page.assertRows(["0:1"])
            try await page.run("testGutter('0:5')")
            try await page.assertRows(["0:5"])
          }
        }
      }
    }
  }

  func testHunkActionsAndAccessibility() async throws
  {
    let pages = MainActorFixture {
      LineSelectionWebFixture(testCase: self)
    } cleanup: { page in
      page.close()
    }

    try await spec("Hunk actions and accessibility") {
      context("with selected lines in multiple hunks") {
        it("keeps each header independent and leaves Space unbound", using: pages) {
          page in
          let old = (1...30).map { "line \($0)\n" }.joined()
          let new = old.replacingOccurrences(of: "line 2\n", with: "two\n")
            .replacingOccurrences(of: "line 28\n", with: "last\n")
          _ = try await page.load(old: old, new: new, context: 0)
          try await page.run("testGutter('0:0'); testGutter('1:1', true)")
          let labels =
            try await page.web.evaluateJavaScript(
              "[...document.querySelectorAll('[data-line-action=stage]')].map(b => b.textContent)"
            ) as? [String]
          XCTAssertEqual(labels, ["Stage Lines", "Stage Lines"])
          try await page.run(
            "document.querySelector('[data-hunk-header=\"0\"] .line-clear').click()"
          )
          try await page.assertRows(["1:1"])
          let after =
            try await page.web.evaluateJavaScript(
              "[...document.querySelectorAll('[data-line-action=stage]')].map(b => b.textContent)"
            ) as? [String]
          XCTAssertEqual(after, ["Stage", "Stage Lines"])
          try await page.run(
            "document.querySelector('[data-row=\"1:1\"] .gutter-control').dispatchEvent(new KeyboardEvent('keydown', {key:' ', code:'Space', bubbles:true}))"
          )
          try await page.assertRows(["1:1"])
          try await page.run(
            "document.querySelector('[data-row=\"1:1\"] .gutter-control').dispatchEvent(new KeyboardEvent('keydown', {key:'Escape', bubbles:true}))"
          )
          try await page.assertRows([])
        }
      }

      context("with hidden whitespace") {
        it("retains a labeled, disabled placeholder without selectable rows",
           using: pages) {
          page in
          _ = try await page.load(old: "a \n", new: "a\n", whitespace: .ignoreEOL)
          let headers =
            try await page.web.evaluateJavaScript(
              "document.querySelectorAll('[data-hunk-header]').length") as? Int
          let rows =
            try await page.web.evaluateJavaScript(
              "document.querySelectorAll('[data-row]').length") as? Int
          let indicator =
            try await page.web.evaluateJavaScript(
              "document.querySelector('.hidden-whitespace').textContent")
            as? String
          XCTAssertEqual(headers, 1)
          XCTAssertEqual(rows, 0)
          XCTAssertEqual(indicator, "Hidden whitespace changes")
          let disabled =
            try await page.web.evaluateJavaScript(
              "[...document.querySelectorAll('button[data-line-action]')].every(b => b.disabled)"
            ) as? Bool
          XCTAssertEqual(disabled, true)
        }
      }

      context("with a large diff") {
        it("updates only affected rows and supports accessible activation",
           using: pages) {
          page in
          let old = (1...1500).map { "old \($0)\n" }.joined()
          let new = (1...1500).map { "new \($0)\n" }.joined()
          _ = try await page.load(old: old, new: new, whitespace: .ignoreEOL)
          try await page.run(
            """
            window.mutatedRows = new Set();
            window.selectionObserver = new MutationObserver(records => {
              for (const record of records) {
                const row = record.target.closest('[data-row]');
                if (row) mutatedRows.add(row.dataset.row);
              }
            });
            selectionObserver.observe(document.body, {attributes:true, subtree:true});
            document.querySelector('[data-row="0:0"] .gutter-control').click();
            """)
          try await page.assertRows(["0:0"])
          let affected =
            try await page.web.evaluateJavaScript("mutatedRows.size") as? Int
          XCTAssertEqual(affected, 1)
          try await page.run("testGutter('0:2999', true)")
          try await page.assertRows(["0:0", "0:2999"])
          let total =
            try await page.web.evaluateJavaScript("mutatedRows.size") as? Int
          XCTAssertEqual(total, 2)
        }
      }
    }
  }

  func testPresentationAndCopy() async throws
  {
    let pages = MainActorFixture {
      LineSelectionWebFixture(testCase: self)
    } cleanup: { page in
      page.close()
    }

    try await spec("Diff presentation and copying") {
      context("with selected rows") {
        it("preserves row geometry and checked state", using: pages) {
          page in
          _ = try await page.load()
          let before =
            try await page.web.evaluateJavaScript(
              "document.querySelector('[data-row=\"0:1\"]').getBoundingClientRect().height"
            ) as? Double
          try await page.run("testGutter('0:1'); testGutter('0:5', true)")
          let after =
            try await page.web.evaluateJavaScript(
              "document.querySelector('[data-row=\"0:1\"]').getBoundingClientRect().height"
            ) as? Double
          XCTAssertEqual(before, after)
          let checked =
            try await page.web.evaluateJavaScript(
              "document.querySelector('[data-row=\"0:1\"] .gutter-control').getAttribute('aria-checked')"
            ) as? String
          XCTAssertEqual(checked, "true")
        }
      }

      context("with narrow windows and different appearances") {
        it("keeps wrapped rows, headers, and selected states usable", using: pages) {
          page in
          _ = try await page.load(
            old: "old\n", new: String(repeating: "wrapped text ", count: 50) + "\n"
          )
          try await page.run("testGutter('0:1')")
          page.window.setContentSize(.init(width: 380, height: 500))
          let before =
            try await page.web.evaluateJavaScript(
              "document.querySelector('[data-row=\"0:1\"]').getBoundingClientRect().height"
            ) as? Double
          try await page.run("testGutter('0:0')")
          let after =
            try await page.web.evaluateJavaScript(
              "document.querySelector('[data-row=\"0:1\"]').getBoundingClientRect().height"
            ) as? Double
          XCTAssertEqual(before, after)
          let width =
            try await page.web.evaluateJavaScript(
              "document.querySelector('.hunkhead').scrollWidth") as? Double
          XCTAssertLessThanOrEqual(width ?? .infinity, 381)
          for appearance in [
            NSAppearance.Name.aqua, .darkAqua, .accessibilityHighContrastAqua,
          ] {
            page.window.appearance = NSAppearance(named: appearance)
            page.renderer.view.appearance = page.window.appearance
            page.renderer.setWebViewDrawsBackground(false)
            page.renderer.updateColors()
            try await page.run("true")
            let textColor =
              try await page.web.evaluateJavaScript(
                "getComputedStyle(document.body).color") as? String
            XCTAssertNotNil(textColor)
            let selected =
              try await page.web.evaluateJavaScript(
                "document.querySelector('[data-row=\"0:0\"] .gutter-control').getAttribute('aria-checked')"
              ) as? String
            XCTAssertEqual(selected, "true")
          }
        }
      }

      context("with EOF annotations") {
        it("copies only diff content when selecting all text", using: pages) {
          page in
          _ = try await page.load(old: "old", new: "new")
          try await page.run("document.execCommand('selectAll')")
          let text =
            try await page.web.evaluateJavaScript("getSelection().toString()")
            as? String
          XCTAssertEqual(
            text?.trimmingCharacters(in: .whitespacesAndNewlines), "old\nnew")
          XCTAssertFalse(text?.contains("selected") == true)
          XCTAssertFalse(text?.contains("newline") == true)
          XCTAssertFalse(text?.contains("Stage") == true)
        }
      }
    }
  }
}

@MainActor
final class LineSelectionMessageTests: Rundown.TestCase
{
  @MainActor
  private final class Delegate: HunkStaging
  {
    var applied: [SelectedLineRequest] = []
    var defersCompletion = false
    var completions: [@MainActor (Error?) -> Void] = []
    var didApply: (() -> Void)?

    func stage(hunk: any DiffHunk) {}
    func unstage(hunk: any DiffHunk) {}
    func discard(hunk: any DiffHunk) {}

    func apply(selection: SelectedLineRequest,
               completion: @escaping @MainActor (Error?) -> Void)
    {
      applied.append(selection)
      if defersCompletion { completions.append(completion) }
      else { completion(nil) }
      didApply?()
    }

    func completeNext(_ error: Error?) throws
    {
      let completion = try XCTUnwrap(completions.first)

      completions.removeFirst()
      completion(error)
    }
  }

  @MainActor
  private final class MessageFixture
  {
    let controller = FileDiffController()
    let delegate = Delegate()
    let snapshot: LineDiffSnapshot
    var params: [String: Any]

    init() throws
    {
      XTRepository.initialize()

      let old = (1...30).map { "line \($0)\n" }.joined()
      let new = old.replacingOccurrences(of: "line 2\n", with: "TWO\n")
                   .replacingOccurrences(of: "line 28\n", with: "LATER\n")

      snapshot = try LineDiffSnapshot(path: "file.txt",
                                      old: .init(data: Data(old.utf8)),
                                      new: .init(data: Data(new.utf8)),
                                      contextLines: 0)
      params = [
        "action": "lineSelection", "operation": "stage",
        "generation": snapshot.generation.uuidString, "hunk": 0,
        "rows": ["0:0"], "selection": ["0:0", "1:1"], "scrollY": 0.0,
      ]
      controller.stagingDelegate = delegate
      controller.lineSnapshot = snapshot
    }

    func dispatch() throws
    {
      controller.handleLineMessage(try XCTUnwrap(LineSelectionMessage(params)))
    }
  }

  @MainActor
  private final class ActionFixture
  {
    let page: LineSelectionWebFixture
    let delegate = Delegate()

    init(testCase: XCTestCase)
    {
      page = LineSelectionWebFixture(testCase: testCase)
      delegate.defersCompletion = true
    }

    func load(untracked: Bool) async throws
    {
      let snapshot = try await page.load(old: untracked ? "" : "old\n",
                                         new: "one\ntwo\n", oldExists: !untracked)

      page.connectController(snapshot: snapshot, delegate: delegate)
    }

    func select(_ rows: [String]) async throws
    {
      let data = try JSONSerialization.data(withJSONObject: rows)
      let json = try XCTUnwrap(String(data: data, encoding: .utf8))

      try await page.run("""
        \(json).forEach((id, index) => {
          document.querySelector(`[data-row="${id}"] .gutter-control`)
            .dispatchEvent(new MouseEvent('click', {bubbles:true, metaKey:index > 0}));
        });
        """)
    }

    func submit() async throws
    {
      let submitted = page.testCase.expectation(description: "Line action submitted")

      delegate.didApply = { submitted.fulfill() }
      try await page.run("document.querySelector('[data-line-action=stage]').click()")
      await page.testCase.fulfillment(of: [submitted], timeout: 5)
      delegate.didApply = nil
    }

    func assertControlsDisabled(_ expected: Bool,
                                file: StaticString = #filePath, line: UInt = #line) async throws
    {
      let disabled = try await page.web.evaluateJavaScript("""
        [...document.querySelectorAll('[data-line-action], .line-clear')]
          .every(button => button.disabled === \(expected))
        """) as? Bool

      XCTAssertEqual(disabled, true, file: file, line: line)
    }

    func replaceSnapshot(path: String = "file.txt") async throws -> LineDiffSnapshot
    {
      let snapshot = try LineDiffSnapshot(path: path, old: page.renderer.lineSnapshot?.old,
                                          new: .init(data: Data("one\ntwo\nexternal\n".utf8)))

      page.renderer.resetLineSelection()
      page.renderer.lineSnapshot = snapshot
      try await page.display(snapshot)
      return snapshot
    }

    func openDiscard(rows: [String]) async throws -> NSWindow
    {
      let began = page.testCase.expectation(forNotification: NSWindow.willBeginSheetNotification,
                                           object: page.window)

      // Attach the controller to the real test window so it presents an AppKit sheet.
      page.renderer.view = page.web
      try await select(rows)
      try await page.run("document.querySelector('[data-line-action=discard]').click()")
      await page.testCase.fulfillment(of: [began], timeout: 5)
      return try XCTUnwrap(page.window.attachedSheet)
    }

    func respond(to sheet: NSWindow, with response: NSApplication.ModalResponse) async throws
    {
      let ended = page.testCase.expectation(forNotification: NSWindow.didEndSheetNotification,
                                           object: page.window)

      NSApp.endSheet(sheet, returnCode: response.rawValue)
      await page.testCase.fulfillment(of: [ended], timeout: 5)
      try await page.run("true")
    }
  }

  private let messages = MainActorFixture {
    try MessageFixture()
  }

  private func actions(untracked: Bool = false) -> AsyncMainActorFixture<ActionFixture>
  {
    AsyncMainActorFixture {
      let fixture = ActionFixture(testCase: self)

      do {
        try await fixture.load(untracked: untracked)
        return fixture
      }
      catch {
        fixture.page.close()
        throw error
      }
    } cleanup: { fixture in
      fixture.page.close()
    }
  }

  func testNativeMessages() throws
  {
    try spec("Native line-selection messages") {
      context("with malformed payloads") {
        for (key, value) in [("operation", "unknown" as Any), ("rows", [42] as Any),
                             ("scrollY", Double.nan as Any), ("scrollY", Double.infinity as Any)] {
          it("rejects an invalid \(key): \(value)", using: messages) {
            fixture in
            fixture.params[key] = value
            XCTAssertNil(LineSelectionMessage(fixture.params))
          }
        }
      }

      context("with valid payloads") {
        it("dispatches only the requested hunk", using: messages) {
          fixture in
          try fixture.dispatch()
          XCTAssertEqual(fixture.delegate.applied.count, 1)
          XCTAssertEqual(fixture.delegate.applied.first?.rows, ["0:0"])
        }

        it("rejects rows from another hunk", using: messages) {
          fixture in
          fixture.params["rows"] = ["1:1"]
          try fixture.dispatch()
          XCTAssertTrue(fixture.delegate.applied.isEmpty)
        }

        it("rejects an outdated generation", using: messages) {
          fixture in
          fixture.params["generation"] = UUID().uuidString
          try fixture.dispatch()
          XCTAssertTrue(fixture.delegate.applied.isEmpty)
        }

        it("ignores actions without a staging delegate", using: messages) {
          fixture in
          fixture.controller.stagingDelegate = nil
          try fixture.dispatch()
          XCTAssertFalse(fixture.controller.lineBusy)
          XCTAssertNil(fixture.controller.pendingLineSelection)
        }
      }

      context("after the displayed diff changes") {
        for change in ["whitespace", "context", "binary", "no difference", "navigation", "clear"] {
          it("invalidates captured actions after \(change)", using: messages) {
            fixture in
            switch change {
              case "whitespace":
                fixture.controller.whitespace =
                  fixture.controller.whitespace == .showAll ? .ignoreEOL : .showAll
              case "context": fixture.controller.contextLines += 1
              case "binary": fixture.controller.loadOrNotify(diffResult: .binary)
              case "no difference": fixture.controller.loadOrNotify(diffResult: .noDifference)
              case "navigation": fixture.controller.load(selection: [])
              default: fixture.controller.clear()
            }
            try fixture.dispatch()
            XCTAssertNil(fixture.controller.lineSnapshot)
            XCTAssertNil(fixture.controller.patch)
            XCTAssertNil(fixture.controller.diffMaker)
            XCTAssertTrue(fixture.delegate.applied.isEmpty)
          }
        }
      }
    }
  }

  func testActionCompletion() async throws
  {
    try await spec("Pending line actions") {
      context("while submission is pending") {
        it("ignores duplicate browser and native requests", using: actions()) {
          fixture in
          try await fixture.select(["0:1"])
          try await fixture.submit()

          let snapshot = try XCTUnwrap(fixture.page.renderer.lineSnapshot)
          let duplicate = try XCTUnwrap(LineSelectionMessage([
            "action": "lineSelection", "operation": "stage",
            "generation": snapshot.generation.uuidString, "hunk": 0,
            "rows": ["0:1"], "selection": ["0:1"], "scrollY": 0.0,
          ]))

          fixture.page.renderer.handleLineMessage(duplicate)
          try await fixture.page.run("document.querySelector('[data-line-action=stage]').click()")
          XCTAssertEqual(fixture.delegate.applied.count, 1)
          try await fixture.assertControlsDisabled(true)
        }
      }

      context("when the staging delegate disappears") {
        it("restores browser controls without dispatching a write", using: actions()) {
          fixture in
          fixture.page.renderer.stagingDelegate = nil
          try await fixture.select(["0:1"])
          try await fixture.page.run("document.querySelector('[data-line-action=stage]').click()")
          try await fixture.page.run("true")
          XCTAssertTrue(fixture.delegate.applied.isEmpty)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          try await fixture.assertControlsDisabled(false)
        }
      }

      context("when submission fails") {
        it("restores controls and preserves the selection", using: actions()) {
          fixture in
          try await fixture.select(["0:1"])
          try await fixture.submit()
          try fixture.delegate.completeNext(RepoError.patchMismatch)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          XCTAssertFalse(fixture.page.renderer.lineApplying)
          XCTAssertNil(fixture.page.renderer.pendingLineSelection)
          try await fixture.page.assertRows(["0:1"])
          try await fixture.assertControlsDisabled(false)
        }

        it("retries the same selection once", using: actions()) {
          fixture in
          try await fixture.select(["0:1"])
          try await fixture.submit()
          try fixture.delegate.completeNext(RepoError.patchMismatch)
          try await fixture.submit()
          try fixture.delegate.completeNext(nil)
          XCTAssertEqual(fixture.delegate.applied.count, 2)
          XCTAssertEqual(fixture.delegate.applied[0].rows, fixture.delegate.applied[1].rows)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          XCTAssertFalse(fixture.page.renderer.lineApplying)
          XCTAssertEqual(fixture.page.renderer.pendingLineSelection?.selected, ["0:1"])
          XCTAssertTrue(fixture.delegate.completions.isEmpty)
        }
      }

      context("after navigation replaces a pending action") {
        it("clears the previous selection", using: actions()) {
          fixture in
          try await fixture.select(["0:1"])
          try await fixture.submit()
          await fixture.page.navigate { fixture.page.renderer.load(selection: []) }
          XCTAssertNil(fixture.page.renderer.lineSnapshot)
          XCTAssertNil(fixture.page.renderer.pendingLineSelection)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          _ = try await fixture.replaceSnapshot(path: "other.txt")
          try await fixture.page.assertRows([])
        }

        it("ignores the old completion while a new action is pending", using: actions()) {
          fixture in
          try await fixture.select(["0:1"])
          try await fixture.submit()

          let next = try await fixture.replaceSnapshot(path: "other.txt")

          try await fixture.select(["0:1"])
          try await fixture.submit()
          try fixture.delegate.completeNext(RepoError.patchMismatch)
          XCTAssertTrue(fixture.page.renderer.lineBusy)
          XCTAssertTrue(fixture.page.renderer.lineApplying)
          XCTAssertEqual(fixture.page.renderer.pendingLineSelection?.request.snapshot.generation,
                         next.generation)
          try await fixture.assertControlsDisabled(true)
          try fixture.delegate.completeNext(RepoError.patchMismatch)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          try await fixture.page.assertRows(["0:1"])
        }
      }
    }
  }

  func testDiscardConfirmation() async throws
  {
    try await spec("Captured discard confirmations") {
      context("when the current confirmation is canceled") {
        it("preserves selection without dispatching a write", using: actions(untracked: true)) {
          fixture in
          let sheet = try await fixture.openDiscard(rows: ["0:0"])

          try await fixture.respond(to: sheet, with: .alertSecondButtonReturn)
          XCTAssertTrue(fixture.delegate.applied.isEmpty)
          XCTAssertFalse(fixture.page.renderer.lineBusy)
          try await fixture.page.assertRows(["0:0"])
          try await fixture.assertControlsDisabled(false)
        }
      }

      context("after sources or navigation invalidate a deletion confirmation") {
        for path in ["file.txt", "other.txt"] {
          it("ignores stale deletion approval before acting on \(path)",
             using: actions(untracked: true)) {
            fixture in
            let sheet = try await fixture.openDiscard(rows: ["0:0", "0:1"])
            let next = try await fixture.replaceSnapshot(path: path)

            try await fixture.respond(to: sheet, with: .alertFirstButtonReturn)
            XCTAssertTrue(fixture.delegate.applied.isEmpty)
            XCTAssertFalse(fixture.page.renderer.lineBusy)
            try await fixture.page.assertRows([])
            try await fixture.select(["0:2"])
            try await fixture.submit()
            XCTAssertEqual(fixture.delegate.applied.count, 1)
            XCTAssertEqual(fixture.delegate.applied.first?.snapshot.generation, next.generation)
            XCTAssertEqual(fixture.delegate.applied.first?.snapshot.path, path)
          }
        }
      }
    }
  }
}
