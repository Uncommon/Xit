import Cocoa
import WebKit

struct PendingLineSelection
{
  let request: SelectedLineRequest
  let result: SelectedLineResult
  let selected: [String]
  let anchor, focus: String?
  let scrollY: Double
}

extension FileDiffController
{
  func resetLineSelection()
  {
    lineSnapshot = nil
    pendingLineSelection = nil
    lineBusy = false
    lineApplying = false
  }

  func renderLineDiffIfAvailable() -> Bool
  {
    guard let selection = currentFileSelection,
      let staging = selection.repoSelection as? StagingSelection,
      stagingType != .none
    else { return false }

    let context: LineDiffContext =
      stagingType == .workspace ? .workspace : (staging.amending ? .amend : .index)
    let snapshot: LineDiffSnapshot

    do {
      guard
        let captured = try selection.fileList.repository.lineSnapshot(
          path: selection.path, context: context, whitespace: whitespace,
          contextLines: contextLines)
      else {
        resetLineSelection()
        return false
      }
      snapshot = captured
    }
    catch {
      resetLineSelection()
      return false
    }
    if let previous = lineSnapshot, previous.sameSources(as: snapshot),
      previous.whitespace == snapshot.whitespace,
      previous.contextLines == snapshot.contextLines,
      pendingLineSelection == nil
    {
      return true
    }

    var restored: [String] = []
    var anchor: String?
    var focus: String?
    var scrollY: Double = 0

    if let pending = pendingLineSelection {
      let mapping = snapshot.remappedSelection(
        after: pending.request,
        result: pending.result,
        rows: pending.selected)

      restored = Array(mapping.values)
      anchor = pending.anchor.flatMap { mapping[$0] }
      focus = pending.focus.flatMap { mapping[$0] }
      scrollY = pending.scrollY
    }

    let restoreFocus = pendingLineSelection != nil

    resetLineSelection()
    lineSnapshot = snapshot
    patch = nil
    if snapshot.hunks.isEmpty {
      showEmptyLineDiff(snapshot)
      return true
    }

    load(
      html: lineDiffHTML(
        snapshot, selection: restored, anchor: anchor,
        focus: focus, scrollY: scrollY, restoreFocus: restoreFocus))
    isLoaded = true
    return true
  }

  private func showEmptyLineDiff(_ snapshot: LineDiffSnapshot)
  {
    resetLineSelection()
    if snapshot.old != snapshot.new {
      loadNotice(.noSelectableDiffLines)
    }
    else { loadNoChangesNotice() }
    isLoaded = true
  }

  func lineDiffHTML(_ snapshot: LineDiffSnapshot, selection: [String] = [],
                    anchor: String? = nil, focus: String? = nil,
                    scrollY: Double = 0, restoreFocus: Bool = false) -> String
  {
    var html = """
      <div id='line-selection-status' class='line-status'
           role='status' aria-live='polite'></div>
      """
    for (index, hunk) in snapshot.hunks.enumerated() {
      html += lineHeaderHTML(hunk, index: index, context: snapshot.context)
      guard !hunk.placeholder else { continue }
      html += "<div class='hunk'>"
      for (line, row) in hunk.rows.enumerated() {
        html += lineRowHTML(row, id: "\(index):\(line)")
      }
      html += "</div>"
    }

    let config: [String: Any] = [
      "generation": snapshot.generation.uuidString,
      "selection": selection, "anchor": anchor as Any? ?? NSNull(),
      "focus": focus as Any? ?? NSNull(), "scrollY": scrollY,
      "restoreFocus": restoreFocus,
      "strings": [
        "count": UIString.selectedLineCountFormat.rawValue,
        "countOne": UIString.selectedLineCountOneFormat.rawValue,
      ],
    ]

    if let data = try? JSONSerialization.data(withJSONObject: config),
      let json = String(data: data, encoding: .utf8)
    {
      let escaped = json.replacingOccurrences(of: "<", with: "\\u003c")

      html += "<script>window.diffSelectionConfig=\(escaped);</script>"
    }
    return Self.htmlTemplate("diff").replacingOccurrences(of: "%@", with: html)
  }

  private func lineHeaderHTML(_ hunk: LineDiffHunk, index: Int,
                              context: LineDiffContext) -> String
  {
    let blocked = hunk.hiddenWhitespace || hunk.placeholder
    let label = UIString.diffHunkLabel(index + 1).rawValue.xmlEscaped
    var html = """
      <div class='hunkhead' data-hunk-header='\(index)'
           role='group' aria-label='\(label)'
           data-blocked='\(blocked)'>
      """

    if hunk.hiddenWhitespace {
      let tip = UIString.showWhitespaceForLineActions.rawValue.xmlEscaped
      let title = UIString.hiddenWhitespaceChanges.rawValue.xmlEscaped

      html += "<span class='hidden-whitespace' title='\(tip)'>\(title)</span>"
    }
    html += "<span class='line-count'></span>"
    html += """
      <button type='button' class='line-clear' hidden
        aria-label='\(UIString.deselectLinesInHunk.rawValue.xmlEscaped)'>\
      \(UIString.deselect.rawValue.xmlEscaped)</button>
      """

    let actions: [(LineDiffAction, UIString, UIString)] =
      context == .workspace
      ? [
        (.stage, .stage, .stageLines),
        (.discard, .discard, .discardLines),
      ]
      : [(.unstage, .unstage, .unstageLines)]

    for (action, whole, selected) in actions {
      let label = UIString.entireHunkAction(whole).rawValue.xmlEscaped

      html += """
        <button type='button' class='hunkbutton'
          data-line-action='\(action.rawValue)'
          data-whole-title='\(whole.rawValue.xmlEscaped)'
          data-selected-title='\(selected.rawValue.xmlEscaped)'
          data-whole-label='\(label)' aria-label='\(label)'
          \(blocked ? "disabled" : "")>\(whole.rawValue.xmlEscaped)</button>
        """
    }
    return html + "</div>"
  }

  private func lineRowHTML(_ row: LineDiffRow, id: String) -> String
  {
    let old = row.key.oldLine > 0 ? String(row.key.oldLine) : ""
    let new = row.key.newLine > 0 ? String(row.key.newLine) : ""
    let kind =
      row.key.type == .addition ? "add" : row.key.type == .deletion ? "del" : "pln"
    let annotation = [.contextEOFNL, .addEOFNL, .deleteEOFNL]
      .contains(row.key.type)
    let rowAttributes = annotation ? "class='pln diff-annotation'" : """
      class='\(kind)' data-row='\(id)' data-changed='\(row.isChange)'
      """
    let label = UIString.diffLineLabel(row).rawValue.xmlEscaped
    let addition = row.key.type == .addition
    let oldClass = row.isChange && !addition ? "old gutter-control" : "old"
    let newClass = row.isChange && addition ? "new gutter-control" : "new"
    let control =
      row.isChange
      ? """
      role='checkbox' aria-label='\(label)'
      aria-checked='false' tabindex='-1'
      """ : ""

    return """
      <div \(rowAttributes)>\
      <span class='\(oldClass)' line='\(old)' \(addition ? "" : control)></span>\
      <span class='\(newClass)' line='\(new)' \(addition ? control : "")></span>\
      <span class='text'>\(row.text.xmlEscaped)</span></div>
      """
  }

  func handleLineMessage(_ message: LineSelectionMessage)
  {
    guard !lineBusy, let snapshot = lineSnapshot,
      snapshot.generation.uuidString == message.generation,
      message.selection.allSatisfy({ snapshot.row($0)?.isChange == true }),
      let request = try? snapshot.request(
        action: message.action, hunk: message.hunk,
        rows: message.rows),
      !request.rows.isEmpty, let result = try? request.result()
    else { return }

    guard let stagingDelegate else {
      webView?.evaluateJavaScript("window.diffLineSelection?.complete()")
      return
    }

    lineBusy = true

    let pending = PendingLineSelection(
      request: request, result: result,
      selected: message.selection, anchor: message.anchor,
      focus: message.focus, scrollY: message.scrollY)
    let perform = { [weak self] in
      guard let self, self.lineSnapshot?.generation == snapshot.generation
      else { return }
      self.lineApplying = true
      self.pendingLineSelection = pending
      stagingDelegate.apply(selection: request) { [weak self] error in
        guard let self, self.lineSnapshot?.generation == snapshot.generation
        else { return }
        self.lineBusy = false
        self.lineApplying = false
        if error != nil {
          self.pendingLineSelection = nil
          self.webView.evaluateJavaScript("window.diffLineSelection?.complete()")
        }
        if let selection = self.currentFileSelection {
          self.load(selection: [selection])
        }
      }
    }
    guard request.action == .discard else {
      perform()
      return
    }
    confirmLineDiscard(request, result: result, perform: perform)
  }

  private func confirmLineDiscard(_ request: SelectedLineRequest,
                                  result: SelectedLineResult,
                                  perform: @escaping () -> Void)
  {
    let snapshot = request.snapshot

    guard let window = view.window else {
      lineBusy = false
      webView.evaluateJavaScript("window.diffLineSelection?.complete()")
      return
    }

    let deletesFile = result.version == nil && snapshot.old == nil
    let alert = NSAlert()

    alert.messageString =
      deletesFile
      ? .confirmDeleteUntracked(snapshot.path)
      : .confirmDiscardLines(request.rows.count, path: snapshot.path)
    alert.addButton(withString: deletesFile ? .deleteFile : .discard)
    alert.addButton(withString: .cancel)
    alert.buttons[0].hasDestructiveAction = true
    alert.beginSheetModal(for: window) { [weak self] response in
      guard let self, self.lineSnapshot?.generation == snapshot.generation else {
        return
      }
      if response == .alertFirstButtonReturn {
        perform()
      }
      else {
        self.lineBusy = false
        self.webView.evaluateJavaScript("window.diffLineSelection?.complete()")
      }
    }
  }
}

struct LineSelectionMessage: Sendable
{
  let generation: String
  let action: LineDiffAction
  let hunk: Int
  let rows, selection: [String]
  let anchor, focus: String?
  let scrollY: Double

  init?(_ params: [String: Any])
  {
    guard params["action"] as? String == "lineSelection",
      let generation = params["generation"] as? String,
      let operation = params["operation"] as? String,
      let action = LineDiffAction(rawValue: operation),
      let hunk = params["hunk"] as? Int,
      let rows = params["rows"] as? [String],
      let selection = params["selection"] as? [String],
      let scrollY = params["scrollY"] as? Double, scrollY.isFinite
    else { return nil }

    self.generation = generation
    self.action = action
    self.hunk = hunk
    self.rows = rows
    self.selection = selection
    self.anchor = params["anchor"] as? String
    self.focus = params["focus"] as? String
    self.scrollY = max(0, scrollY)
  }
}
