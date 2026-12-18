import Cocoa
import Combine

final class HistoryTableController: NSViewController,
                                    RepositoryWindowViewController
{
  typealias Repository = BasicRepository & FileChangesRepo &
                         CommitStorage & FileContents & Branching
  
  enum ColumnID
  {
    static let commit = ¶"commit"
    static let author = ¶"author"
    static let authorDate = ¶"authorDate"
    static let committer = ¶"committer"
    static let committerDate = ¶"committerDate"
    static let sha = ¶"sha"
    static let refs = ¶"refs"
  }
  
  let columnsMenu = NSMenu()
  @IBOutlet var contextMenu: NSMenu!
  
  var tableView: HistoryTableView { view as! HistoryTableView }
  private(set) var history = GitCommitHistory()
  var repository: any Repository
  { repoController?.repository as! (any Repository) }
  var sinks: [AnyCancellable] = []
  
  func finishLoad(repository: any Repository)
  {
    tableView.headerView?.menu = columnsMenu
    columnsMenu.delegate = self
    tableView.sizeFirstColumnToFit()
    tableView.intercellSpacing.height = 0
    
    loadHistory()

    if let controller = repoUIController {
      sinks.append(contentsOf: [
        controller.repoController.refsPublisher.sinkOnMainQueue {
          [weak self] in
          // To do: dynamic updating
          // - new and changed refs: add if they're not already in the list
          // - deleted and changed refs: recursively remove unreferenced commits

          // For now: just reload
          self?.reload()
        },
        controller.selectionPublisher.sink {
          [weak self] (selection) in
          guard let selection = selection
          else { return }

          self?.selectRow(target: selection.target)
        },
        controller.reselectPublisher.sink {
          [weak self] in
          guard let self,
                let selection = self.repoUIController?.selection
          else { return }

          self.selectRow(target: selection.target, forceScroll: true)
        },
      ])
    }
    else {
      assertionFailure("repoUIController is missing")
    }
  }
  
  public override func viewDidLoad()
  {
    super.viewDidLoad()

    let showColumns = UserDefaults.xit.showColumns

    for column in tableView.tableColumns {
      column.isHidden = !showColumns.contains(column.identifier.rawValue)
    }
  
    tableView.setAccessibilityIdentifier("history")
  }
  
  public override func viewWillDisappear()
  {
    history.abort()
  }
  
  /// Reloads the commit history from scratch.
  public func reload()
  {
    loadHistory()
    tableView.reloadData()
  }
  
  /// Replace the history model and retire work belonging to the previous load.
  @discardableResult
  func beginReload() -> GitCommitHistory
  {
    history.abort()

    let history = GitCommitHistory()

    self.history = history
    history.postProgress = {
      [weak self, weak history] (start, end) in
      guard let history
      else { return }

      self?.batchFinished(start: start, end: end, history: history)
    }
    return history
  }

  func loadHistory()
  {
    let history = beginReload()
    let repository = self.repository

    history.repository = repository

    let queue = Thread.syncOnMain { repoUIController?.queue }

    queue?.executeAsync {
      [self] in
      guard !history.checkAbort()
      else { return }

      Signpost.intervalStart(.historyWalking, object: self)
      defer {
        Signpost.intervalEnd(.historyWalking, object: self)
      }
      
      guard let walker = repository.walker()
      else {
        repoLogger.debug("RevWalker failed")
        return
      }
      
      repository.rebuildRefsIndex()
      walker.setSorting([.topological])
      
      let refs = repository.allRefs()
      
      for ref in refs where ref.fullPath != "refs/stash" {
        if let oid = repository.oid(forRef: ref) {
          walker.push(oid: oid)
        }
      }

      var commits: [GitCommit] = []

      for oid in walker {
        guard !history.checkAbort()
        else { return }

        if let commit = repository.commit(forOID: oid) as? GitCommit {
          commits.append(commit)
        }
      }

      // Transfer the completed array to the main queue without further mutation.
      let loadedCommits = Box(commits)

      DispatchQueue.main.async {
        [weak self] in
        guard let self,
              let commits = loadedCommits.value,
              self.publishCommits(commits, for: history)
        else { return }

        DispatchQueue.global(qos: .userInitiated).async {
          [weak self] in
          guard !history.checkAbort()
          else { return }

          queue?.executeTask {
            Signpost.interval(.connectCommits) {
              history.processFirstBatch()
            }
          }
          DispatchQueue.main.async {
            [weak self] in
            self?.finishReload(history)
          }
        }
      }
    }
  }

  /// Publish walked commits if their history is still current and active.
  /// Return whether the commits were accepted for display.
  func publishCommits(_ commits: [GitCommit], for history: GitCommitHistory)
    -> Bool
  {
    guard self.history === history, !history.checkAbort()
    else { return false }

    history.appendCommits(commits)
    return true
  }

  /// Refresh the table after its current history has been loaded.
  func finishReload(_ history: GitCommitHistory)
  {
    guard self.history === history,
          !history.checkAbort()
    else { return }

    tableView.reloadData()
    ensureSelection()
  }

  /// Refresh visible rows processed by the current history model.
  func batchFinished(start: Int, end: Int, history: GitCommitHistory)
  {
    guard self.history === history, !history.checkAbort()
    else { return }

    let tableView = self.tableView
    let batchRange = start..<end
    let columnRange = 0..<tableView.tableColumns.count
    var updateRange: ClosedRange<Int>?

    tableView.enumerateAvailableRowViews {
      (rowView, row) in
      guard batchRange.contains(row)
      else { return }

      if let oldRange = updateRange {
        let start = min(row, oldRange.lowerBound)
        let end = max(row, oldRange.upperBound)

        updateRange = start...end
      }
      else {
        updateRange = row...row
      }

      if let cellView = rowView.view(atColumn: 0) as? HistoryCellView {
        cellView.needsUpdateConstraints = true
        cellView.needsDisplay = true
      }
      else {
        rowView.needsDisplay = true
      }
    }
    if let range = updateRange {
      tableView.reloadData(forRowIndexes: IndexSet(integersIn: range),
                           columnIndexes: IndexSet(integersIn: columnRange))
    }
  }
  
  func ensureSelection()
  {
    guard let tableView = view as? NSTableView,
          tableView.selectedRowIndexes.isEmpty
    else { return }
    
    guard let selection = repoUIController?.selection
    else { return }
    
    selectRow(target: selection.target, forceScroll: true)
  }
  
  /// Selects the row for the given commit SHA.
  func selectRow(target: SelectionTarget, forceScroll: Bool = false)
  {
    let tableView = view as! NSTableView
    
    objc_sync_enter(self)
    history.syncMutex.lock()
    defer {
      history.syncMutex.unlock()
      objc_sync_exit(self)
    }
    
    guard let oid = target.oid,
          let row = history.entries.firstIndex(where: { $0.commit.id == oid })
    else {
      tableView.deselectAll(self)
      return
    }
    guard tableView.selectedRow != row || tableView.numberOfSelectedRows != 1
    else { return }
    
    tableView.selectRowIndexes(IndexSet(integer: row),
                               byExtendingSelection: false)
    if forceScroll || (view.window?.firstResponder !== tableView) {
      tableView.scrollRowToCenter(row)
    }
  }
  
  public func refreshText()
  {
    for rowIndex in tableView.visibleRows() {
      guard let rowView = tableView.rowView(atRow: rowIndex,
                                            makeIfNecessary: false)
      else { continue }
      
      for column in 0..<rowView.numberOfColumns {
        guard let cellView = rowView.view(atColumn: column) as? NSTableCellView
        else { continue }
        
        setCellTextColor(cellView, index: rowIndex)
      }
    }
  }
  
  func setCellTextColor(_ cellView: NSTableCellView, index: Int)
  {
    let entry = history.entries[index]
    let deemphasized = (entry.commit.parentOIDs.count > 1) &&
                       UserDefaults.xit.deemphasizeMerges

    if let textField = cellView.textField {
      textField.textColor = deemphasized
          ? NSColor.disabledControlTextColor
          : NSColor.controlTextColor
    }
    else if let historyCellView = cellView as? HistoryCellView {
      historyCellView.deemphasized = deemphasized
    }
  }
}

extension HistoryTableController: NSTableViewDelegate
{
  public func displayString(name: String?, email: String?) -> String
  {
    if let name = name {
      if let email = email {
        return "\(name) <\(email)>"
      }
      else {
        return name
      }
    }
    else {
      return email ?? "—"
    }
  }

  public func tableView(_ tableView: NSTableView,
                        viewFor tableColumn: NSTableColumn?,
                        row: Int) -> NSView?
  {
    guard repoController != nil
    else { return nil }
    let visibleRowCount =
          tableView.rows(in: tableView.enclosingScrollView!.bounds).length
    let (entryCount, batchStart) = history.withSync {
      (history.entries.count, history.batchStart)
    }
    let firstProcessRow = min(entryCount, row + visibleRowCount)
    
    if firstProcessRow > batchStart
    {
      history.processBatches(throughRow: firstProcessRow,
                             queue: repoUIController?.queue)
    }
    
    guard (row >= 0) && (row < entryCount)
    else {
      NSLog("Object value request out of bounds")
      return nil
    }
    guard let tableColumn = tableColumn,
          let result = tableView.makeView(withIdentifier: tableColumn.identifier,
                                          owner: self) as? NSTableCellView
    else { return nil }
    
    let entry = history.entries[row]

    switch tableColumn.identifier {
      
      case ColumnID.commit:
        let historyCell = result as! HistoryCellView
        let refsColumnVisible =
              !tableView.columnObject(withIdentifier: ColumnID.refs)!.isHidden

        historyCell.displayMode = refsColumnVisible ? .titleGraph : .all
        historyCell.configure(entry: entry, repository: repository)
        historyCell.mutex = history.syncMutex

      case ColumnID.author:
        result.textField?.stringValue =
            displayString(name: entry.commit.authorName,
                          email: entry.commit.authorEmail)

      case ColumnID.authorDate:
        (result as! DateCellView).date = entry.commit.authorDate

      case ColumnID.committer:
        result.textField?.stringValue =
            displayString(name: entry.commit.committerName,
                          email: entry.commit.committerEmail)

      case ColumnID.committerDate:
        (result as! DateCellView).date = entry.commit.commitDate

      case ColumnID.sha:
        result.textField?.stringValue = entry.commit.id.sha.shortString

      case ColumnID.refs:
        let refsCell = result as! HistoryCellView

        refsCell.displayMode = .refsOnly
        refsCell.configure(entry: entry, repository: repository)
        refsCell.mutex = history.syncMutex

      default:
        return nil
    }
    
    setCellTextColor(result, index: row)
    
    return result
  }
 
  public func tableViewSelectionDidChange(_ notification: Notification)
  {
    guard view.window?.firstResponder === view,
          let tableView = notification.object as? NSTableView
    else { return }
    
    let selectedRow = tableView.selectedRow
    
    if (selectedRow >= 0) && (selectedRow < history.entries.count) {
      repoUIController?.selection =
          CommitSelection(repository: repository,
                          commit: history.entries[selectedRow].commit)
    }
  }

  public func tableView(_ tableView: NSTableView,
                        shouldReorderColumn columnIndex: Int,
                        toColumn newColumnIndex: Int) -> Bool
  {
    return columnIndex != 0 && newColumnIndex != 0
  }
}

extension HistoryTableController: XTTableViewDelegate
{
  func tableViewClickedSelectedRow(_ tableView: NSTableView)
  {
    guard let selectionIndex = tableView.selectedRowIndexes.first,
          let controller = repoUIController
    else { return }
    
    let entry = history.entries[selectionIndex]
    let newSelection = CommitSelection(repository: repository,
                                       commit: entry.commit)
    
    if (controller.selection == nil) ||
       (controller.selection?.target != newSelection.target) ||
       (type(of: controller.selection!) != type(of: newSelection)) {
      controller.selection = newSelection
    }
  }
  
  func menu(forRow row: Int, column: Int) -> NSMenu?
  {
    guard row >= 0
    else { return nil }
    
    return contextMenu
  }
}

extension HistoryTableController: NSTableViewDataSource
{
  public func numberOfRows(in tableView: NSTableView) -> Int
  {
    objc_sync_enter(history)
    defer {
      objc_sync_exit(history)
    }
    return history.entries.count
  }
}
