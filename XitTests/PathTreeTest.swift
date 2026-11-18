import Rundown
import XCTest
@testable import Xit

final class PathTreeTest: Rundown.TestCase
{
  @MainActor
  func testHierarchy() throws
  {
    try spec("Path hierarchy") {
      context("without folders") {
        it("keeps each item as a leaf") {
          let items = PathTreeNode.makeHierarchy(from: ["first", "second"])

          XCTAssertEqual(items, [.leaf("first"), .leaf("second")])
        }
      }

      context("without explicit folders") {
        it("creates a virtual parent") {
          let items = PathTreeNode.makeHierarchy(from: ["folder/item"])

          XCTAssertEqual(items, [
            .node(path: "folder", children: [.leaf("folder/item")]),
          ])
          XCTAssertNil(items.first?.item)
        }

        context("with nested paths") {
          it("creates every missing ancestor") {
            let items = PathTreeNode.makeHierarchy(from: ["folder1/folder2/item"])

            XCTAssertEqual(items, [
              .node(path: "folder1", children: [
                .node(path: "folder1/folder2", children: [
                  .leaf("folder1/folder2/item"),
                ]),
              ]),
            ])
            XCTAssertNil(items.first?.item)
            XCTAssertNil(items.first?.children?.first?.item)
          }
        }

        context("with siblings inside and outside a folder") {
          it("groups children under one parent and keeps the other leaf") {
            let nodes = ["folder/item1", "folder/item2", "other"]
            let items = PathTreeNode.makeHierarchy(from: nodes)

            XCTAssertEqual(items, [
              .node(path: "folder", children: [
                .leaf("folder/item1"),
                .leaf("folder/item2"),
              ]),
              .leaf("other"),
            ])
          }
        }
      }

      context("with explicit folder") {
        it("preserves the item on the parent node") {
          let nodes = ["folder", "folder/item", "other"]
          let items = PathTreeNode.makeHierarchy(from: nodes)

          XCTAssertEqual(items, [
            .node(item: "folder", children: [.leaf("folder/item")]),
            .leaf("other"),
          ])
          XCTAssertEqual(items.first?.item, "folder")
        }

        context("with explicit nested folders") {
          it("preserves the item at every level") {
            let nodes = ["folder1", "folder1/folder2", "folder1/folder2/item"]
            let items = PathTreeNode.makeHierarchy(from: nodes)

            XCTAssertEqual(items, [
              .node(item: "folder1", children: [
                .node(item: "folder1/folder2", children: [
                  .leaf("folder1/folder2/item"),
                ]),
              ]),
            ])
            XCTAssertEqual(items.first?.item, "folder1")
            XCTAssertEqual(items.first?.children?.first?.item, "folder1/folder2")
          }
        }
      }

      context("with refs prefix") {
        it("omits the namespace ancestors but keeps full item paths") {
          let nodes = ["refs/heads/main1", "refs/heads/work/things1"]
          let items = PathTreeNode.makeHierarchy(from: nodes, prefix: "refs/heads/")

          XCTAssertEqual(items, [
            .leaf("refs/heads/main1"),
            .node(path: "refs/heads/work", children: [
              .leaf("refs/heads/work/things1"),
            ]),
          ])
          XCTAssertNil(items.last?.item)
        }
      }
    }
  }

  @MainActor
  func testFilter() throws
  {
    let scenarios: [(name: String, nodes: [String],
                     queries: [(filter: String, expected: [String])])] = [
      ("with one leaf", ["item"], [
        ("i", ["item"]),
        ("x", []),
      ]),
      ("with sibling leaves", ["first", "second"], [
        ("nd", ["second"]),
      ]),
      ("with a virtual parent", ["folder/item"], [
        ("i", ["folder/item"]),
        ("x", []),
      ]),
      ("with a parent that is also an item", ["folder", "folder/item"], [
        ("f", ["folder"]),
        ("i", ["folder/item"]),
      ]),
      ("with nested virtual parents", ["folder/folder/item"], [
        ("i", ["folder/folder/item"]),
        ("x", []),
      ]),
      ("with a matching virtual folder name", ["folder/group/item"], [
        ("gr", []),
      ]),
    ]

    try spec("Path filtering") {
      for scenario in scenarios {
        context(scenario.name) {
          for query in scenario.queries {
            it("returns \(query.expected) for filter '\(query.filter)'") {
              let items = PathTreeNode.makeHierarchy(from: scenario.nodes)
              let filtered = items.filtered(with: query.filter)
              let expected = PathTreeNode.makeHierarchy(from: query.expected)

              XCTAssertEqual(filtered, expected)
            }
          }
        }
      }
    }
  }
}
