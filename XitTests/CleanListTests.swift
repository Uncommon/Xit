import Rundown
import XCTest
import AppKit
import SwiftUI
@testable import Xit

final class DummyDraggingSession: NSDraggingSession {}

@MainActor
final class CleanPanelDelegateMock: CleanPanelDelegate
{
  var onRefresh: (() -> Void)?

  func closePanel() {}
  func clean(_ files: [String]) throws {}
  func show(_ files: [String]) {}
  func refresh() { onRefresh?() }
}

/// Provides shared state and a coordinator for testing clean list pasteboard and drag behavior.
///
/// Starts with one ignored and one non-ignored file, an empty selection, and a mock
/// delegate. File URLs resolve relative to `/tmp/repo` without creating files on disk.
@MainActor
private final class CleanListFixture
{
  let model = CleanData()
  let delegate = CleanPanelDelegateMock()
  let tableView = NSTableView()
  let rootURL = URL(fileURLWithPath: "/tmp/repo")
  var selection = Set<String>()

  lazy var coordinator: CleanList.Coordinator = {
    let list = CleanList(data: model,
                         selection: Binding(get: { [weak self] in
                           self?.selection ?? []
                         }, set: { [weak self] in
                           self?.selection = $0
                         }),
                         delegate: delegate,
                         fileURLForPath: { [rootURL] in
                           rootURL.appendingPathComponent($0)
                         })

    return list.makeCoordinator()
  }()

  init()
  {
    model.mode = .all
    model.items = [
      .init(path: "foo.txt", ignored: false),
      .init(path: "ignored.log", ignored: true),
    ]
  }
}

@MainActor
final class CleanListTests: Rundown.TestCase
{
  func testPasteboardWriters() throws
  {
    var fixture: CleanListFixture!

    try spec("Clean list pasteboard writers") {
      context("with an empty list") {
        beforeEach {
          fixture = CleanListFixture()
          fixture.model.items = []
        }

        for row in [-1, 0] {
          it("returns nil for row \(row)") {
            XCTAssertNil(fixture.coordinator.tableView(
              fixture.tableView, pasteboardWriterForRow: row))
          }
        }
      }

      for (name, mode, paths) in [
        ("showing all files", CleanMode.all, ["foo.txt", "ignored.log"]),
        ("showing only ignored files", CleanMode.ignored, ["ignored.log"]),
      ] {
        context(name) {
          beforeEach {
            fixture = CleanListFixture()
            fixture.model.mode = mode
          }

          for (row, path) in paths.enumerated() {
            it("writes the file URL for \(path) at row \(row)") {
              let writer = fixture.coordinator.tableView(
                fixture.tableView, pasteboardWriterForRow: row)

              XCTAssertEqual(writer as? URL,
                             fixture.rootURL.appendingPathComponent(path))
            }
          }

          for row in [-1, paths.count] {
            it("returns nil for out-of-bounds row \(row)") {
              XCTAssertNil(fixture.coordinator.tableView(
                fixture.tableView, pasteboardWriterForRow: row))
            }
          }
        }
      }
    }
  }

  func testDragging() throws
  {
    var fixture: CleanListFixture!

    try spec("Clean list dragging") {
      describe("beginning a drag") {
        context("with another row already selected") {
          beforeEach {
            fixture = CleanListFixture()
            fixture.tableView.allowsMultipleSelection = true
            fixture.tableView.addTableColumn(.init(identifier: .init("file")))
            fixture.tableView.dataSource = fixture.coordinator
            fixture.tableView.delegate = fixture.coordinator
            fixture.tableView.reloadData()
            fixture.tableView.selectRowIndexes([0], byExtendingSelection: false)
          }

          for rows: IndexSet in [[1], [0, 1]] {
            it("replaces the selection with dragged rows \(Array(rows))") {
              XCTAssertEqual(fixture.tableView.numberOfRows, 2)
              XCTAssertEqual(fixture.tableView.selectedRowIndexes, IndexSet([0]))

              fixture.coordinator.tableView(fixture.tableView,
                                            draggingSession: DummyDraggingSession(),
                                            willBeginAt: .zero,
                                            forRowIndexes: rows)

              XCTAssertEqual(fixture.tableView.selectedRowIndexes, rows)
            }
          }
        }
      }

      describe("ending a drag") {
        context("after moving files") {
          beforeEach {
            fixture = CleanListFixture()
            fixture.selection = ["foo.txt"]
          }

          it("clears the selection and refreshes the list") {
            let refresh = self.expectation(description: "refresh called")

            fixture.delegate.onRefresh = {
              refresh.fulfill()
            }

            fixture.coordinator.tableView(fixture.tableView,
                                          draggingSession: DummyDraggingSession(),
                                          endedAt: .zero,
                                          operation: .move)

            self.wait(for: [refresh], timeout: 1.0)
            XCTAssertTrue(fixture.selection.isEmpty)
          }
        }
      }
    }
  }
}
