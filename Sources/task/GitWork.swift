import Foundation

// MARK: - Git Errors

enum GitError: Error {
    case invalidBranchName(String)
    case branchNotFound(String)
    case checkoutFailed(String, String)
    case createBranchFailed(String, String)
    case mergeFailed(String, String)
    case notGitRepository
}

// MARK: - Branch Name Validation

/// Validates a git branch name against a safe pattern:
/// - Must start with alphanumeric, dash, underscore, or slash
/// - May contain alphanumeric, dash, underscore, slash, dot
/// - No spaces or shell metacharacters
/// - Case-sensitive
func isValidBranchName(_ name: String) -> Bool {
    guard !name.isEmpty else { return false }
    // Validate against safe pattern
    let pattern = "^[a-zA-Z0-9._/-]+$"
    do {
        let regex = try NSRegularExpression(pattern: pattern, options: [])
        let range = NSRange(location: 0, length: name.utf16.count)
        return regex.firstMatch(in: name, options: [], range: range) != nil
    } catch {
        return false
    }
}

// MARK: - Git Operations

/// Checks if the current directory is a git repository by looking for the .git directory
func isGitRepository() -> Bool {
    let gitDir = FileManager.default.currentDirectoryPath + "/.git"
    return FileManager.default.fileExists(atPath: gitDir)
}

/// Checks if a git branch exists
func doesBranchExist(_ branchName: String) throws -> Bool {
    guard isValidBranchName(branchName) else {
        throw GitError.invalidBranchName(branchName)
    }

    let process = Process()
    process.launchPath = "/usr/bin/git"
    process.arguments = ["rev-parse", "--verify", "refs/heads/\(branchName)"]
    process.currentDirectoryPath = FileManager.default.currentDirectoryPath
    process.launch()
    process.waitUntilExit()
    return process.terminationStatus == 0
}

/// Checks out an existing git branch
func checkoutBranch(_ branchName: String) throws {
    guard isValidBranchName(branchName) else {
        throw GitError.invalidBranchName(branchName)
    }

    let process = Process()
    process.launchPath = "/usr/bin/git"
    process.arguments = ["checkout", branchName]
    process.currentDirectoryPath = FileManager.default.currentDirectoryPath
    let pipe = Pipe()
    process.standardError = pipe
    process.launch()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        let message = String(data: output, encoding: .utf8) ?? "unknown error"
        throw GitError.checkoutFailed(branchName, message)
    }
}

/// Creates and checks out a new git branch
func createAndCheckoutBranch(_ branchName: String) throws {
    guard isValidBranchName(branchName) else {
        throw GitError.invalidBranchName(branchName)
    }

    let process = Process()
    process.launchPath = "/usr/bin/git"
    process.arguments = ["checkout", "-b", branchName]
    process.currentDirectoryPath = FileManager.default.currentDirectoryPath
    let pipe = Pipe()
    process.standardError = pipe
    process.launch()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        let message = String(data: output, encoding: .utf8) ?? "unknown error"
        throw GitError.createBranchFailed(branchName, message)
    }
}

/// Merges a branch into the current branch
func mergeBranch(_ branchName: String) throws {
    guard isValidBranchName(branchName) else {
        throw GitError.invalidBranchName(branchName)
    }

    let process = Process()
    process.launchPath = "/usr/bin/git"
    process.arguments = ["merge", branchName]
    process.currentDirectoryPath = FileManager.default.currentDirectoryPath
    let pipe = Pipe()
    process.standardError = pipe
    process.launch()
    process.waitUntilExit()

    if process.terminationStatus != 0 {
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        let message = String(data: output, encoding: .utf8) ?? "unknown error"
        throw GitError.mergeFailed(branchName, message)
    }
}

/// Adds tasks.json to .gitattributes with the -diff attribute to prevent it from
/// showing changes in diff output
func addTasksGitattributesEntry(filePath: String? = nil) {
    let actualPath = filePath ?? "tasks.json"
    let gitattributesPath = FileManager.default.currentDirectoryPath + "/.gitattributes"
    let entry = "\(actualPath) -diff\n"

    // Check if .gitattributes exists
    if FileManager.default.fileExists(atPath: gitattributesPath) {
        // Read existing content
        if let content = try? String(contentsOfFile: gitattributesPath, encoding: .utf8) {
            // Check if entry already exists
            if content.contains(actualPath) {
                return
            }
            // Append entry
            if let file = try? FileHandle(forWritingTo: URL(fileURLWithPath: gitattributesPath)) {
                _ = try? file.seekToEnd()
                if let data = entry.data(using: .utf8) {
                    file.write(data)
                }
                try? file.close()
            }
        }
    } else {
        // Create .gitattributes with the entry
        try? entry.write(toFile: gitattributesPath, atomically: true, encoding: .utf8)
    }
}
