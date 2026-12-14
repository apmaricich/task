import Foundation

// MARK: - Scan Command

/// The result of a recursive directory scan.
///
/// `matches` holds the bare base name of each matching subdirectory (sorted and
/// deduplicated); `warnings` holds one line per unreadable or malformed tasks.json.
struct ScanResult {
    var matches: [String] = []
    var warnings: [String] = []
}

/// Prepend "#" to a tag when it is missing.
func normalizeTagForScan(_ tag: String) -> String {
    tag.hasPrefix("#") ? tag : "#" + tag
}

/// Recursively collect candidate subdirectory URLs below `dirPath`.
///
/// Dot-prefixed directories are skipped entirely (never enumerated or listed) and
/// symlinked directories are never followed (never enumerated or listed). Only
/// subdirectories at depth 1...maxDepth (number of path components below the root)
/// are added to `results`. `dirPath` is the absolute path of the directory currently
/// being enumerated, at depth `dirDepth` (the root is depth 0).
func enumerateSubdirectories(dirPath: String, maxDepth: Int, dirDepth: Int, into results: inout [URL]) {
    guard dirDepth < maxDepth else { return }

    let fileManager = FileManager.default
    guard let entries = try? fileManager.contentsOfDirectory(atPath: dirPath) else { return }

    for name in entries {
        // Dot-prefixed directories: skip entirely
        if name.hasPrefix(".") { continue }

        let childPath = (dirPath as NSString).appendingPathComponent(name)
        let childURL = URL(fileURLWithPath: childPath)

        let values = try? childURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])

        // Never follow symlinked directories
        if values?.isSymbolicLink == true { continue }
        if values?.isDirectory != true { continue }

        let childDepth = dirDepth + 1
        if childDepth > maxDepth { continue }

        results.append(childURL)

        if childDepth < maxDepth {
            enumerateSubdirectories(dirPath: childPath, maxDepth: maxDepth, dirDepth: childDepth, into: &results)
        }
    }
}

/// Compute the path of `filePath` relative to `rootPath` (both are absolute paths).
func relativePath(root: String, to filePath: String) -> String {
    let rootComponents = root.split(separator: "/").map(String.init)
    let fileComponents = filePath.split(separator: "/").map(String.init)

    var prefix = 0
    while prefix < rootComponents.count && prefix < fileComponents.count
        && rootComponents[prefix] == fileComponents[prefix] {
        prefix += 1
    }

    return fileComponents[prefix...].joined(separator: "/")
}

/// The validated contents of a candidate's tasks.json file.
enum CandidateOutcome {
    case valid(tasks: [[String: Any]], backlogTags: [String])
    case invalid(reason: String)
}

/// Parse and validate a tasks.json file directly (Data + JSONSerialization).
/// Never writes to the file.
func validateCandidateTasks(tasksPath: String) -> CandidateOutcome {
    let data: Data
    do {
        data = try Data(contentsOf: URL(fileURLWithPath: tasksPath))
    } catch {
        return .invalid(reason: "could not read tasks.json")
    }

    let parsed: Any
    do {
        parsed = try JSONSerialization.jsonObject(with: data, options: [])
    } catch {
        return .invalid(reason: "invalid JSON")
    }

    guard let obj = parsed as? [String: Any] else {
        return .invalid(reason: "not a JSON object")
    }

    // "tasks" must be an array when present; individual entries that are not JSON
    // objects are skipped silently. Absent "tasks" is treated as [].
    var tasks: [[String: Any]] = []
    if let rawTasks = obj["tasks"] {
        guard let taskArray = rawTasks as? [Any] else {
            return .invalid(reason: "'tasks' must be an array")
        }
        tasks = taskArray.compactMap { $0 as? [String: Any] }
    }

    // "config.backlogTags" must be an array of strings when present.
    let config = obj["config"] as? [String: Any]
    let rawBacklogTags = config?["backlogTags"]

    var backlogTags: [String] = []
    if let rawBacklogTags = rawBacklogTags {
        guard let tagArray = rawBacklogTags as? [String] else {
            return .invalid(reason: "'config.backlogTags' must be an array of strings")
        }
        backlogTags = tagArray
    }

    return .valid(tasks: tasks, backlogTags: backlogTags)
}

/// A candidate matches iff at least one task is uncompleted (task["completed"] is not
/// true) and has no tags contained in the store's backlogTags (both sides normalized).
func isMatchingCandidate(tasks: [[String: Any]], backlogTags: [String]) -> Bool {
    let normalizedBacklogTags = Set(backlogTags.map(normalizeTagForScan))

    return tasks.contains { task in
        let completed = task["completed"] as? Bool ?? false
        if completed { return false }

        let tags = (task["tags"] as? [String]) ?? []
        let hasBacklogTag = tags.contains { tag in
            normalizedBacklogTags.contains(normalizeTagForScan(tag))
        }
        return !hasBacklogTag
    }
}

/// Walk `root` recursively up to `depth` path components below it, read each candidate
/// tasks.json directly, and return the base names of matching subdirectories plus one
/// warning per bad file.
///
/// A candidate subdirectory contains a tasks.json file. Only subdirectories of the root
/// are considered; the root itself is never listed. Symlinked directories are never
/// followed and dot-prefixed directories (including their whole subtrees) are never
/// enumerated or listed.
func findMatchingDirectories(root: String, depth: Int) -> ScanResult {
    let rootURL = URL(fileURLWithPath: root).standardizedFileURL
    let rootPath = rootURL.path
    let fileManager = FileManager.default

    var result = ScanResult()
    var candidates: [URL] = []
    enumerateSubdirectories(dirPath: rootPath, maxDepth: depth, dirDepth: 0, into: &candidates)

    for dirURL in candidates {
        let dirPath = dirURL.path
        let tasksPath = (dirPath as NSString).appendingPathComponent("tasks.json")

        // Only subdirectories containing a tasks.json file are candidates
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: tasksPath, isDirectory: &isDir), !isDir.boolValue else { continue }

        let relative = relativePath(root: rootPath, to: tasksPath)

        switch validateCandidateTasks(tasksPath: tasksPath) {
        case .invalid(let reason):
            result.warnings.append("Warning: \(relative): \(reason)")
        case .valid(let tasks, let backlogTags):
            if isMatchingCandidate(tasks: tasks, backlogTags: backlogTags) {
                result.matches.append(dirURL.lastPathComponent)
            }
        }
    }

    result.matches = Array(Set(result.matches)).sorted()
    result.warnings = Array(Set(result.warnings)).sorted()
    return result
}

/// Handle the `task scan` command: validate the arguments, resolve the root, scan it,
/// print matches to stdout and warnings to stderr. Exits non-zero on invalid input.
func handleScan(args: [String: String]) {
    let rootPath = args["id"] ?? "."

    // The root must exist and be a directory
    let fileManager = FileManager.default
    var isDir: ObjCBool = false
    if !fileManager.fileExists(atPath: rootPath, isDirectory: &isDir) {
        print("Error: path not found: \(rootPath)")
        exit(1)
    }
    if !isDir.boolValue {
        print("Error: not a directory: \(rootPath)")
        exit(1)
    }

    // --depth must be a non-negative integer (default 3)
    let depth: Int
    if let depthStr = args["--depth"] {
        guard let value = Int(depthStr), value >= 0 else {
            print("Error: --depth must be a non-negative integer")
            exit(1)
        }
        depth = value
    } else {
        depth = 3
    }

    let rootURL = URL(fileURLWithPath: rootPath).standardizedFileURL
    let result = findMatchingDirectories(root: rootURL.path, depth: depth)

    for match in result.matches {
        print(match)
    }
    for warning in result.warnings {
        FileHandle.standardError.write(Data((warning + "\n").utf8))
    }
}
