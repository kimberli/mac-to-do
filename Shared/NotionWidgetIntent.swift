import AppIntents
import WidgetKit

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
