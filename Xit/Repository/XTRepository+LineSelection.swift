import Foundation

/// Optional capability for repositories that support content-level writes.
public protocol LineStaging: AnyObject
{
  func lineSnapshot(
    path: String, context: LineDiffContext,
    whitespace: WhitespaceSetting, contextLines: UInt
  ) throws -> LineDiffSnapshot?
  func applyLineSelection(_ request: SelectedLineRequest) throws
}

extension LineStaging
{
  public func lineSnapshot(
    path: String, context: LineDiffContext,
    whitespace: WhitespaceSetting, contextLines: UInt
  ) throws -> LineDiffSnapshot? { nil }

  public func applyLineSelection(_ request: SelectedLineRequest) throws
  {
    throw RepoError.patchMismatch
  }
}

extension XTRepository
{
  public func lineSnapshot(
    path: String, context: LineDiffContext,
    whitespace: WhitespaceSetting = .showAll,
    contextLines: UInt = 3
  ) throws -> LineDiffSnapshot?
  {
    guard !path.isEmpty, !path.hasPrefix("/"),
      !path.split(separator: "/").contains(".."),
      let index = GitIndex(repository: gitRepo)
    else { return nil }
    let status = try self.status(file: path)
    let allowed: Set<DeltaStatus> = [
      .unmodified, .added, .deleted, .modified, .untracked,
    ]
    guard allowed.contains(status.0), allowed.contains(status.1),
      !(1...3).contains(where: {
        git_index_get_bypath(index.index, path, Int32($0)) != nil
      })
    else { return nil }

    guard try supportsLineFilters(path: path) else { return nil }

    let head = headReference?.resolve()?.targetOID as? GitOID
    let headCommit = head.flatMap { commit(forOID: $0) }
    let baseline =
      context == .amend
      ? headCommit?.parentOIDs.first.flatMap { commit(forOID: $0) } : headCommit
    guard try supportsLineStatus(path: path, baseline: baseline?.tree)
    else { return nil }

    let indexed = try lineIndexVersion(index, path: path)
    let old =
      try context == .workspace
      ? indexed : lineTreeVersion(baseline?.tree, path: path)
    let new =
      try context == .workspace ? lineWorkspaceVersion(path: path) : indexed
    guard
      [old, new].compactMap({ $0 }).allSatisfy({
        !$0.data.contains(0) && String(data: $0.data, encoding: .utf8) != nil
      })
    else { return nil }
    return try .init(
      repositoryPath: repoURL.standardizedFileURL.path,
      path: path, context: context, head: head, old: old, new: new,
      whitespace: whitespace, contextLines: contextLines)
  }

  /// Single-path status queries cannot detect renames. Use a fresh full list
  /// with the actual displayed baseline before offering content-only writes.
  private func supportsLineStatus(path: String, baseline: GitTree?) throws -> Bool
  {
    var options = git_status_options.defaultOptions()
    let flags: StatusOptions = [.includeUntracked, .recurseUntrackedDirs,
                                .renamesHeadToIndex, .renamesIndexToWorkdir,
                                .noRefresh]
    options.flags = flags.rawValue
    options.baseline = baseline?.tree
    if baseline == nil { options.show = GIT_STATUS_SHOW_WORKDIR_ONLY }
    var list: OpaquePointer?
    let code = withExtendedLifetime(baseline) {
      git_status_list_new(&list, gitRepo, &options)
    }
    try RepoError.throwIfGitError(code)
    guard let list else { throw RepoError.unexpected }
    defer { git_status_list_free(list) }
    for index in 0..<git_status_list_entrycount(list) {
      guard let entry = git_status_byindex(list, index)?.pointee else { continue }
      for pointer in [entry.head_to_index, entry.index_to_workdir] {
        guard let delta = pointer?.pointee else { continue }
        let paths = [delta.old_file.path, delta.new_file.path].compactMap {
          $0.map { String(cString: $0) }
        }
        if paths.contains(path) &&
            [GIT_DELTA_RENAMED, GIT_DELTA_COPIED, GIT_DELTA_TYPECHANGE,
             GIT_DELTA_CONFLICTED].contains(delta.status) {
          return false
        }
      }
    }
    return true
  }

  private func lineTreeVersion(_ tree: GitTree?, path: String) throws
    -> LineFileVersion?
  {
    guard let entry = tree?.entry(path: path) else { return nil }
    let mode = git_tree_entry_filemode(entry.entry).rawValue
    guard mode == 0o100644 || mode == 0o100755,
      let blob = entry.object as? GitBlob, let data = blob.makeData()
    else { throw RepoError.patchMismatch }
    return .init(data: data, mode: mode)
  }

  private func lineIndexVersion(_ index: GitIndex, path: String) throws
    -> LineFileVersion?
  {
    guard let entry = index.entry(at: path) else { return nil }
    let mode = entry.gitEntry.mode
    guard mode == 0o100644 || mode == 0o100755,
      let blob = GitBlob(repository: gitRepo, oid: entry.oid),
      let data = blob.makeData()
    else { throw RepoError.patchMismatch }
    return .init(data: data, mode: mode)
  }

  private func lineWorkspaceVersion(path: String) throws -> LineFileVersion?
  {
    let url = repoURL.appendingPathComponent(path)
    // Check each component: a regular file reached through a symlink is
    // not a regular workspace path we can atomically replace safely.
    var componentURL = repoURL
    for component in path.split(separator: "/") {
      componentURL.appendPathComponent(String(component))
      if let attributes = try? FileManager.default.attributesOfItem(
        atPath: componentURL.path),
        attributes[.type] as? FileAttributeType == .typeSymbolicLink
      {
        throw RepoError.patchMismatch
      }
    }
    let attributes: [FileAttributeKey: Any]
    do {
      attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    }
    catch let error as NSError where error.code == NSFileReadNoSuchFileError {
      return nil
    }
    guard attributes[.type] as? FileAttributeType == .typeRegular
    else { throw RepoError.patchMismatch }
    let permissions =
      (attributes[.posixPermissions] as? NSNumber)?.uint32Value ?? 0o644
    return .init(
      data: try Data(contentsOf: url),
      mode: permissions & 0o111 != 0 ? 0o100755 : 0o100644)
  }

  private func supportsLineFilters(path: String) throws -> Bool
  {
    // Buffer writes bypass Git's clean/smudge filters. Do not claim support
    // for transformed content until the complete filter pipeline is honored.
    for attribute in [
      "filter", "working-tree-encoding", "ident", "eol", "text", "crlf",
    ] {
      var value: UnsafePointer<CChar>?
      try RepoError.throwIfGitError(
        git_attr_get(&value, gitRepo, 0, path, attribute))
      let kind = git_attr_value(value)
      if kind == GIT_ATTR_VALUE_TRUE || kind == GIT_ATTR_VALUE_STRING {
        return false
      }
    }
    var configPointer: OpaquePointer?
    if git_repository_config_snapshot(&configPointer, gitRepo) == 0,
      let configPointer
    {
      defer { git_config_free(configPointer) }
      var autocrlf: UnsafePointer<CChar>?
      if git_config_get_string(&autocrlf, configPointer, "core.autocrlf") == 0,
        let autocrlf, !["false", "0"].contains(String(cString: autocrlf))
      {
        return false
      }
    }
    return true
  }

  public func applyLineSelection(_ request: SelectedLineRequest) throws
  {
    let snapshot = request.snapshot
    // Rebuild the validated request; callers cannot bypass the hunk boundary
    // or the hidden-whitespace restriction by constructing a value directly.
    _ = try snapshot.request(
      action: request.action, hunk: request.hunk,
      rows: Array(request.rows))
    guard !request.rows.isEmpty else { return }
    try performWriting {
      func validate() throws
      {
        guard snapshot.repositoryPath == repoURL.standardizedFileURL.path,
          let current = try lineSnapshot(
            path: snapshot.path, context: snapshot.context,
            whitespace: snapshot.whitespace,
            contextLines: snapshot.contextLines),
          current.sameSources(as: snapshot)
        else { throw RepoError.patchMismatch }
      }
      try validate()
      let result = try request.result()
      try validate()
      if request.action == .discard {
        let url = repoURL.appendingPathComponent(snapshot.path)
        if let version = result.version {
          let attributes = try? FileManager.default.attributesOfItem(
            atPath: url.path)
          try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true)
          try version.data.write(to: url, options: .atomic)
          let permissions =
            attributes?[.posixPermissions]
            ?? NSNumber(value: version.mode == 0o100755 ? 0o755 : 0o644)
          try FileManager.default.setAttributes(
            [.posixPermissions: permissions], ofItemAtPath: url.path)
        }
        else {
          try FileManager.default.removeItem(at: url)
        }
      }
      else {
        guard let index = GitIndex(repository: gitRepo) else {
          throw RepoError.unexpected
        }
        if let version = result.version {
          try index.add(
            data: version.data, path: snapshot.path, mode: version.mode)
        }
        else {
          try index.remove(path: snapshot.path)
        }
        try index.save()
      }
      invalidateIndex()
    }
  }
}
