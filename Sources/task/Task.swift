import Foundation

// MARK: - Task Model

struct Task {
    let id: Int
    var title: String
    var description: String
    var completed: Bool
    var createdDate: Double
    var completedDate: Double?
    var updatedDate: Double?
    var tags: [String]

    init(id: Int, title: String, description: String, tags: [String] = []) {
        self.id = id
        self.title = title
        self.description = description
        self.completed = false
        self.createdDate = Date().timeIntervalSince1970
        self.tags = tags
    }

    func createdDateFormatted() -> String {
        let date = Date(timeIntervalSince1970: createdDate)
        return sharedDateFormatter(format: "yyyy-MM-dd HH:mm:ss").string(from: date)
    }
}

// MARK: - Reminder Model

struct Reminder {
    let id: Int
    let text: String
}
