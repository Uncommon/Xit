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
        it("preserves LF, CRLF, mixed endings, Unicode, and EOF bytes") {
          for (old, new) in [
            ("", "new"), ("old", ""), ("old", "new\n"),
            ("head\r\nold", "head\r\nnew\r\n"),
            ("a\r\nb\nc", "a\r\nB\nc"),
            ("🍎\n\nlast", "🍎\n\nlast\n"),
            ("old\r\n", "new"),
          ] {
            let diff = try self.snapshot(old, new)
            let all = self.ids(diff)
            XCTAssertEqual(
              try diff.request(action: .stage, hunk: 0, rows: all).result()
                .version?.data,
              Data(new.utf8))
            XCTAssertEqual(
              try diff.request(action: .discard, hunk: 0, rows: all).result()
                .version?.data,
              Data(old.utf8))
            XCTAssertEqual(
              try diff.request(action: .stage, hunk: 0, rows: []).result().version?
                .data,
              Data(old.utf8))
          }
          let diff = try self.snapshot("old", "new\n")
          XCTAssertEqual(
            try diff.request(
              action: .stage, hunk: 0,
              rows: self.ids(diff) { $0.key.type == .addition }
            ).result().version?.data,
            Data("old\nnew\n".utf8))
          let crlf = try self.snapshot("head\r\nold", "head\r\nnew\r\n")
          XCTAssertEqual(
            try crlf.request(
              action: .stage, hunk: 0,
              rows: self.ids(crlf) { $0.key.type == .addition }
            ).result().version?.data,
            Data("head\r\nold\r\nnew\r\n".utf8))
        }
      }

      context("without a terminator in either source") {
        it("inserts only the necessary separator and rejects malformed row IDs") {
          let diff = try self.snapshot("old", "new")
          let additions = self.ids(diff) { $0.key.type == .addition }
          let deletions = self.ids(diff) { $0.key.type == .deletion }
          XCTAssertEqual(
            try diff.request(action: .stage, hunk: 0, rows: additions).result()
              .version?.data,
            Data("old\nnew".utf8))
          XCTAssertEqual(
            try diff.request(action: .discard, hunk: 0, rows: deletions).result()
              .version?.data,
            Data("old\nnew".utf8))
          XCTAssertNil(LineDiffRowID("00:1"))
          XCTAssertNil(LineDiffRowID("0:-1"))
          XCTAssertNil(LineDiffRowID("0:1:2"))
          XCTAssertThrowsError(
            try diff.request(action: .stage, hunk: 0, rows: ["0:01"]))
        }
      }
    }
  }

  func testFileExistenceAndValidation() throws
  {
    try spec("Selected-line request policy") {
      context("with added, deleted, and existing empty files") {
        it("keeps partial file existence separate from empty bytes") {
          let added = try self.snapshot(nil, "one\ntwo\n")
          let rows = self.ids(added)
          XCTAssertEqual(
            try added.request(action: .stage, hunk: 0, rows: [rows[0]]).result()
              .version?.data,
            Data("one\n".utf8))
          XCTAssertEqual(
            try added.request(action: .discard, hunk: 0, rows: [rows[0]]).result()
              .version?.data,
            Data("two\n".utf8))
          XCTAssertNil(
            try added.request(action: .discard, hunk: 0, rows: rows).result()
              .version)
          let deleted = try self.snapshot("one\ntwo\n", nil)
          XCTAssertEqual(
            try deleted.request(
              action: .discard, hunk: 0,
              rows: [self.ids(deleted)[1]]
            ).result().version?.data,
            Data("two\n".utf8))
          XCTAssertNil(
            try deleted.request(action: .stage, hunk: 0, rows: self.ids(deleted))
              .result().version)
          let emptied = try self.snapshot("one\n", "")
          XCTAssertNotNil(
            try emptied.request(action: .stage, hunk: 0, rows: self.ids(emptied))
              .result().version)
        }
      }

      context("with multiple hunks") {
        it("limits actions to one hunk and rejects invalid rows and contexts") {
          let old = (1...30).map { "line \($0)\n" }.joined()
          let new = old.replacingOccurrences(of: "line 2\n", with: "two\n")
            .replacingOccurrences(of: "line 28\n", with: "twenty eight\n")
          let diff = try self.snapshot(old, new, context: 0)
          XCTAssertEqual(diff.hunks.count, 2)
          XCTAssertEqual(
            try diff.request(action: .stage, hunk: 0, rows: self.ids(diff))
              .result().version?.data,
            Data(old.replacingOccurrences(of: "line 2\n", with: "two\n").utf8))
          XCTAssertThrowsError(
            try diff.request(
              action: .stage, hunk: 0, rows: self.ids(diff, hunk: 1)))
          XCTAssertThrowsError(
            try diff.request(action: .stage, hunk: -1, rows: []))
          XCTAssertThrowsError(
            try diff.request(action: .stage, hunk: 0, rows: ["0:999"]))
          XCTAssertThrowsError(
            try diff.request(action: .unstage, hunk: 0, rows: self.ids(diff)))
          let both = self.ids(diff)
          XCTAssertEqual(
            try diff.request(action: .stage, hunk: 0, rows: both + both).result()
              .version?.data,
            try diff.request(action: .stage, hunk: 0, rows: both).result().version?
              .data)
        }
      }
    }
  }

  func testWhitespaceFiltering() throws
  {
    try spec("Filtered diff hunks") {
      context("with whitespace filters enabled") {
        it("blocks actions only where whitespace changes are actually hidden") {
          for setting in [WhitespaceSetting.ignoreAll, .ignoreEOL] {
            let clean = try self.snapshot(
              "a\nold\nz\n", "a\nnew\nz\n", whitespace: setting)
            XCTAssertFalse(clean.hunks[0].hiddenWhitespace)
            let hidden = try self.snapshot(
              "a \nold\nz\n", "a\nnew\nz\n", whitespace: setting)
            XCTAssertTrue(hidden.hunks[0].hiddenWhitespace)
            XCTAssertThrowsError(
              try hidden.request(action: .stage, hunk: 0, rows: self.ids(hidden)))
            let allHidden = try self.snapshot("a \n", "a\n", whitespace: setting)
            XCTAssertEqual(allHidden.hunks.count, 1)
            XCTAssertTrue(allHidden.hunks[0].placeholder)
          }
        }
      }

      context("with hidden changes in another hunk") {
        it("preserves hidden edits and orders fully hidden placeholders") {
          let old = (1...30).map { "line \($0)\n" }.joined()
          let new = old.replacingOccurrences(of: "line 2\n", with: "line 2 \n")
            .replacingOccurrences(of: "line 28\n", with: "changed\n")
          let diff = try self.snapshot(
            old, new, whitespace: .ignoreEOL, context: 2)
          XCTAssertEqual(diff.hunks.count, 2)
          XCTAssertTrue(diff.hunks[0].placeholder)
          XCTAssertFalse(diff.hunks[1].hiddenWhitespace)
          let result = try diff.request(
            action: .stage, hunk: 1, rows: self.ids(diff, hunk: 1)
          ).result()
          XCTAssertEqual(
            result.version?.data,
            Data(old.replacingOccurrences(of: "line 28\n", with: "changed\n").utf8)
          )
          let allHidden = new.replacingOccurrences(
            of: "changed\n", with: "line 28 \n")
          let hidden = try self.snapshot(
            old, allHidden, whitespace: .ignoreEOL, context: 2)
          XCTAssertEqual(hidden.hunks.count, 2)
          XCTAssertTrue(hidden.hunks.allSatisfy(\.placeholder))
          XCTAssertLessThan(
            hidden.hunks[0].sourcePosition, hidden.hunks[1].sourcePosition)
        }
      }
    }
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
    window?.orderOut(nil)
    web?.navigationDelegate = nil
    renderer = nil
    window = nil
    web = nil
    navigation = nil
  }

  func load(
    old: String = "a\nb\nc\nd\n", new: String = "a\nB\nc\nD\n",
    context: UInt = 3, whitespace: WhitespaceSetting = .showAll
  ) async throws -> LineDiffSnapshot
  {
    XTRepository.initialize()
    let snapshot = try LineDiffSnapshot(
      path: "file.txt", old: .init(data: Data(old.utf8)),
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
      context("with native text selection") {
        it(
          "preserves contained text selections while supporting gutter modifiers",
          using: pages
        ) { page in
          _ = try await page.load()
          try await page.run("testGutter('0:1'); testGutter('0:5', true)")
          try await page.assertRows(["0:1", "0:5"])
          try await page.run("testText('0:1', 0, '0:1', 1)")
          try await page.assertRows(["0:1", "0:5"])
          let text =
            try await page.web.evaluateJavaScript("getSelection().toString()")
            as? String
          XCTAssertEqual(text, "b")
          try await page.run("testText('0:2', 0, '0:2', 1)")
          try await page.assertRows(["0:2"])
          try await page.run("testGutter('0:1'); testGutter('0:5', false, true)")
          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          try await page.run("testGutter('0:2', true)")
          try await page.assertRows(["0:1", "0:4", "0:5"])
          try await page.run("testGutter('0:1')")
          try await page.assertRows(["0:1"])
        }

        it(
          "selects touched changed lines and excludes a range endpoint at the next row",
          using: pages
        ) { page in
          _ = try await page.load()
          try await page.run("testText('0:1', 0, '0:1', 0)")
          try await page.assertRows(["0:1"])
          try await page.run("testText('0:2', 0, '0:4', 0)")
          try await page.assertRows(["0:2"])
          let text =
            try await page.web.evaluateJavaScript("getSelection().toString()")
            as? String
          XCTAssertTrue(text?.contains("B") == true)
          XCTAssertFalse(text?.contains("D") == true)
        }
      }

      context("with dragging and keyboard ranges") {
        it(
          "selects changed rows across gaps without changing copied text",
          using: pages
        ) { page in
          _ = try await page.load()
          try await page.run("testDrag('0:1', '0:5')")
          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          let downwardFocus = try await page.web.evaluateJavaScript(
            "document.activeElement.closest('[data-row]').dataset.row")
            as? String
          XCTAssertEqual(downwardFocus, "0:5")
          try await page.run("testDrag('0:5', '0:1')")
          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          let upwardFocus = try await page.web.evaluateJavaScript(
            "document.activeElement.closest('[data-row]').dataset.row")
            as? String
          XCTAssertEqual(upwardFocus, "0:1")
          try await page.run(
            "testGutter('0:1'); testGutter('0:5', true); testText('0:1', 0, '0:5', 1)"
          )
          try await page.assertRows(["0:1", "0:2", "0:4", "0:5"])
          let text =
            try await page.web.evaluateJavaScript("getSelection().toString()")
            as? String
          XCTAssertEqual(text, "b\nB\nc\nd\nD")
          try await page.run(
            """
            testGutter('0:1');
            document.querySelector('[data-row="0:1"] .gutter-control').dispatchEvent(
              new KeyboardEvent('keydown', {key:'ArrowDown', shiftKey:true, bubbles:true}));
            """)
          try await page.assertRows(["0:1", "0:2"])
          let focused =
            try await page.web.evaluateJavaScript(
              "document.activeElement.closest('[data-row]').dataset.row")
            as? String
          XCTAssertEqual(focused, "0:2")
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
        it("keeps each header independent and leaves Space unbound", using: pages)
        { page in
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
        it(
          "retains a labeled, disabled placeholder without selectable rows",
          using: pages
        ) { page in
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
        it(
          "updates only affected rows and supports accessible activation",
          using: pages
        ) { page in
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
        it("preserves row geometry and checked state", using: pages) { page in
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
          let snapshot = self.expectation(description: "WebView preview")
          page.web.takeSnapshot(with: nil) { image, error in
            XCTAssertNil(error)
            if let data = image?.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: data),
              let png = bitmap.representation(using: .png, properties: [:])
            {
              try? png.write(
                to: URL(fileURLWithPath: "/private/tmp/Xit-lines-diff-preview.png")
              )
            }
            snapshot.fulfill()
          }
          await self.fulfillment(of: [snapshot], timeout: 5)
        }
      }

      context("with narrow windows and different appearances") {
        it("keeps wrapped rows, headers, and selected states usable", using: pages)
        { page in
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
  private final class Delegate: HunkStaging
  {
    var applied: [SelectedLineRequest] = []
    var defersCompletion = false
    var completions: [@MainActor (Error?) -> Void] = []
    var didApply: (() -> Void)?
    func stage(hunk: any DiffHunk) {}
    func unstage(hunk: any DiffHunk) {}
    func discard(hunk: any DiffHunk) {}
    func apply(
      selection: SelectedLineRequest,
      completion: @escaping @MainActor (Error?) -> Void
    )
    {
      applied.append(selection)
      if defersCompletion { completions.append(completion) }
      else { completion(nil) }
      didApply?()
    }
  }

  func testNativeMessages() throws
  {
    try spec("Native line-selection messages") {
      context("with malformed or stale payloads") {
        it("rejects invalid requests and dispatches only the current hunk") {
          XTRepository.initialize()
          let old = (1...30).map { "\($0)\n" }.joined()
          let new = old.replacingOccurrences(of: "2\n", with: "TWO\n")
            .replacingOccurrences(of: "28\n", with: "LATER\n")
          let snapshot = try LineDiffSnapshot(
            path: "file.txt", old: .init(data: Data(old.utf8)),
            new: .init(data: Data(new.utf8)), contextLines: 0)
          let controller = FileDiffController()
          let delegate = Delegate()
          controller.stagingDelegate = delegate
          controller.lineSnapshot = snapshot
          var params: [String: Any] = [
            "action": "lineSelection", "operation": "stage",
            "generation": snapshot.generation.uuidString,
            "hunk": 0, "rows": ["0:0"], "selection": ["0:0", "1:1"],
            "scrollY": 0.0,
          ]
          params["rows"] = ["1:1"]
          controller.handleLineMessage(try XCTUnwrap(LineSelectionMessage(params)))
          XCTAssertTrue(delegate.applied.isEmpty)
          params["rows"] = ["0:0"]
          params["generation"] = UUID().uuidString
          controller.handleLineMessage(try XCTUnwrap(LineSelectionMessage(params)))
          XCTAssertTrue(delegate.applied.isEmpty)
          params["generation"] = snapshot.generation.uuidString
          controller.handleLineMessage(try XCTUnwrap(LineSelectionMessage(params)))
          XCTAssertEqual(delegate.applied.count, 1)
          XCTAssertEqual(delegate.applied[0].rows, ["0:0"])
          params["operation"] = "unknown"
          XCTAssertNil(LineSelectionMessage(params))
          params["operation"] = "stage"
          params["rows"] = [42]
          XCTAssertNil(LineSelectionMessage(params))
          controller.clear()
          XCTAssertNil(controller.lineSnapshot)
          XCTAssertNil(controller.patch)
        }
      }

      context("after settings, notices, or navigation change") {
        it("invalidates previously captured actions") {
          XTRepository.initialize()
          let snapshot = try LineDiffSnapshot(
            path: "file.txt",
            old: .init(data: Data("old\n".utf8)),
            new: .init(data: Data("new\n".utf8)))
          let params: [String: Any] = [
            "action": "lineSelection", "operation": "stage",
            "generation": snapshot.generation.uuidString, "hunk": 0,
            "rows": ["0:0"], "selection": ["0:0"], "scrollY": 0.0,
          ]
          let message = try XCTUnwrap(LineSelectionMessage(params))
          let controller = FileDiffController()
          let delegate = Delegate()
          controller.stagingDelegate = delegate
          controller.lineSnapshot = snapshot
          controller.whitespace =
            controller.whitespace == .showAll ? .ignoreEOL : .showAll
          XCTAssertNil(controller.lineSnapshot)
          controller.handleLineMessage(message)
          controller.lineSnapshot = snapshot
          controller.contextLines += 1
          XCTAssertNil(controller.lineSnapshot)
          controller.handleLineMessage(message)
          for notice in [PatchMaker.PatchResult.binary, .noDifference] {
            controller.lineSnapshot = snapshot
            controller.loadOrNotify(diffResult: notice)
            XCTAssertNil(controller.lineSnapshot)
            XCTAssertNil(controller.diffMaker)
            controller.handleLineMessage(message)
          }
          controller.lineSnapshot = snapshot
          controller.load(selection: [])
          controller.handleLineMessage(message)
          XCTAssertTrue(delegate.applied.isEmpty)
        }
      }
    }
  }

  func testActionCompletion() async throws
  {
    let pages = MainActorFixture {
      LineSelectionWebFixture(testCase: self)
    } cleanup: { page in
      page.close()
    }

    try await spec("Pending line actions") {
      context("when an action fails") {
        it(
          "ignores duplicate requests, restores controls, and retries the same selection once",
          using: pages
        ) { page in
          let snapshot = try await page.load()
          let delegate = Delegate()
          delegate.defersCompletion = true
          page.connectController(snapshot: snapshot, delegate: delegate)
          let submitted = self.expectation(description: "First action submitted")
          delegate.didApply = { submitted.fulfill() }
          try await page.run(
            "testGutter('0:1'); document.querySelector('[data-line-action=stage]').click()")
          await self.fulfillment(of: [submitted], timeout: 5)
          XCTAssertTrue(page.renderer.lineBusy)
          XCTAssertTrue(page.renderer.lineApplying)
          let pending = try XCTUnwrap(page.renderer.pendingLineSelection)
          let duplicate = try XCTUnwrap(LineSelectionMessage([
            "action": "lineSelection", "operation": "stage",
            "generation": snapshot.generation.uuidString, "hunk": 0,
            "rows": Array(pending.request.rows), "selection": pending.selected,
            "scrollY": 0.0,
          ]))
          page.renderer.handleLineMessage(duplicate)
          try await page.run("document.querySelector('[data-line-action=stage]').click()")
          XCTAssertEqual(delegate.applied.count, 1)
          let disabled = try await page.web.evaluateJavaScript(
            "[...document.querySelectorAll('[data-line-action], .line-clear')].every(button => button.disabled)"
          ) as? Bool
          XCTAssertEqual(disabled, true)

          let failed = try XCTUnwrap(delegate.completions.first)
          delegate.completions.removeFirst()
          failed(RepoError.patchMismatch)
          XCTAssertFalse(page.renderer.lineBusy)
          XCTAssertFalse(page.renderer.lineApplying)
          XCTAssertNil(page.renderer.pendingLineSelection)
          try await page.assertRows(["0:1"])
          let enabled = try await page.web.evaluateJavaScript(
            "[...document.querySelectorAll('[data-line-action], .line-clear')].every(button => !button.disabled)"
          ) as? Bool
          XCTAssertEqual(enabled, true)

          let retried = self.expectation(description: "Retry submitted")
          delegate.didApply = { retried.fulfill() }
          try await page.run("document.querySelector('[data-line-action=stage]').click()")
          await self.fulfillment(of: [retried], timeout: 5)
          XCTAssertEqual(delegate.applied.count, 2)
          XCTAssertEqual(delegate.applied[1].rows, pending.request.rows)
          let completed = try XCTUnwrap(delegate.completions.first)
          delegate.completions.removeFirst()
          completed(nil)
          XCTAssertFalse(page.renderer.lineBusy)
          XCTAssertFalse(page.renderer.lineApplying)
          XCTAssertEqual(page.renderer.pendingLineSelection?.selected, ["0:1"])
          XCTAssertTrue(delegate.completions.isEmpty)
        }
      }

      context("after navigation replaces a pending action") {
        it(
          "clears the old selection and ignores its completion while a new action is pending",
          using: pages
        ) { page in
          let snapshot = try await page.load()
          let delegate = Delegate()
          delegate.defersCompletion = true
          page.connectController(snapshot: snapshot, delegate: delegate)
          let submitted = self.expectation(description: "Old action submitted")
          delegate.didApply = { submitted.fulfill() }
          try await page.run(
            "testGutter('0:1'); document.querySelector('[data-line-action=stage]').click()")
          await self.fulfillment(of: [submitted], timeout: 5)

          let next = try LineDiffSnapshot(
            path: "other.txt", old: .init(data: Data("before\n".utf8)),
            new: .init(data: Data("after\n".utf8)))
          await page.navigate { page.renderer.load(selection: []) }
          XCTAssertNil(page.renderer.pendingLineSelection)
          XCTAssertFalse(page.renderer.lineBusy)
          page.renderer.lineSnapshot = next
          try await page.display(next)
          try await page.assertRows([])
          let current = self.expectation(description: "New action submitted")
          delegate.didApply = { current.fulfill() }
          try await page.run(
            "document.querySelector('[data-row=\"0:1\"] .gutter-control').click(); document.querySelector('[data-line-action=stage]').click()")
          await self.fulfillment(of: [current], timeout: 5)
          XCTAssertEqual(delegate.applied.count, 2)
          let previous = try XCTUnwrap(delegate.completions.first)
          delegate.completions.removeFirst()
          previous(RepoError.patchMismatch)
          XCTAssertTrue(page.renderer.lineBusy)
          XCTAssertTrue(page.renderer.lineApplying)
          XCTAssertEqual(
            page.renderer.pendingLineSelection?.request.snapshot.generation,
            next.generation)
          let stillDisabled = try await page.web.evaluateJavaScript(
            "document.querySelector('[data-line-action=stage]').disabled") as? Bool
          XCTAssertEqual(stillDisabled, true)
          let completed = try XCTUnwrap(delegate.completions.first)
          delegate.completions.removeFirst()
          completed(RepoError.patchMismatch)
          XCTAssertFalse(page.renderer.lineBusy)
          XCTAssertFalse(page.renderer.lineApplying)
          try await page.assertRows(["0:1"])
        }
      }
    }
  }
}
