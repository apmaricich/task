import Foundation

// MARK: - Argument Parsing

func parseArguments(_ arguments: [String] = CommandLine.arguments) -> [String: String] {
    var args = arguments
    args.removeFirst() // Remove executable name

    var result: [String: String] = [:]

    while !args.isEmpty {
        let arg = args.removeFirst()

        if arg == "--title" || arg == "-t" {
            if let value = takeValue(&args) {
                result["--title"] = value
            }
        } else if arg == "--description" || arg == "-d" {
            if result["command"] == "list" || args.isEmpty {
                result[arg] = ""
            } else if let value = takeValue(&args) {
                result["--description"] = value
            }
        } else if arg == "--tag" || arg == "-T" {
            if let value = takeValue(&args) {
                appendTagValue(value, to: &result)
            }
        } else if arg == "--all" || arg == "-a" {
            result["all"] = "true"
        } else if arg == "--file" || arg == "-f" {
            if let value = takeValue(&args) {
                result["--file"] = value
            }
        } else if arg == "--width" || arg == "-W" {
            if let value = takeValue(&args) {
                result["--width"] = value
            }
        } else if arg == "--depth" {
            if let value = takeValue(&args) {
                result["--depth"] = value
            }
        } else if arg == "--help" || arg == "-h" {
            result["--help"] = ""
        } else {
            handleCommandArg(arg, remainingArgs: args, result: &result)
        }
    }

    return result
}

/// Handles a non-flag argument: the command itself, or a trailing argument after the command.
func handleCommandArg(_ arg: String, remainingArgs: [String], result: inout [String: String]) {
    if result["command"] == nil {
        result["command"] = arg
    } else if result["command"] == "add" && result["--title"] == nil {
        result["--title"] = arg
    } else if result["command"] == "config" && result["id"] == nil {
        result["id"] = arg
    } else if result["command"] == "config" && result["id"] != nil && result["value"] == nil {
        result["value"] = arg
    } else if result["command"] == "command" && result["id"] == nil {
        result["id"] = arg
    } else if result["command"] == "tag" {
        if result["id"] == nil {
            result["id"] = arg
        } else if result["tag"] == nil {
            result["tag"] = arg
        }
    } else if result["command"] == "untag" {
        if result["id"] == nil && result["tag"] == nil {
            if arg.allSatisfy({ $0.isNumber }) {
                result["id"] = arg
            } else {
                result["tag"] = arg
            }
        } else if result["id"] != nil && result["tag"] == nil {
            result["tag"] = arg
        } else if result["extra"] == nil {
            result["extra"] = arg
        }
    } else if result["command"] == "reminder" {
        parseReminderArg(arg, remainingArgs: remainingArgs, result: &result)
    } else {
        result["id"] = arg
    }
}

/// Removes and returns the next argument, or nil if none remain.
func takeValue(_ args: inout [String]) -> String? {
    if args.isEmpty {
        return nil
    }
    return args.removeFirst()
}

/// Appends a tag value to the accumulated --tag string, comma-separated.
func appendTagValue(_ value: String, to result: inout [String: String]) {
    if result["--tag"] == nil {
        result["--tag"] = value
    } else {
        result["--tag"] = result["--tag"]! + "," + value
    }
}

/// Handles the arguments following the `reminder` subcommand. A bare numeric id as the only
/// trailing argument deletes that reminder (id only, no text). Otherwise the first argument
/// is the text ("add", "delete", or anything else); "delete" followed by a numeric id sets
/// the id; any other text is appended to the running text.
func parseReminderArg(_ arg: String, remainingArgs: [String], result: inout [String: String]) {
    if result["text"] == nil {
        if arg.allSatisfy({ $0.isNumber }) && remainingArgs.isEmpty {
            // Bare numeric id as the only argument — treat as delete
            result["id"] = arg
        } else {
            // First arg after reminder is the subcommand / text
            result["text"] = arg
        }
    } else if result["text"] == "delete" && arg.allSatisfy({ $0.isNumber }) {
        // "delete" subcommand with a numeric ID
        result["id"] = arg
    } else {
        // Append to text for "add" subcommand
        result["text"] = result["text"]! + " " + arg
    }
}

// MARK: - Input Prompting

func prompt(_ message: String) -> String {
    print(message, terminator: "")
    let input = readLine() ?? ""
    return input
}

// MARK: - Config Command

func handleConfig(store: TaskStore, args: [String: String]) {
    if let key = args["id"] {
        if let value = args["value"] {
            let config = store.getConfig()
            let listKeys = config["lists"] as? [String] ?? []

            if let currentValue = config[key] as? [String] {
                // Current value is a list - toggle
                if currentValue.contains(value) {
                    var newList = currentValue
                    newList.removeAll(where: { $0 == value })
                    store.setConfig(key: key, value: newList)
                } else {
                    var newList = currentValue
                    newList.append(value)
                    store.setConfig(key: key, value: newList)
                }
            } else if listKeys.contains(key) {
                // Key is in the lists config but doesn't exist yet - create list
                store.setConfig(key: key, value: [value])
            } else {
                // Key doesn't exist or current value is not a list - set directly
                store.setConfig(key: key, value: value)
            }
        } else {
            print("Error: value is required for '\(key)'")
            exit(1)
        }
    } else {
        let config = store.getConfig()
        if config.isEmpty {
            print("No configuration set.")
        } else {
            let headers = ["Key", "Value"]
            let rows: [[String]] = config.sorted(by: { $0.key < $1.key }).map { key, value in
                let valueStr: String
                if let arr = value as? [String] {
                    valueStr = arr.joined(separator: ", ")
                } else if let int = value as? Int {
                    valueStr = "\(int)"
                } else if let bool = value as? Bool {
                    valueStr = "\(bool)"
                } else {
                    valueStr = "\(value)"
                }
                return [key, valueStr]
            }
            printAsciiTable(rows: rows, headers: headers)
        }
    }
}

// MARK: - Tags Command

func handleTags(store: TaskStore) {
    let tasks = store.list()
    var tagCounts: [String: Int] = [:]

    for task in tasks {
        for tag in task.tags {
            if let count = tagCounts[tag] {
                tagCounts[tag] = count + 1
            } else {
                tagCounts[tag] = 1
            }
        }
    }

    if tagCounts.isEmpty {
        print("No tags found.")
    } else {
        let headers = ["Tag", "Count"]
        let rows: [[String]] = tagCounts
            .sorted(by: { $0.key < $1.key })
            .map { [$0.key, "\($0.value)"] }
        printAsciiTable(rows: rows, headers: headers)
    }
}

// MARK: - View Command

func handleView(store: TaskStore, args: [String: String]) {
    guard let tagName = args["id"] else {
        print("Error: tag name is required")
        exit(1)
    }

    let tag = tagName.hasPrefix("#") ? tagName : "#" + tagName
    let viewTasks = store.list().filter { task in
        task.tags.contains(tag)
    }

    let capitalizedTag = tagName.capitalized
    let viewCount = viewTasks.count
    printHeader("\(capitalizedTag): (\(viewCount))")

    if viewTasks.isEmpty {
        print("  No tasks.")
    } else {
        let sortField = store.getSortField()
        let displayLimit = args["all"] == "true" ? 0 : store.getDisplayLimit()
        let tagDisplayLimit = args["all"] == "true" ? 0 : store.getTagDisplayLimit()
        let pinTags = store.getPinTags()
        let agentTags = store.getAgentTags()
        let width: Int? = args["--width"].flatMap { Int($0) }
        let viewOptions = TaskDisplayOptions(
            sortField: sortField,
            displayLimit: displayLimit,
            tagDisplayLimit: tagDisplayLimit,
            pinTags: pinTags,
            agentTags: agentTags,
            showDescription: false,
            width: width
        )
        displayTaskList(tasks: viewTasks, options: viewOptions)
    }
}

// MARK: - Add Task with Prompt

func addTaskWithPrompt(_ store: TaskStore, args: [String: String]) {
    let titleProvided = args["--title"] != nil
    let title = args["--title"] ?? prompt("Title: ")

    var tags: [String] = []
    if let tagStr = args["--tag"] {
        tags = store.parseTags(tagStr)
    }

    if titleProvided {
        let description = args["--description"] ?? ""
        let task = store.add(title: title, description: description, tags: tags)
        print("Added task #\(task.id): \(task.title)")
    } else {
        let description = prompt("Description: ")

        if tags.isEmpty {
            let tagInput = prompt("Tags (comma-separated, prefix with #): ")
            if !tagInput.isEmpty {
                tags = store.parseTags(tagInput)
            }
        }

        let task = store.add(title: title, description: description, tags: tags)
        print("Added task #\(task.id): \(task.title)")
    }
}

// MARK: - Reminder Command

func handleReminder(store: TaskStore, args: [String: String]) {
    // Check if the text starts with "delete " or is just "delete"
    if let text = args["text"] {
        if text == "delete" {
            // Delete by ID - get ID from args["id"]
            guard let idStr = args["id"], let id = Int(idStr) else {
                print("Error: reminder delete requires an ID")
                exit(1)
            }
            if store.deleteReminder(id: id) {
                print("Deleted reminder #\(id)")
            } else {
                print("Error: reminder #\(id) not found")
                exit(1)
            }
        } else if text.hasPrefix("add ") {
            // Add reminder with text
            let actualText = String(text.dropFirst(4)) // Remove "add "
            if actualText.isEmpty {
                print("Error: 'reminder add' requires text")
                exit(1)
            }
            let reminder = store.addReminder(text: actualText)
            print("Added reminder #\(reminder.id): \(actualText)")
        } else {
            // Treat as add with full text (no explicit add keyword)
            let reminder = store.addReminder(text: text)
            print("Added reminder #\(reminder.id): \(text)")
        }
    } else if let idStr = args["id"], let id = Int(idStr) {
        // No text, only ID - treat as delete
        if store.deleteReminder(id: id) {
            print("Deleted reminder #\(id)")
        } else {
            print("Error: reminder #\(id) not found")
            exit(1)
        }
    } else {
        print("Error: reminder command requires 'add' or 'delete' subcommand")
        exit(1)
    }
}

// MARK: - List Display Helpers

/// Applies the list-path visibility filters: backlog tasks are hidden unless showBacklog is
/// true, and completed tasks are hidden unless showCompleted is true.
func filterListTasks(tasks: [Task], backlogTags: [String], showBacklog: Bool, showCompleted: Bool) -> [Task] {
    tasks.filter { task in
        let hasBacklogTag = !backlogTags.isEmpty && task.tags.contains(where: { backlogTags.contains($0) })
        if hasBacklogTag && !showBacklog {
            return false
        }
        if task.completed && !showCompleted {
            return false
        }
        return true
    }
}

/// Counts and hidden-backlog total used for the list header.
struct ListHeaderCounts {
    let uncompleted: Int
    let completed: Int
    let hiddenBacklog: Int
}

/// Computes the counts and hidden-backlog total used for the list header. Counts are taken
/// from the set of tasks visible before the completed-filter step (backlog tasks included
/// when showBacklog is true), so they match what the header prints. The hidden backlog
/// total is what the header suffix (`b<count>`) displays; it is 0 when backlog tasks are
/// shown.
func computeListHeader(tasks: [Task], backlogTags: [String], showBacklog: Bool) -> ListHeaderCounts {
    let nonBacklogTasks = tasks.filter { task in
        if backlogTags.isEmpty {
            return true
        }
        let hasBacklogTag = task.tags.contains(where: { backlogTags.contains($0) })
        return !hasBacklogTag || showBacklog
    }
    return ListHeaderCounts(
        uncompleted: nonBacklogTasks.filter { !$0.completed }.count,
        completed: nonBacklogTasks.filter { $0.completed }.count,
        hiddenBacklog: tasks.count - nonBacklogTasks.count
    )
}

// MARK: - Main

let args = parseArguments()
let store = TaskStore(filePath: args["--file"] ?? "tasks.json")

// Get configured commands
let commands = store.getCommands()

if args["--help"] != nil {
    showHelp()
} else {
    let command = args["command"] ?? "list"
    switch command {
    case "init":
        store.initStore()
        addTasksGitattributesEntry(filePath: args["--file"])

    case "ready":
        guard let idStr = args["id"], let id = Int(idStr) else {
            print("Error: task ID is required")
            exit(1)
        }

        if store.readyTask(id: id) {
            print("Task #\(id) has been removed from the backlog")
        } else {
            print("Error: task #\(id) not found")
            exit(1)
        }

    case "pin":
        guard let idStr = args["id"], let id = Int(idStr) else {
            print("Error: task ID is required")
            exit(1)
        }

        if store.pinTask(id: id) {
            print("Task #\(id) toggled pin status")
        } else {
            print("Error: task #\(id) not found")
            exit(1)
        }

    case "tag":
        guard let idStr = args["id"], let id = Int(idStr) else {
            print("Error: task ID is required")
            exit(1)
        }
        guard let tag = args["tag"], !tag.isEmpty else {
            print("Error: tag is required")
            exit(1)
        }
        let normalizedTag = tag.hasPrefix("#") ? tag : "#" + tag
        if store.addTag(id: id, tag: tag) {
            print("Task #\(id) tagged \(normalizedTag)")
        } else {
            print("Error: task #\(id) not found")
            exit(1)
        }

    case "untag":
        if let extra = args["extra"] {
            print("Error: unexpected argument '\(extra)'")
            exit(1)
        }
        if let idStr = args["id"], !idStr.isEmpty {
            guard let id = Int(idStr) else {
                print("Error: task ID is required")
                exit(1)
            }
            guard let tag = args["tag"], !tag.isEmpty else {
                print("Error: tag is required")
                exit(1)
            }
            let normalizedTag = tag.hasPrefix("#") ? tag : "#" + tag
            if store.removeTag(id: id, tag: tag) {
                print("Task #\(id) untagged \(normalizedTag)")
            } else {
                print("Error: task #\(id) not found")
                exit(1)
            }
        } else {
            guard let tag = args["tag"], !tag.isEmpty else {
                print("Error: tag is required")
                exit(1)
            }
            let normalizedTag = tag.hasPrefix("#") ? tag : "#" + tag
            let affected = store.removeTagFromAll(tag: tag)
            if affected.isEmpty {
                print("No tasks have tag \(normalizedTag)")
            } else {
                let ids = affected.map { "#\($0)" }.joined(separator: ", ")
                let noun = affected.count == 1 ? "task" : "tasks"
                print("Removed \(normalizedTag) from \(affected.count) \(noun): \(ids)")
            }
        }

    case "progress":
        // Monitor task progress - block execution until all tasks complete
        let tag = args["id"]
        let monitor = ProgressMonitor()
        _ = monitor.monitorProgress(store: store, tag: tag)
        exit(0)

    case "ui":
        runTaskUI(store: store)

    case "view":
        handleView(store: store, args: args)

    case "tags":
        handleTags(store: store)

    case "list", "ls":
        if let idStr = args["id"], let id = Int(idStr) {
            // Show detailed info for a specific task
            if let task = store.getTask(id: id) {
                displayTaskDetail(task: task)
            } else {
                print("Error: task #\(id) not found")
                exit(1)
            }
        } else {
            let showDescription = args["--description"] != nil || args["-d"] != nil
            let tasks = store.list()
            let yellow = "\u{1b}[38;5;208m"
            let green = "\u{1b}[38;5;119m"
            let red = "\u{1b}[38;5;167m"
            let reset = "\u{1b}[0m"

            let showAll = args["all"] == "true"
            let sortField = store.getSortField()
            let displayLimit = showAll ? 0 : store.getDisplayLimit()
            let tagDisplayLimit = showAll ? 0 : store.getTagDisplayLimit()
            let pinTags = store.getPinTags()
            let backlogTags = store.getBacklogTags()
            let showBacklog = showAll ? true : store.getShowBacklog()
            let showCompleted = showAll ? true : store.getShowCompleted()

            // Header counts come from the set of tasks shown before the completed-filter step
            let header = computeListHeader(tasks: tasks, backlogTags: backlogTags, showBacklog: showBacklog)

            // Filter out backlog/completed tasks unless showAll/configs allow them
            let tasksToShow = filterListTasks(tasks: tasks, backlogTags: backlogTags, showBacklog: showBacklog, showCompleted: showCompleted)

            // Separate pinned tasks from the rest
            let pinnedTasks = tasksToShow.filter { task in
                !pinTags.isEmpty && task.tags.contains(where: { pinTags.contains($0) })
            }
            // Print header with pin count and backlog count
            let pinCount = pinnedTasks.count
            let headerTitle = "Tasks: (\(yellow)\(header.uncompleted)\(reset), \(green)\(header.completed)\(reset))"
            let backlogSuffix = header.hiddenBacklog > 0 ? " \(red)b\(header.hiddenBacklog)\(reset)" : ""
            if pinCount > 0 {
                printHeader(headerTitle + " \(red)*\(pinCount)\(reset)\(backlogSuffix)")
            } else {
                printHeader(headerTitle + backlogSuffix)
            }

            if tasksToShow.isEmpty {
                print("  No tasks.")
            } else {
                let agentTags = store.getAgentTags()
                let width: Int? = args["--width"].flatMap { Int($0) }
                let listOptions = TaskDisplayOptions(
                    sortField: sortField,
                    displayLimit: displayLimit,
                    tagDisplayLimit: tagDisplayLimit,
                    pinTags: pinTags,
                    agentTags: agentTags,
                    showDescription: showDescription,
                    width: width
                )
                displayTaskList(tasks: tasksToShow, options: listOptions)
            }

            let reminders = store.reminders()
            displayReminders(reminders: reminders)
        }

    case "track":
        let titleProvided = args["--title"] != nil
        let title = args["--title"] ?? prompt("Title: ")

        // Parse tags
        var tags: [String] = []
        if let tagStr = args["--tag"] {
            tags = store.parseTags(tagStr)
        }

        if titleProvided {
            let description = args["--description"] ?? ""
            let task = store.track(title: title, description: description, tags: tags)
            print("Tracked #\(task.id): \(task.title)")
        } else {
            let description = prompt("Description: ")
            let task = store.track(title: title, description: description, tags: tags)
            print("Tracked #\(task.id): \(task.title)")
        }

    case "add":
        addTaskWithPrompt(store, args: args)

    case "update":
        guard let idStr = args["id"], let id = Int(idStr) else {
            print("Error: task ID is required")
            exit(1)
        }
        let title = args["--title"]
        let description = args["--description"]

        // Parse tags
        var updateTags: [String]?
        if let tagStr = args["--tag"] {
            updateTags = store.parseTags(tagStr)
        }

        if title == nil && description == nil && updateTags == nil {
            if isInteractiveTTY() {
                guard let task = store.getTask(id: id) else {
                    print("Error: task #\(id) not found")
                    exit(1)
                }
                switch editTaskField(store: store, task: task) {
                case .saved:
                    print("Updated task #\(id)")
                case .noChanges:
                    print("No changes made")
                case .cancelled:
                    exit(0)
                case .error(let message):
                    print("Error: \(message)")
                    exit(1)
                }
                break
            }
            print("Error: at least one field (title, description, or tag) is required")
            exit(1)
        }

        if store.update(id: id, title: title, description: description, tags: updateTags) {
            print("Updated task #\(id)")
        } else {
            print("Error: task #\(id) not found")
            exit(1)
        }

    case "delete":
        guard let idStr = args["id"], let id = Int(idStr) else {
            print("Error: task ID is required")
            exit(1)
        }

        if store.delete(id: id) {
            print("Deleted task #\(id)")
        } else {
            print("Error: task #\(id) not found")
            exit(1)
        }

    case "done", "complete":
        if let idStr = args["id"] {
            guard let id = Int(idStr) else {
                print("Error: task ID is required")
                exit(1)
            }

            if store.done(id: id) {
                // Check if task is now completed or uncompleted
                let task = store.getTask(id: id)
                if task?.completed ?? false {
                    print("Completed task #\(id)")
                } else {
                    print("Uncompleted task #\(id)")
                }
            } else {
                print("Error: task #\(id) not found")
                exit(1)
            }
            break
        }

        switch selectTaskToComplete(store: store) {
        case .selected(let task):
            if store.done(id: task.id) {
                print("Completed task #\(task.id)")
            } else {
                print("Error: task #\(task.id) not found")
                exit(1)
            }
        case .cancelled:
            exit(0)
        case .noTasks:
            exit(0)
        case .notTTY:
            print("Error: interactive selection requires a terminal")
            exit(1)
        }

    case "stats":
        handleStats(store: store)

    case "config":
        handleConfig(store: store, args: args)

    case "reminder":
        handleReminder(store: store, args: args)

    case "doctor":
        let doctorFilePath = args["--file"] ?? "tasks.json"
        if !FileManager.default.fileExists(atPath: doctorFilePath) {
            print("❌ File not found: \(doctorFilePath)")
            exit(1)
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: doctorFilePath))
            let parsed = try JSONSerialization.jsonObject(with: data, options: [])

            if let obj = parsed as? [String: Any] {
                print("✅ Valid JSON")

                if let tasks = obj["tasks"] as? [[String: Any]] {
                    print("✅ Tasks array: \(tasks.count) task(s)")
                } else if let tasks = obj["tasks"] {
                    print("⚠️ 'tasks' exists but is not an array: \(type(of: tasks))")
                } else {
                    print("⚠️ Missing 'tasks' field")
                }

                if let config = obj["config"] as? [String: Any] {
                    print("✅ Config object found")

                    if let sort = config["sort"] as? String {
                        print("✅ sort: \(sort)")
                    } else if config["sort"] != nil {
                        print("⚠️ 'sort' is not a string: \(type(of: config["sort"]!))")
                    } else {
                        print("⚠️ Missing 'sort' config")
                    }

                    // Validate pinTags and backlogTags are arrays
                    for key in ["pinTags", "backlogTags"] {
                        if let value = config[key] {
                            if let tags = value as? [String] {
                                print("✅ \(key): \(tags.count) tag(s)")
                            } else {
                                print("⚠️ '\(key)' is not an array: \(type(of: value))")
                            }
                        }
                    }
                } else if let config = obj["config"] {
                    print("⚠️ 'config' exists but is not an object: \(type(of: config))")
                } else {
                    print("⚠️ Missing 'config' field")
                }
            } else {
                print("⚠️ JSON is not an object")
            }
        } catch {
            print("❌ Invalid JSON: \(error)")
            exit(1)
        }

    case "work":
        let workId = parseWorkId(args: args)
        if workId == nil {
            exit(1)
        }

        if let task = store.getTask(id: workId!) {
            let branchName = getBranchName(task: task, id: workId!)

            if !isGitRepository() {
                print("git has not yet been initialized in the project. Please run `git init`.")
                exit(1)
            }

            do {
                if try doesBranchExist(branchName) {
                    try checkoutBranch(branchName)
                    print("Checked out existing branch \(branchName)")
                } else {
                    try createAndCheckoutBranch(branchName)
                    print("Created and checked out branch \(branchName)")
                }
            } catch GitError.invalidBranchName(let name) {
                print("Error: invalid branch name '\(name)'")
                exit(1)
            } catch GitError.checkoutFailed(let name, let msg) {
                print("Error: failed to checkout branch '\(name)': \(msg)")
                exit(1)
            } catch GitError.createBranchFailed(let name, let msg) {
                print("Error: failed to create branch '\(name)': \(msg)")
                exit(1)
            } catch {
                print("Error: \(error)")
                exit(1)
            }
        } else {
            print("Error: task #\(workId!) not found")
            exit(1)
        }

    case "merge":
        let mergeId = parseWorkId(args: args)
        if mergeId == nil {
            exit(1)
        }

        if let task = store.getTask(id: mergeId!) {
            let branchName = getBranchName(task: task, id: mergeId!)

            if !isGitRepository() {
                print("git has not yet been initialized in the project. Please run `git init`.")
                exit(1)
            }

            do {
                if try doesBranchExist(branchName) {
                    try mergeBranch(branchName)
                    print("Merged branch \(branchName)")
                    _ = store.done(id: mergeId!)
                    print("Completed task #\(mergeId!)")
                } else {
                    print("Error: branch \(branchName) does not exist")
                    exit(1)
                }
            } catch GitError.invalidBranchName(let name) {
                print("Error: invalid branch name '\(name)'")
                exit(1)
            } catch GitError.mergeFailed(let name, let msg) {
                print("Error: failed to merge branch '\(name)': \(msg)")
                exit(1)
            } catch {
                print("Error: \(error)")
                exit(1)
            }
        } else {
            print("Error: task #\(mergeId!) not found")
            exit(1)
        }

    case "scan":
        handleScan(args: args)

    default:
        if let id = Int(command) {
            if let task = store.getTask(id: id) {
                displayTaskDetail(task: task)
            } else {
                print("Error: task #\(id) not found")
                exit(1)
            }
        } else if commands.contains(command) {
            addTaskWithPrompt(store, args: args)
            let allTasks = store.list()
            let maxId = allTasks.map { $0.id }.max()!
            let task = allTasks.first { $0.id == maxId }!
            let tagToApply = "#" + command
            let updatedTags = task.tags + [tagToApply]
            _ = store.update(id: task.id, title: task.title, description: task.description, tags: updatedTags)
        } else {
            print("Error: unknown command '\(command)'")
            exit(1)
        }
    }
}

// MARK: - Work Command Helpers

func parseWorkId(args: [String: String]) -> Int? {
    guard let idStr = args["id"] else {
        print("Error: task ID is required")
        return nil
    }
    guard let id = Int(idStr) else {
        print("Error: invalid task ID '\(idStr)'")
        return nil
    }
    return id
}

func getBranchName(task: Task, id: Int) -> String {
    let firstTag = task.tags.isEmpty ? "task" : task.tags[0]
    // Strip the # prefix from the tag for branch name
    let cleanTag = firstTag.hasPrefix("#") ? String(firstTag.dropFirst()) : firstTag
    return "\(cleanTag)/\(id)"
}
