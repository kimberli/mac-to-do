import AppIntents
import WidgetKit

struct StoredWidgetConfig: Codable {
    let apiKey: String
    let databaseID: String
    let statusPropertyName: String
    let completionPropertyType: String
    let doneStatusValue: String
    let statusOptions: [String]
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
              let stored = try? JSONDecoder().decode(StoredWidgetConfig.self, from: data),
              !stored.statusOptions.isEmpty else { return .result() }

        let options = stored.statusOptions
        let nextStatus: String
        if let idx = options.firstIndex(of: currentStatus) {
            nextStatus = options[(idx + 1) % options.count]
        } else {
            nextStatus = options[0]
        }

        let config = NotionAPI.Config(
            apiKey: stored.apiKey,
            databaseID: stored.databaseID,
            titleProperty: "Task name",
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
