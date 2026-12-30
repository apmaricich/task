import Foundation

// MARK: - Task Store Errors

/// Errors thrown by the throwing store primitives. Public methods catch these
/// and surface them with `Error: ...` + `exit(1)`; the throwing primitives
/// never exit themselves.
internal enum TaskStoreError: Error, CustomStringConvertible {
    /// The store file exists but is unreadable or not a JSON object; it was
    /// backed up (best-effort) before the error was thrown.
    case corruptStore(backupPath: String)
    /// The store could not be loaded (and the backup attempt also failed).
    case loadFailed(reason: String)
    /// The store could not be written.
    case saveFailed(reason: String)

    var description: String {
        switch self {
        case .corruptStore(let backupPath):
            return "corrupt tasks store; backed up to \(backupPath)"
        case .loadFailed(let reason):
            return "failed to load tasks store: \(reason)"
        case .saveFailed(let reason):
            return "failed to save tasks store: \(reason)"
        }
    }
}

// MARK: - Store Snapshot

/// The single-load snapshot for the TUI refresh path: everything the periodic
/// refresh needs, parsed from one `loadStore()` call. Values are computed by
/// the same private helpers the individual public getters use, so they are
/// byte-identical to calling `list()` / `getSortField()` / `getPinTags()` /
/// `getBacklogTags()` / `getAgentTags()` / `reminders()` separately.
struct StoreSnapshot: Sendable {
    /// The parsed, sorted task list (same sort/priority as `list()`).
    let tasks: [Task]
    let sortField: String
    let pinTags: [String]
    let backlogTags: [String]
    /// Preserves the empty→`["#working"]` default.
    let agentTags: [String]
    let reminders: [Reminder]
}

// MARK: - Task Store

class TaskStore {
    private let filePath: String

    init(filePath: String = "tasks.json") {
        self.filePath = filePath
    }

    private func defaultStore() -> [String: Any] {
        return ["tasks": [], "config": ["sort": "completed"], "reminders": []]
    }

    /// Copies the corrupt store file to `<basename>.corrupt-<timestamp>` in the
    /// same directory (ISO-ish, seconds precision). If a backup with the same
    /// timestamped name already exists and is byte-identical to the original
    /// file, it is reused. If the destination exists but differs, a numeric
    /// suffix (-1, -2, …) is appended until a usable name is found. Returns the
    /// backup path on success, or nil if the backup itself failed. Never throws.
    private func backupCorruptFile() -> String? {
        let fileManager = FileManager.default
        let basename = (filePath as NSString).lastPathComponent
        let dir = (filePath as NSString).deletingLastPathComponent
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.timeZone = TimeZone.current
        let basePath = (dir as NSString).appendingPathComponent("\(basename).corrupt-\(formatter.string(from: Date()))")

        // Read the source once: the backup destination must be compared against it.
        let sourceData: Data
        do {
            sourceData = try Data(contentsOf: URL(fileURLWithPath: filePath))
        } catch {
            return nil
        }

        var candidate = basePath
        var suffix = 0
        while true {
            if !fileManager.fileExists(atPath: candidate) {
                do {
                    try fileManager.copyItem(atPath: filePath, toPath: candidate)
                    return candidate
                } catch {
                    return nil
                }
            }
            // A same-timestamped backup that holds byte-identical content is
            // reused rather than duplicated (e.g. two CLI invocations in the same second).
            if let existingData = try? Data(contentsOf: URL(fileURLWithPath: candidate)), existingData == sourceData {
                return candidate
            }
            suffix += 1
            if suffix > 1000 { return nil }
            candidate = "\(basePath)-\(suffix)"
        }
    }

    /// Loads the store. A missing file returns the default store. An existing
    /// file that cannot be read or parsed as a JSON object is backed up (best
    /// effort) and throws.
    internal func loadStore() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: filePath) else {
            return defaultStore()
        }

        let data: Data
        do {
            data = try Data(contentsOf: URL(fileURLWithPath: filePath))
        } catch {
            if let backupPath = backupCorruptFile() {
                throw TaskStoreError.corruptStore(backupPath: backupPath)
            }
            throw TaskStoreError.loadFailed(reason: "\(error); backup failed")
        }

        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data, options: [])
        } catch {
            if let backupPath = backupCorruptFile() {
                throw TaskStoreError.corruptStore(backupPath: backupPath)
            }
            throw TaskStoreError.loadFailed(reason: "\(error); backup failed")
        }

        guard let decoded = parsed as? [String: Any] else {
            if let backupPath = backupCorruptFile() {
                throw TaskStoreError.corruptStore(backupPath: backupPath)
            }
            throw TaskStoreError.loadFailed(reason: "not a JSON object; backup failed")
        }
        return decoded
    }

    /// Recursively checks that a value is representable in JSONSerialization —
    /// JSON-nulled optionals, NSNumber, String, arrays and [String: Any] dicts.
    /// Anything else (including class instances) would make JSONSerialization
    /// raise an uncatchable NSException, so it is rejected here instead.
    /// Throws .saveFailed with the offending path.
    private func validateEncodable(_ value: Any, path: String) throws {
        // Any is always cast-wrapped by the Optional bridge; the payload is the
        // bare value (or a nil-wrapped value, which JSONSerialization writes as null).
        let unwrapped: Any
        if let optional = value as? Any? {
            switch optional {
            case .some(let payload): unwrapped = payload
            case .none: return
            }
        } else {
            unwrapped = value
        }

        if unwrapped is NSNull { return }
        if unwrapped is Bool { return }
        if unwrapped is NSNumber { return }
        if unwrapped is String { return }
        if let array = unwrapped as? [Any] {
            for (index, element) in array.enumerated() {
                try validateEncodable(element, path: "\(path)[\(index)]")
            }
            return
        }
        if let dict = unwrapped as? [String: Any] {
            for (key, element) in dict {
                try validateEncodable(element, path: "\(path).\(key)")
            }
            return
        }
        throw TaskStoreError.saveFailed(
            reason: "value at \(path) (\(type(of: value))) is not JSON-encodable"
        )
    }

    /// Saves the store atomically. Throws on an encoding or write failure.
    internal func saveStore(_ store: [String: Any]) throws {
        // Validate first: JSONSerialization raises an uncatchable NSException on
        // unencodable values, so that failure must become a Swift error here.
        try validateEncodable(store, path: "store")
        do {
            let data = try JSONSerialization.data(withJSONObject: store, options: [.prettyPrinted])
            try data.write(to: URL(fileURLWithPath: filePath), options: [.atomic])
        } catch {
            throw TaskStoreError.saveFailed(reason: "\(error)")
        }
    }

    /// Load the store, or print a clear error and exit(1). Public entry points use this.
    private func storeOrExit() -> [String: Any] {
        do {
            return try loadStore()
        } catch {
            print("Error: \(error)")
            exit(1)
        }
    }

    /// Save the store, or print a clear error and exit(1). Public entry points use this.
    private func saveOrExit(_ store: [String: Any]) {
        do {
            try saveStore(store)
        } catch {
            print("Error: \(error)")
            exit(1)
        }
    }

    // MARK: - Store Lock

    /// Re-entrancy depth for nested mutating calls on this instance. Only the
    /// outermost call acquires the lock; nested calls (a mutating method
    /// calling another mutating method) reuse the outer lock so they cannot
    /// deadlock against themselves.
    private var lockDepth = 0

    /// Sidecar lock file (`<filePath>.lock`). The lock lives next to the store
    /// because the atomic save renames `tasks.json` on every write, which would
    /// defeat a lock on `tasks.json` itself.
    private var lockFilePath: String { filePath + ".lock" }

    /// Holds an exclusive `flock` on the sidecar lock file for the entire
    /// read-modify-write (load -> mutate -> save). On lock-file or flock
    /// failure, prints a clear `Error: ...` and exit(1), matching the existing
    /// error pattern. The lock is released on every exit path via defer.
    private func withStoreLock<T>(_ body: () throws -> T) -> T {
        lockDepth += 1
        defer { lockDepth -= 1 }

        if lockDepth > 1 {
            // Already inside the outermost lock on this instance.
            do {
                return try body()
            } catch {
                print("Error: \(error)")
                exit(1)
            }
        }

        let lockFD = open(lockFilePath, O_CREAT | O_RDWR, 0o644)
        if lockFD < 0 {
            print("Error: could not open lock file \(lockFilePath)")
            exit(1)
        }

        if flock(lockFD, LOCK_EX) != 0 {
            close(lockFD)
            print("Error: could not lock \(lockFilePath)")
            exit(1)
        }

        defer {
            flock(lockFD, LOCK_UN)
            close(lockFD)
        }

        do {
            return try body()
        } catch {
            print("Error: \(error)")
            exit(1)
        }
    }

    func initStore() {
        withStoreLock {
            var store = storeOrExit()
            store["config"] = ["sort": "completed", "tagDisplayLimit": 0, "lists": ["backlogTags", "pinTags", "command"]]
            store["reminders"] = []
            saveOrExit(store)
            print("Task store initialized at \(filePath)")
        }
    }

    /// The parsed, sorted task list for a loaded store — the same parse/sort
    /// pipeline `list()` runs, so a snapshot's tasks are byte-identical to
    /// `list()`.
    private func parsedTasks(_ store: [String: Any]) -> [Task] {
        let tasks = store["tasks"] as? [[String: Any]] ?? []
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        let sortField = config["sort"] as? String ?? "completed"

        let taskInstances: [Task] = tasks.compactMap {
            var task = Task(
                id: $0["id"] as? Int ?? 0,
                title: $0["title"] as? String ?? "",
                description: $0["description"] as? String ?? "",
                tags: $0["tags"] as? [String] ?? []
            )
            task.completed = $0["completed"] as? Bool ?? false
            // If no createdDate, use current time so it sorts correctly
            task.createdDate = $0["createdDate"] as? Double ?? Date().timeIntervalSince1970
            task.completedDate = $0["completedDate"] as? Double
            task.updatedDate = $0["updatedDate"] as? Double
            return task
        }

        return sortTasks(taskInstances, by: sortField)
    }

    func list() -> [Task] {
        return parsedTasks(storeOrExit())
    }

    func track(title: String, description: String, tags: [String] = []) -> Task {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []

            let nextId = tasks.isEmpty ? 1 : tasks.map { $0["id"] as? Int ?? 0 }.max()! + 1
            var task = Task(id: nextId, title: title, description: description, tags: tags)
            let now = Date().timeIntervalSince1970
            task.completed = true
            task.completedDate = now

            var taskDict: [String: Any] = [
                "id": task.id,
                "title": task.title,
                "description": task.description,
                "completed": true,
                "createdDate": now,
                "completedDate": now
            ]
            if !task.tags.isEmpty {
                taskDict["tags"] = task.tags
            }
            tasks.append(taskDict)

            store["tasks"] = tasks
            saveOrExit(store)

            return task
        }
    }

    func add(title: String, description: String, tags: [String] = []) -> Task {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []

            let nextId = tasks.isEmpty ? 1 : tasks.map { $0["id"] as? Int ?? 0 }.max()! + 1
            let task = Task(id: nextId, title: title, description: description, tags: tags)
            var taskDict: [String: Any] = [
                "id": task.id,
                "title": task.title,
                "description": task.description,
                "completed": task.completed,
                "createdDate": task.createdDate
            ]
            if !task.tags.isEmpty {
                taskDict["tags"] = task.tags
            }
            tasks.append(taskDict)

            store["tasks"] = tasks
            saveOrExit(store)

            return task
        }
    }

    func update(id: Int, title: String?, description: String?, tags: [String]? = nil) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            if let title = title {
                tasks[index]["title"] = title
            }
            if let description = description {
                tasks[index]["description"] = description
            }
            if let tags = tags {
                let existing = (tasks[index]["tags"] as? [String]) ?? []
                tasks[index]["tags"] = self.toggleTags(existingTags: existing, tagsToToggle: tags)
            }
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func done(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            let isCompleted = tasks[index]["completed"] as? Bool ?? false

            if isCompleted {
                // Toggle back to uncompleted
                tasks[index].removeValue(forKey: "completed")
                tasks[index].removeValue(forKey: "completedDate")
            } else {
                // Mark as completed
                tasks[index]["completed"] = true
                tasks[index]["completedDate"] = Date().timeIntervalSince1970
            }

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func delete(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            tasks.remove(at: index)
            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func setConfig(key: String, value: String) {
        withStoreLock {
            var store = storeOrExit()
            var config = store["config"] as? [String: Any] ?? [:]

            // Try to parse as integer
            if let intValue = Int(value) {
                config[key] = intValue
            } else {
                config[key] = value
            }

            store["config"] = config
            saveOrExit(store)
            print("Updated config: \(key) = \(value)")
        }
    }

    func setConfig(key: String, value: [String]) {
        withStoreLock {
            var store = storeOrExit()
            var config = store["config"] as? [String: Any] ?? [:]

            // If the value is empty, store as empty array
            if value.isEmpty {
                config[key] = []
            } else {
                config[key] = value
            }

            store["config"] = config
            saveOrExit(store)
            print("Updated config: \(key) = \(value.joined(separator: ","))")
        }
    }

    func getConfig() -> [String: Any] {
        let store = storeOrExit()
        return store["config"] as? [String: Any] ?? [:]
    }

    /// The configured sort field — the same value `getSortField()` returns,
    /// computed from an already-loaded store.
    private func sortField(from store: [String: Any]) -> String {
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        return config["sort"] as? String ?? "completed"
    }

    func getSortField() -> String {
        return sortField(from: storeOrExit())
    }

    func getDisplayLimit() -> Int {
        let store = storeOrExit()
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        return config["displayLimit"] as? Int ?? 0
    }

    func getTagDisplayLimit() -> Int {
        let store = storeOrExit()
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        return config["tagDisplayLimit"] as? Int ?? 0
    }

    /// The parsed config tags for `key` — the same value `getConfigTags(_:)`
    /// returns, computed from an already-loaded store.
    private func configTags(_ store: [String: Any], key: String) -> [String] {
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]

        // Must be an array of strings
        if let tags = config[key] as? [String] {
            return tags.map { $0.hasPrefix("#") ? $0 : "#" + $0 }
        }

        // If value exists but is not an array, it's an error
        if config[key] != nil {
            print("Error: \(key) must be an array of strings")
            exit(1)
        }

        return []
    }

    func getConfigTags(_ key: String) -> [String] {
        return configTags(storeOrExit(), key: key)
    }

    func setConfigTags(_ key: String, tags: [String]) {
        withStoreLock {
            var store = storeOrExit()
            var config = store["config"] as? [String: Any] ?? [:]

            // Store as array
            config[key] = tags

            store["config"] = config
            saveOrExit(store)
            print("Updated config: \(key) = \(tags.joined(separator: ","))")
        }
    }

    func getCommands() -> [String] {
        let store = storeOrExit()
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]

        if let commands = config["command"] as? [String] {
            return commands
        }

        if let command = config["command"] as? String {
            return [command]
        }

        return []
    }

    func setCommands(_ commands: [String]) {
        withStoreLock {
            var store = storeOrExit()
            var config = store["config"] as? [String: Any] ?? [:]
            config["commands"] = commands
            store["config"] = config
            saveOrExit(store)
            print("Updated config: commands = \(commands.joined(separator: ","))")
        }
    }

    func getPinTags() -> [String] {
        return getConfigTags("pinTags")
    }

    func getBacklogTags() -> [String] {
        return getConfigTags("backlogTags")
    }

    /// The agent tags with the empty→`["#working"]` default — the same value
    /// `getAgentTags()` returns, computed from an already-loaded store.
    private func agentTags(from store: [String: Any]) -> [String] {
        let tags = configTags(store, key: "agentTags")
        if tags.isEmpty {
            return ["#working"]
        }
        return tags
    }

    func getAgentTags() -> [String] {
        return agentTags(from: storeOrExit())
    }

    func getShowBacklog() -> Bool {
        let store = storeOrExit()
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        if let showBacklog = config["showBacklog"] as? Bool {
            return showBacklog
        }
        if let showBacklogStr = config["showBacklog"] as? String {
            return showBacklogStr == "true"
        }
        return false
    }

    func getShowCompleted() -> Bool {
        let store = storeOrExit()
        let config = store["config"] as? [String: Any] ?? ["sort": "completed"]
        if let showCompleted = config["showCompleted"] as? Bool {
            return showCompleted
        }
        if let showCompletedStr = config["showCompleted"] as? String {
            return showCompletedStr == "true"
        }
        return true
    }

    func parseTags(_ tagsStr: String) -> [String] {
        return tagsStr
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { tag in
                if tag.hasPrefix("#") {
                    return tag
                }
                return "#" + tag
            }
            .filter { !$0.isEmpty }
    }

    /// Toggle tags: remove any that exist, add any that don't (to the end).
    func toggleTags(existingTags: [String], tagsToToggle: [String]) -> [String] {
        var result = existingTags
        for tag in tagsToToggle {
            if let index = result.firstIndex(of: tag) {
                result.remove(at: index)
            } else {
                result.append(tag)
            }
        }
        return result
    }

    func addTag(id: Int, tag: String) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            var tags = tasks[index]["tags"] as? [String] ?? []
            let normalized = tag.hasPrefix("#") ? tag : "#" + tag

            if tags.contains(normalized) {
                return true
            }

            tags.append(normalized)
            tasks[index]["tags"] = tags
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func removeTag(id: Int, tag: String) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            var tags = tasks[index]["tags"] as? [String] ?? []
            let normalized = tag.hasPrefix("#") ? tag : "#" + tag

            guard let tagIndex = tags.firstIndex(of: normalized) else {
                return true
            }

            tags.remove(at: tagIndex)
            if tags.isEmpty {
                tasks[index].removeValue(forKey: "tags")
            } else {
                tasks[index]["tags"] = tags
            }
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    /// Removes a tag from every task that has it. Returns the IDs of tasks that were modified.
    func removeTagFromAll(tag: String) -> [Int] {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let normalized = tag.hasPrefix("#") ? tag : "#" + tag
            var modifiedIds: [Int] = []
            var modified = false

            for index in tasks.indices {
                var tags = tasks[index]["tags"] as? [String] ?? []
                guard let tagIndex = tags.firstIndex(of: normalized) else { continue }

                tags.remove(at: tagIndex)
                if tags.isEmpty {
                    tasks[index].removeValue(forKey: "tags")
                } else {
                    tasks[index]["tags"] = tags
                }
                tasks[index]["updatedDate"] = Date().timeIntervalSince1970

                if let id = tasks[index]["id"] as? Int {
                    modifiedIds.append(id)
                }
                modified = true
            }

            guard modified else { return [] }

            store["tasks"] = tasks
            saveOrExit(store)
            return modifiedIds
        }
    }

    func readyTask(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            let backlogTags = getBacklogTags()
            guard !backlogTags.isEmpty else { return false }

            var tags = tasks[index]["tags"] as? [String] ?? []
            let hadBacklogTag = tags.contains(where: { backlogTags.contains($0) })
            tags = tags.filter { !backlogTags.contains($0) }

            if tags.isEmpty {
                tasks[index].removeValue(forKey: "tags")
            } else {
                tasks[index]["tags"] = tags
            }
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return hadBacklogTag
        }
    }

    func pinTask(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            let pinTags = getPinTags()
            guard !pinTags.isEmpty else {
                print("Error: no pinTags configured. Set with 'task config pinTags #tag'")
                return false
            }

            var tags = tasks[index]["tags"] as? [String] ?? []

            // Toggle the first pin tag: remove if present, add if absent
            tags = self.toggleTags(existingTags: tags, tagsToToggle: [pinTags[0]])

            if tags.isEmpty {
                tasks[index].removeValue(forKey: "tags")
            } else {
                tasks[index]["tags"] = tags
            }
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func toggleAgentTag(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var tasks = store["tasks"] as? [[String: Any]] ?? []
            let index = tasks.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            let agentTags = getAgentTags()

            var tags = tasks[index]["tags"] as? [String] ?? []

            // Toggle the first agent tag: remove if present, add if absent
            tags = self.toggleTags(existingTags: tags, tagsToToggle: [agentTags[0]])

            if tags.isEmpty {
                tasks[index].removeValue(forKey: "tags")
            } else {
                tasks[index]["tags"] = tags
            }
            tasks[index]["updatedDate"] = Date().timeIntervalSince1970

            store["tasks"] = tasks
            saveOrExit(store)
            return true
        }
    }

    func getTask(id: Int) -> Task? {
        let store = storeOrExit()
        let tasks = store["tasks"] as? [[String: Any]] ?? []

        let taskDict = tasks.first { $0["id"] as? Int == id }
        guard let taskDict = taskDict else { return nil }

        var task = Task(
            id: taskDict["id"] as? Int ?? 0,
            title: taskDict["title"] as? String ?? "",
            description: taskDict["description"] as? String ?? "",
            tags: taskDict["tags"] as? [String] ?? []
        )
        task.completed = taskDict["completed"] as? Bool ?? false
        task.createdDate = taskDict["createdDate"] as? Double ?? task.createdDate
        task.completedDate = taskDict["completedDate"] as? Double
        task.updatedDate = taskDict["updatedDate"] as? Double
        return task
    }

    private func sortUncompleted(_ tasks: [Task]) -> [Task] {
        return tasks.sorted { taskA, taskB in
            if taskA.createdDate == 0.0 && taskB.createdDate == 0.0 {
                return taskA.id < taskB.id
            }
            if taskA.createdDate == 0.0 {
                return false
            }
            if taskB.createdDate == 0.0 {
                return true
            }
            return taskA.createdDate < taskB.createdDate
        }
    }

    private func sortCompleted(_ tasks: [Task]) -> [Task] {
        return tasks.sorted { taskA, taskB in
            if taskA.completedDate == nil && taskB.completedDate == nil {
                return taskA.id < taskB.id
            }
            if taskA.completedDate == nil {
                return false
            }
            if taskB.completedDate == nil {
                return true
            }
            return taskA.completedDate! > taskB.completedDate!
        }
    }

    /// The parsed reminders for a loaded store — the same value `reminders()`
    /// returns, computed from an already-loaded store.
    private func parsedReminders(from store: [String: Any]) -> [Reminder] {
        let reminders = store["reminders"] as? [[String: Any]] ?? []

        return reminders.compactMap {
            guard let id = $0["id"] as? Int,
                  let text = $0["text"] as? String else {
                return nil
            }
            return Reminder(id: id, text: text)
        }
    }

    func reminders() -> [Reminder] {
        return parsedReminders(from: storeOrExit())
    }

    /// Loads the store ONCE and returns everything the TUI refresh path needs —
    /// the parsed, sorted task list, sortField, pin tags, backlog tags, agent
    /// tags (with the empty→`["#working"]` default) and reminders. Values are
    /// computed by the same helpers the public getters use, so they are
    /// byte-identical to calling `list()` / `getSortField()` / `getPinTags()` /
    /// `getBacklogTags()` / `getAgentTags()` / `reminders()` separately.
    func snapshot() -> StoreSnapshot {
        let store = storeOrExit()
        return StoreSnapshot(
            tasks: parsedTasks(store),
            sortField: sortField(from: store),
            pinTags: configTags(store, key: "pinTags"),
            backlogTags: configTags(store, key: "backlogTags"),
            agentTags: agentTags(from: store),
            reminders: parsedReminders(from: store)
        )
    }

    func addReminder(text: String) -> Reminder {
        withStoreLock {
            var store = storeOrExit()
            var reminders = store["reminders"] as? [[String: Any]] ?? []

            let nextId = reminders.isEmpty ? 1 : reminders.map { $0["id"] as? Int ?? 0 }.max()! + 1
            let reminder = Reminder(id: nextId, text: text)

            reminders.append([
                "id": reminder.id,
                "text": reminder.text
            ])

            store["reminders"] = reminders
            saveOrExit(store)

            return reminder
        }
    }

    func deleteReminder(id: Int) -> Bool {
        withStoreLock {
            var store = storeOrExit()
            var reminders = store["reminders"] as? [[String: Any]] ?? []
            let index = reminders.firstIndex { $0["id"] as? Int == id }

            guard let index = index else { return false }

            reminders.remove(at: index)
            store["reminders"] = reminders
            saveOrExit(store)
            return true
        }
    }

    private func sortTasks(_ tasks: [Task], by field: String) -> [Task] {
        switch field {
        case "completed":
            let uncompleted = sortUncompleted(tasks.filter { !$0.completed })
            let completed = sortCompleted(tasks.filter { $0.completed })
            return uncompleted + completed
        case "title":
            return tasks.sorted { $0.title < $1.title }
        case "description":
            return tasks.sorted { $0.description < $1.description }
        case "id":
            return tasks.sorted { $0.id < $1.id }
        default:
            return tasks
        }
    }
}
