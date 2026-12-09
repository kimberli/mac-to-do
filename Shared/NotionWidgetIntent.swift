import AppIntents
import WidgetKit

struct StoredWidgetConfig: Codable {
    let apiKey: String
    let databaseID: String
    let statusPropertyName: String
    let completionPropertyType: String
    let doneStatusValue: String
    let statusOptions: [String]
    let dueDatePropertyName: String
}

struct IncrementDueDateIntent: AppIntent {
    static let title: LocalizedStringResource = "Increment due date"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task ID") var taskID: String
    @Parameter(title: "Current due date") var currentDueDate: Double

    init() { taskID = ""; currentDueDate = 0 }
    init(taskID: String, currentDueDate: Date) {
        self.taskID = taskID
        self.currentDueDate = currentDueDate.timeIntervalSince1970
    }

    func perform() async throws -> some IntentResult {
        guard let data = UserDefaults.standard.data(forKey: "storedWidgetConfig"),
              let stored = try? JSONDecoder().decode(StoredWidgetConfig.self, from: data),
              !stored.dueDatePropertyName.isEmpty else { return .result() }

        let current = Date(timeIntervalSince1970: currentDueDate)
        let newDate = Calendar.current.date(byAdding: .day, value: 1, to: current) ?? current

        let config = NotionAPI.Config(
            apiKey: stored.apiKey, databaseID: stored.databaseID, titleProperty: "Task name",
            completionPropertyName: stored.statusPropertyName,
            completionPropertyType: CompletionPropertyType(rawValue: stored.completionPropertyType) ?? .status,
            doneStatusValue: stored.doneStatusValue,
            dueDateProperty: stored.dueDatePropertyName.isEmpty ? nil : stored.dueDatePropertyName,
            priorityProperty: nil, assigneePropertyName: nil, myName: nil
        )
        try? await NotionAPI.shared.updateDueDate(pageID: taskID, newDate: newDate, config: config)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct MarkDoneIntent: AppIntent {
    static let title: LocalizedStringResource = "Mark task done"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task ID") var taskID: String

    init() { taskID = "" }
    init(taskID: String) { self.taskID = taskID }

    func perform() async throws -> some IntentResult {
        guard let data = UserDefaults.standard.data(forKey: "storedWidgetConfig"),
              let stored = try? JSONDecoder().decode(StoredWidgetConfig.self, from: data) else { return .result() }
        let config = NotionAPI.Config(
            apiKey: stored.apiKey, databaseID: stored.databaseID, titleProperty: "Task name",
            completionPropertyName: stored.statusPropertyName,
            completionPropertyType: CompletionPropertyType(rawValue: stored.completionPropertyType) ?? .status,
            doneStatusValue: stored.doneStatusValue,
            dueDateProperty: nil, priorityProperty: nil, assigneePropertyName: nil, myName: nil
        )
        try? await NotionAPI.shared.updateTaskStatus(pageID: taskID, newStatus: stored.doneStatusValue, config: config)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct CycleStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Cycle task status"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Task ID") var taskID: String
    @Parameter(title: "Current status") var currentStatus: String

    init() { taskID = ""; currentStatus = "" }
    init(taskID: String, currentStatus: String) {
        self.taskID = taskID
        self.currentStatus = currentStatus
    }

    func perform() async throws -> some IntentResult {
        guard let data = UserDefaults.standard.data(forKey: "storedWidgetConfig"),
              let stored = try? JSONDecoder().decode(StoredWidgetConfig.self, from: data) else { return .result() }

        // Exclude Done from the cycle — the checkbox handles that
        let options = stored.statusOptions.filter { $0 != stored.doneStatusValue }
        guard !options.isEmpty else { return .result() }

        let nextStatus: String
        if let idx = options.firstIndex(of: currentStatus) {
            nextStatus = options[(idx + 1) % options.count]
        } else {
            nextStatus = options[0]
        }

        let config = NotionAPI.Config(
            apiKey: stored.apiKey, databaseID: stored.databaseID, titleProperty: "Task name",
            completionPropertyName: stored.statusPropertyName,
            completionPropertyType: CompletionPropertyType(rawValue: stored.completionPropertyType) ?? .status,
            doneStatusValue: stored.doneStatusValue,
            dueDateProperty: nil, priorityProperty: nil, assigneePropertyName: nil, myName: nil
        )
        try? await NotionAPI.shared.updateTaskStatus(pageID: taskID, newStatus: nextStatus, config: config)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

struct NotionWidgetConfig: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Notion To-Do"
    static let description = IntentDescription("Connect to your Notion database")

    @Parameter(title: "API Key", description: "Your Notion integration API key (secret_...)")
    var apiKey: String

    @Parameter(title: "Database ID", description: "ID from your Notion database URL")
    var databaseID: String

    @Parameter(title: "Title property", default: "Task name")
    var titleProperty: String

    @Parameter(title: "Status property", default: "Status")
    var statusProperty: String

    @Parameter(title: "Done status value", default: "Done")
    var doneStatusValue: String

    @Parameter(title: "My name in Notion", description: "Leave blank to show all tasks; enter your name to filter by assignee", default: "")
    var myName: String

    @Parameter(title: "Widget title", description: "Override the header label; leave blank to use the Notion database name", default: "")
    var displayName: String

    func notionConfig() -> NotionAPI.Config {
        NotionAPI.Config(
            apiKey: apiKey,
            databaseID: databaseID,
            titleProperty: titleProperty.isEmpty ? "Task name" : titleProperty,
            completionPropertyName: statusProperty.isEmpty ? "Status" : statusProperty,
            completionPropertyType: .status,
            doneStatusValue: doneStatusValue.isEmpty ? "Done" : doneStatusValue,
            dueDateProperty: "Due date",
            priorityProperty: "Priority",
            assigneePropertyName: "Assignee",
            myName: myName.isEmpty ? nil : myName
        )
    }
}
