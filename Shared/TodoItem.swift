import Foundation

struct TodoItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let isDone: Bool
    let dueDate: Date?
    let priority: Priority?

    enum Priority: String, Codable {
        case low = "Low"
        case medium = "Medium"
        case high = "High"
    }
}

struct WidgetData: Codable {
    let items: [TodoItem]
    let lastUpdated: Date
    let databaseName: String

    static let empty = WidgetData(items: [], lastUpdated: .distantPast, databaseName: "")
}

extension UserDefaults {
    static let shared = UserDefaults(suiteName: AppGroup.id)!
}

enum AppGroup {
    static let id = "group.com.kimberli.NotionTodo"
}

enum StorageKey {
    static let widgetData = "widgetData"
    static let notionAPIKey = "notionAPIKey"
    static let databaseID = "notionDatabaseID"
    static let titleProperty = "notionTitleProperty"
    static let checkboxProperty = "notionCheckboxProperty"
    static let dueDateProperty = "notionDueDateProperty"
    static let priorityProperty = "notionPriorityProperty"
}
