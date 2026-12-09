import WidgetKit
import SwiftUI
import AppIntents

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TodoEntry {
        TodoEntry(date: .now, widgetData: .placeholder, isLoading: false, displayName: "")
    }

    func snapshot(for configuration: NotionWidgetConfig, in context: Context) async -> TodoEntry {
        guard !configuration.apiKey.isEmpty else {
            return TodoEntry(date: .now, widgetData: .placeholder, isLoading: false, displayName: configuration.displayName)
        }
        let data = (try? await fetchData(config: configuration)) ?? .empty
        return TodoEntry(date: .now, widgetData: data, isLoading: false, displayName: configuration.displayName)
    }

    func timeline(for configuration: NotionWidgetConfig, in context: Context) async -> Timeline<TodoEntry> {
        guard !configuration.apiKey.isEmpty, !configuration.databaseID.isEmpty else {
            let entry = TodoEntry(date: .now, widgetData: .empty, isLoading: false, displayName: configuration.displayName)
            return Timeline(entries: [entry], policy: .after(Calendar.current.date(byAdding: .minute, value: 30, to: .now)!))
        }

        let data = (try? await fetchData(config: configuration)) ?? .empty
        let entry = TodoEntry(date: .now, widgetData: data, isLoading: false, displayName: configuration.displayName)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
        return Timeline(entries: [entry], policy: .after(next))
    }

    private func fetchData(config: NotionWidgetConfig) async throws -> WidgetData {
        let notionConfig = config.notionConfig()
        async let items = NotionAPI.shared.fetchTodos(config: notionConfig)
        async let name = NotionAPI.shared.fetchDatabaseName(config: notionConfig)
        return WidgetData(items: try await items, lastUpdated: .now, databaseName: try await name)
    }
}

struct TodoEntry: TimelineEntry {
    let date: Date
    let widgetData: WidgetData
    let isLoading: Bool
    let displayName: String

    var headerTitle: String {
        displayName.isEmpty ? widgetData.databaseName : displayName
    }
}

extension WidgetData {
    static let placeholder = WidgetData(
        items: [
            TodoItem(id: "1", title: "Review pull requests", isDone: false, dueDate: nil, priority: .high, assigneeNames: []),
            TodoItem(id: "2", title: "Update documentation", isDone: false, dueDate: nil, priority: .medium, assigneeNames: []),
            TodoItem(id: "3", title: "Write unit tests", isDone: false, dueDate: nil, priority: .low, assigneeNames: []),
        ],
        lastUpdated: .now,
        databaseName: "Tasks"
    )
}

// MARK: - Sorting

private func sortedPending(_ items: [TodoItem], limit: Int) -> [TodoItem] {
    items
        .filter { !$0.isDone }
        .sorted { a, b in
            switch (a.dueDate, b.dueDate) {
            case (let da?, let db?) where da != db: return da < db
            case (nil, _?): return false
            case (_?, nil): return true
            default: return priorityRank(a.priority) < priorityRank(b.priority)
            }
        }
        .prefix(limit)
        .map { $0 }
}

private func priorityRank(_ p: TodoItem.Priority?) -> Int {
    switch p { case .high: return 0; case .medium: return 1; case .low: return 2; case nil: return 3 }
}

// MARK: - Widget Views

struct TodoWidgetEntryView: View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(entry: entry)
        case .systemMedium:
            MediumWidgetView(entry: entry)
        case .systemLarge:
            LargeWidgetView(entry: entry)
        default:
            MediumWidgetView(entry: entry)
        }
    }
}

struct SmallWidgetView: View {
    let entry: TodoEntry
    var pendingItems: [TodoItem] { sortedPending(entry.widgetData.items, limit: 3) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                    .font(.caption)
                Text(entry.headerTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Divider()

            if pendingItems.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                            .font(.title2)
                        Text("All done!")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(pendingItems) { item in
                    TodoRowSmall(item: item)
                }
                Spacer()
            }
        }
        .padding(10)
    }
}

struct MediumWidgetView: View {
    let entry: TodoEntry
    var pendingItems: [TodoItem] { sortedPending(entry.widgetData.items, limit: 4) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                Text(entry.headerTitle)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Text(entry.date, style: .time)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Divider()

            if pendingItems.isEmpty {
                HStack {
                    Spacer()
                    Label("All caught up!", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.subheadline)
                    Spacer()
                }
                .frame(maxHeight: .infinity)
            } else {
                ForEach(pendingItems) { item in
                    TodoRowMedium(item: item)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
    }
}

struct LargeWidgetView: View {
    let entry: TodoEntry
    var pendingItems: [TodoItem] { sortedPending(entry.widgetData.items, limit: 8) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                Text(entry.headerTitle)
                    .font(.headline)
                Spacer()
                Text(entry.date, style: .time)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Divider()

            if pendingItems.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Label("All caught up!", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(pendingItems) { item in
                    TodoRowMedium(item: item)
                        .padding(.vertical, 1)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
    }
}

// MARK: - Row Components

struct TodoRowSmall: View {
    let item: TodoItem

    var body: some View {
        HStack(spacing: 5) {
            PriorityDot(priority: item.priority)
            Text(item.title)
                .font(.caption)
                .lineLimit(1)
                .foregroundStyle(.primary)
        }
    }
}

struct TodoRowMedium: View {
    let item: TodoItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "circle")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Text(item.title)
                .font(.subheadline)
                .lineLimit(1)
            Spacer()
            if let due = item.dueDate {
                DueDateBadge(date: due)
            }
            PriorityDot(priority: item.priority)
        }
    }
}

struct PriorityDot: View {
    let priority: TodoItem.Priority?

    var color: Color {
        switch priority {
        case .high: return .red
        case .medium: return .orange
        case .low: return .blue
        case nil: return .clear
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
    }
}

struct DueDateBadge: View {
    let date: Date

    var isOverdue: Bool { date < .now }

    var body: some View {
        Text(date, style: .date)
            .font(.caption2)
            .foregroundStyle(isOverdue ? .red : .secondary)
    }
}

// MARK: - Widget Definition

struct NotionTodoWidget: Widget {
    let kind: String = "NotionTodoWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: NotionWidgetConfig.self, provider: Provider()) { entry in
            TodoWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        }
        .configurationDisplayName("Notion To-Do")
        .description("Shows your pending tasks from Notion.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
