import Foundation

extension UIString
{
  static let lineSelectionHint =
    ›"""
    Select lines in the gutter or by selecting text. Shift selects a range; \
    ⌘ adds or removes lines in the gutter.
    """
  static let stageSelectedLines = ›"Stage Selected Lines"
  static let unstageSelectedLines = ›"Unstage Selected Lines"
  static let discardSelectedLines = ›"Discard Selected Lines"
  static let hiddenWhitespaceChanges = ›"Hidden whitespace changes"
  static let showWhitespaceForLineActions =
    ›"Show all whitespace changes to enable line actions in this hunk."
  static let selectedLineCountFormat = ›"%d changed lines selected"
  static let selectedLineCountOneFormat = ›"%d changed line selected"
  static let deleteFile = ›"Delete File"
  static let clearSelectedLines = ›"Clear selected lines in this hunk"
  static let noSelectableDiffLines =
    ›"This change has no selectable text lines. Use the file actions."

  static func diffHunkLabel(_ number: Int) -> UIString
  {
    .init(format: "Diff hunk %d", number)
  }

  static func entireHunkAction(_ action: UIString) -> UIString
  {
    .init(format: "%@ entire hunk", action.rawValue)
  }

  static func diffLineLabel(_ row: LineDiffRow) -> UIString
  {
    row.key.type == .addition
      ? .init(format: "Added line %d", row.key.newLine)
      : .init(format: "Deleted line %d", row.key.oldLine)
  }

  static func confirmDiscardLines(_ count: Int, path: String) -> UIString
  {
    count == 1
      ? .init(format: "Discard 1 selected changed line in %@?", path)
      : .init(format: "Discard %d selected changed lines in %@?", count, path)
  }

  static func confirmDeleteUntracked(_ path: String) -> UIString
  {
    .init(format: "Delete the entire untracked file %@?", path)
  }
}
