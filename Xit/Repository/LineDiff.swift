import Foundation

public enum LineDiffContext: String, Sendable
{
  case workspace, index, amend
}

public enum LineDiffAction: String, Sendable
{
  case stage, unstage, discard
}

/// Absence and an existing empty file are intentionally different values.
public struct LineFileVersion: Equatable, Sendable
{
  let data: Data
  let mode: UInt32

  init(data: Data, mode: UInt32 = 0o100644)
  {
    self.data = data
    self.mode = mode
  }
}

struct LineDiffRowID: Hashable, Sendable
{
  let hunk, line: Int

  init?(_ rawValue: String)
  {
    let parts = rawValue.split(separator: ":")
    guard parts.count == 2, let hunk = Int(parts[0]),
      let line = Int(parts[1]), hunk >= 0, line >= 0,
      rawValue == "\(hunk):\(line)"
    else { return nil }
    self.hunk = hunk
    self.line = line
  }
}

struct LineDiffRow: Sendable
{
  struct Key: Hashable, Sendable
  {
    let type: DiffLineType
    let oldLine, newLine: Int
  }

  let key: Key
  let data: Data
  let newPosition: Int
  var isChange: Bool { key.type == .addition || key.type == .deletion }
  var text: String {
    var bytes = data
    if bytes.last == 10 {
      bytes.removeLast()
      if bytes.last == 13 { bytes.removeLast() }
    }
    return String(decoding: bytes, as: UTF8.self)
  }
}

struct LineDiffHunk: Sendable
{
  let oldStart, oldCount, newStart, newCount: Int
  var rows: [LineDiffRow]
  var hiddenWhitespace = false
  var placeholder = false

  var sourcePosition: Int { rows.first?.newPosition ?? newStart }

  var changeKeys: Set<LineDiffRow.Key> { Set(rows.filter(\.isChange).map(\.key)) }

  func contains(_ row: LineDiffRow) -> Bool
  {
    let oldRange = max(1, oldStart)...max(1, oldStart + oldCount - 1)
    let newRange = max(1, newStart)...max(1, newStart + newCount - 1)
    return
      (row.key.oldLine > 0 && oldCount > 0 && oldRange.contains(row.key.oldLine))
      || (row.key.newLine > 0 && newCount > 0
        && newRange.contains(row.key.newLine))
  }
}

/// Owned bytes and generation-local row identities for one displayed diff.
public struct LineDiffSnapshot: Sendable
{
  let generation: UUID
  let repositoryPath, path: String
  let context: LineDiffContext
  let head: GitOID?
  let old, new: LineFileVersion?
  let whitespace: WhitespaceSetting
  let contextLines: UInt
  let hunks: [LineDiffHunk]
  let canonical: [LineDiffHunk]

  init(
    repositoryPath: String = "", path: String,
    context: LineDiffContext = .workspace, head: GitOID? = nil,
    old: LineFileVersion?, new: LineFileVersion?,
    whitespace: WhitespaceSetting = .showAll, contextLines: UInt = 3
  ) throws
  {
    let oldBytes = old?.data ?? Data()
    let newBytes = new?.data ?? Data()
    guard !oldBytes.contains(0), !newBytes.contains(0),
      String(data: oldBytes, encoding: .utf8) != nil,
      String(data: newBytes, encoding: .utf8) != nil
    else { throw RepoError.patchMismatch }

    self.generation = UUID()
    self.repositoryPath = repositoryPath
    self.path = path
    self.context = context
    self.head = head
    self.old = old
    self.new = new
    self.whitespace = whitespace
    self.contextLines = contextLines
    canonical = try Self.makeHunks(
      old: oldBytes, new: newBytes,
      whitespace: .showAll, context: contextLines)
    if whitespace == .showAll {
      hunks = canonical
    }
    else {
      var displayed = try Self.makeHunks(
        old: oldBytes, new: newBytes,
        whitespace: whitespace,
        context: contextLines)
      let changes = canonical.flatMap(\.rows).filter(\.isChange)
      let oldLines = ByteLines.split(oldBytes)
      let newLines = ByteLines.split(newBytes)
      for index in displayed.indices {
        let hunk = displayed[index]
        let displayedKeys = hunk.changeKeys
        // A filtered context row may compare different bytes on the two sides.
        let changedContext = hunk.rows.contains { row in
          row.key.type == .context && row.key.oldLine > 0 && row.key.newLine > 0
            && oldLines[row.key.oldLine - 1] != newLines[row.key.newLine - 1]
        }
        displayed[index].hiddenWhitespace =
          changedContext
          || changes.contains {
            hunk.contains($0) && !displayedKeys.contains($0.key)
          }
      }
      let visibleHunks = displayed
      for hunk in canonical {
        let omitted = hunk.rows.filter { row in
          row.isChange && !visibleHunks.contains { $0.contains(row) }
        }
        guard !omitted.isEmpty else { continue }
        var placeholder = hunk
        placeholder.rows = omitted
        placeholder.hiddenWhitespace = true
        placeholder.placeholder = true
        displayed.append(placeholder)
      }
      hunks = displayed.sorted { $0.sourcePosition < $1.sourcePosition }
    }
  }

  private static func makeHunks(
    old: Data, new: Data,
    whitespace: WhitespaceSetting,
    context: UInt
  ) throws -> [LineDiffHunk]
  {
    let maker = PatchMaker(from: .data(old), to: .data(new), path: "")
    maker.whitespace = whitespace
    maker.contextLines = context
    guard let patch = maker.makePatch() else { throw RepoError.patchMismatch }
    let oldLines = ByteLines.split(old)
    let newLines = ByteLines.split(new)
    return try (0..<patch.hunkCount).map { index in
      guard let hunk = patch.hunk(at: index) else { throw RepoError.patchMismatch }
      var rows: [LineDiffRow] = []
      var newCursor = max(1, Int(hunk.newStart) + (hunk.newLines < 1 ? 1 : 0))
      hunk.enumerateLines { line in
        let oldLine = Int(line.oldLine)
        let newLine = Int(line.newLine)
        let bytes: Data
        switch line.type {
          case .addition where newLine > 0 && newLine <= newLines.count:
            bytes = newLines[newLine - 1]
          case .context, .deletion:
            guard oldLines.indices.contains(oldLine - 1) else { return }
            bytes = oldLines[oldLine - 1]
          case .contextEOFNL, .addEOFNL, .deleteEOFNL:
            bytes = Data(line.text.utf8)
          default:
            return
        }
        let position = newLine > 0 ? newLine : newCursor
        if newLine > 0 { newCursor = newLine + 1 }
        rows.append(
          .init(
            key: .init(type: line.type, oldLine: oldLine, newLine: newLine),
            data: bytes, newPosition: position))
      }
      return .init(
        oldStart: Int(hunk.oldStart), oldCount: Int(hunk.oldLines),
        newStart: Int(hunk.newStart), newCount: Int(hunk.newLines), rows: rows)
    }
  }

  func sameSources(as other: Self) -> Bool
  {
    repositoryPath == other.repositoryPath && path == other.path
      && context == other.context && head == other.head && old == other.old
      && new == other.new
  }

  func row(_ id: String) -> LineDiffRow?
  {
    guard let rowID = LineDiffRowID(id) else { return nil }
    let hunk = rowID.hunk
    let line = rowID.line
    guard
      hunks.indices.contains(hunk), !hunks[hunk].placeholder,
      hunks[hunk].rows.indices.contains(line)
    else { return nil }
    return hunks[hunk].rows[line]
  }

  func request(action: LineDiffAction, hunk: Int, rows: [String]) throws
    -> SelectedLineRequest
  {
    guard hunks.indices.contains(hunk), !hunks[hunk].hiddenWhitespace,
      !hunks[hunk].placeholder,
      context == .workspace ? action != .unstage : action == .unstage
    else { throw RepoError.patchMismatch }
    let ids = Set(rows)
    guard
      ids.allSatisfy({ id in
        LineDiffRowID(id)?.hunk == hunk
          && row(id)?.isChange == true
      })
    else { throw RepoError.patchMismatch }
    return .init(snapshot: self, action: action, hunk: hunk, rows: ids)
  }

  /// Only map a known in-app edit into its exact expected resulting sources.
  func remappedSelection(
    after request: SelectedLineRequest,
    result: SelectedLineResult,
    rows: [String]
  ) -> [String: String]
  {
    let previous = request.snapshot
    let expectedOld = request.action == .stage ? result.version : previous.old
    let expectedNew = request.action == .stage ? previous.new : result.version
    guard repositoryPath == previous.repositoryPath, path == previous.path,
      context == previous.context, head == previous.head,
      whitespace == previous.whitespace, contextLines == previous.contextLines,
      old == expectedOld, new == expectedNew
    else { return [:] }
    var available: [LineDiffRow.Key: [String]] = [:]
    for (hunkIndex, hunk) in hunks.enumerated()
    where !hunk.placeholder && !hunk.hiddenWhitespace {
      for (index, row) in hunk.rows.enumerated() where row.isChange {
        available[row.key, default: []].append("\(hunkIndex):\(index)")
      }
    }
    var mapped: [String: String] = [:]
    for id in rows {
      guard id.split(separator: ":").first != Substring(String(request.hunk)),
        let row = previous.row(id), row.isChange
      else { continue }
      var oldLine = row.key.oldLine
      var newLine = row.key.newLine
      if request.action == .stage && oldLine > 0 {
        guard let shifted = result.inputLineMapping[oldLine] else { continue }
        oldLine = shifted
      }
      if request.action != .stage && newLine > 0 {
        guard let shifted = result.inputLineMapping[newLine] else { continue }
        newLine = shifted
      }
      let key = LineDiffRow.Key(
        type: row.key.type, oldLine: oldLine, newLine: newLine)
      if let candidates = available[key], candidates.count == 1,
        let candidate = candidates.first, self.row(candidate)?.data == row.data
      {
        mapped[id] = candidate
      }
    }
    return mapped
  }
}

public struct SelectedLineRequest: Sendable
{
  let snapshot: LineDiffSnapshot
  let action: LineDiffAction
  let hunk: Int
  let rows: Set<String>

  func result() throws -> SelectedLineResult
  {
    let selected = Set(rows.compactMap { snapshot.row($0)?.key })
    let reverse = action != .stage
    let input = reverse ? snapshot.new : snapshot.old
    let source = reverse ? snapshot.old : snapshot.new
    let lines = ByteLines.split(input?.data ?? Data())
    let sourceLines = ByteLines.split(source?.data ?? Data())
    var output: [Data] = []
    var outputPositions: [(input: Int, source: Int)] = []
    var mapping: [Int: Int] = [:]
    var cursor = 0

    func copy(until end: Int) throws
    {
      guard end >= cursor, end <= lines.count else {
        throw RepoError.patchMismatch
      }
      while cursor < end {
        mapping[cursor + 1] = output.count + 1
        outputPositions.append((cursor, cursor))
        output.append(lines[cursor])
        cursor += 1
      }
    }

    for hunk in snapshot.canonical {
      let start = reverse ? hunk.newStart : hunk.oldStart
      let count = reverse ? hunk.newCount : hunk.oldCount
      try copy(until: count < 1 ? start : max(0, start - 1))
      for row in hunk.rows {
        let chosen = selected.contains(row.key)
        switch row.key.type {
          case .context:
            try copy(until: cursor + 1)
          case .addition, .deletion:
            let consumes =
              reverse ? row.key.type == .addition : row.key.type == .deletion
            let emits = consumes ? !chosen : chosen
            if emits {
              if consumes { mapping[cursor + 1] = output.count + 1 }
              let sourceLine = reverse ? row.key.oldLine : row.key.newLine
              outputPositions.append((cursor, max(0, sourceLine - 1)))
              output.append(row.data)
            }
            if consumes {
              guard cursor < lines.count, lines[cursor] == row.data
              else { throw RepoError.patchMismatch }
              cursor += 1
            }
          default: break
        }
      }
    }
    try copy(until: lines.count)
    let bytes = ByteLines.join(
      output, positions: outputPositions,
      destination: lines, source: sourceLines)

    return .init(
      version: resultingVersion(bytes, selected: selected,
                                input: input, source: source),
      inputLineMapping: mapping)
  }

  private func resultingVersion(
    _ bytes: Data, selected: Set<LineDiffRow.Key>,
    input: LineFileVersion?, source: LineFileVersion?
  ) -> LineFileVersion?
  {
    let allChanges = Set(
      snapshot.canonical.flatMap(\.rows).filter(\.isChange).map(\.key))
    let complete = !allChanges.isEmpty && selected == allChanges
    let exists = rows.isEmpty ? input != nil : (complete ? source != nil : true)
    guard exists else { return nil }
    return .init(data: bytes, mode: input?.mode ?? source?.mode ?? 0o100644)
  }

}

public struct SelectedLineResult: Sendable
{
  let version: LineFileVersion?
  /// One-based coordinates of input lines retained in the result.
  let inputLineMapping: [Int: Int]
}

/// A byte-oriented line splitter. A final terminator is not an extra empty line.
enum ByteLines
{
  static func split(_ data: Data) -> [Data]
  {
    var result: [Data] = []
    var start = data.startIndex
    for index in data.indices where data[index] == 10 {
      result.append(Data(data[start...index]))
      start = index + 1
    }
    if start < data.endIndex { result.append(Data(data[start..<data.endIndex])) }
    return result
  }

  static func join(
    _ output: [Data], positions: [(input: Int, source: Int)],
    destination: [Data], source: [Data]
  ) -> Data
  {
    var bytes = Data()
    for index in output.indices {
      if index > 0 && output[index - 1].last != 10 {
        let position = positions[index - 1]
        let separator =
          ByteLines.separator(near: position.input, in: destination)
          ?? ByteLines.separator(near: position.source, in: source)
          ?? Data([10])
        bytes.append(separator)
      }
      bytes.append(output[index])
    }

    return bytes
  }

  static func separator(near index: Int, in lines: [Data]) -> Data?
  {
    guard !lines.isEmpty else { return nil }
    for distance in 0..<lines.count {
      for candidate in [index - distance, index + distance]
      where lines.indices.contains(candidate) {
        let line = lines[candidate]
        if line.last == 10 {
          return line.suffix(2) == Data([13, 10]) ? Data([13, 10]) : Data([10])
        }
      }
    }
    return nil
  }
}
