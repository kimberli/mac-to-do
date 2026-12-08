import WidgetKit
import SwiftUI

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> TodoEntry {
        TodoEntry(date: .now, widgetData: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (TodoEntry) -> Void) {
        let cached = NotionAPI.loadCached()
        completion(TodoEntry(date: .now, widgetData: cached.items.isEmpty ? .placeholder : cached))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodoEntry>) -> Void) {
        // Widget reads from cache only — the main app owns all Notion syncing.
        // After each sync the main app calls WidgetCenter.reloadAllTimelines().
        let data = NotionAPI.loadCached()
        let entry = TodoEntry(date: .now, widgetData: data)
        // Ask to be refreshed after 30 minutes; main app triggers earlier reloads on sync.
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: .now)!
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }
}

struct TodoEntry: TimelineEntry {
    let date: Date
    let widgetData: WidgetData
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

    var pendingItems: [TodoItem] {
        entry.widgetData.items.filter { !$0.isDone }.prefix(3).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                    .font(.caption)
                Text(entry.widgetData.databaseName)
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

    var pendingItems: [TodoItem] {
        entry.widgetData.items.filter { !$0.isDone }.prefix(4).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                Text(entry.widgetData.databaseName)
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

    var pendingItems: [TodoItem] {
        entry.widgetData.items.filter { !$0.isDone }.prefix(8).map { $0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                Text(entry.widgetData.databaseName)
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
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            TodoWidgetEntryView(entry: entry)
                .containerBackground(for: .widget) { Color(nsColor: .windowBackgroundColor) }
        }
        .configurationDisplayName("Notion To-Do")
        .description("Shows your pending tasks from Notion.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
