import Foundation

struct TodoItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let isDone: Bool
    let dueDate: Date?
    let priority: Priority?
    let assigneeNames: [String]
    let status: String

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
    static let completionPropertyName = "notionCompletionPropertyName"
    static let completionPropertyType = "notionCompletionPropertyType"
    static let doneStatusValue = "notionDoneStatusValue"
    static let dueDateProperty = "notionDueDateProperty"
    static let priorityProperty = "notionPriorityProperty"
    static let assigneePropertyName = "notionAssigneePropertyName"
    static let myName = "notionMyName"
}

enum CompletionPropertyType: String, CaseIterable {
    case checkbox = "checkbox"
    case status = "status"

    var displayName: String {
        switch self {
        case .checkbox: return "Checkbox"
        case .status: return "Status"
        }
    }
}
