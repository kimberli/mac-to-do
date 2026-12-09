import SwiftUI
import WidgetKit

struct ContentView: View {
    @AppStorage(StorageKey.notionAPIKey, store: .shared) private var apiKey = ""
    @AppStorage(StorageKey.databaseID, store: .shared) private var databaseID = ""
    @AppStorage(StorageKey.titleProperty, store: .shared) private var titleProperty = "Task name"
    @AppStorage(StorageKey.completionPropertyName, store: .shared) private var completionPropertyName = "Status"
    @AppStorage(StorageKey.completionPropertyType, store: .shared) private var completionPropertyTypeRaw = CompletionPropertyType.status.rawValue
    @AppStorage(StorageKey.doneStatusValue, store: .shared) private var doneStatusValue = "Done"
    @AppStorage(StorageKey.dueDateProperty, store: .shared) private var dueDateProperty = "Due date"
    @AppStorage(StorageKey.priorityProperty, store: .shared) private var priorityProperty = "Priority"
    @AppStorage(StorageKey.assigneePropertyName, store: .shared) private var assigneePropertyName = "Assignee"
    @AppStorage(StorageKey.myName, store: .shared) private var myName = ""

    private var completionPropertyType: CompletionPropertyType {
        CompletionPropertyType(rawValue: completionPropertyTypeRaw) ?? .status
    }

    @State private var syncStatus: SyncStatus = .idle
    @State private var previewItems: [TodoItem] = []
    @State private var databaseName = ""
    @State private var debugInfo = ""

    enum SyncStatus: Equatable {
        case idle, syncing, success(Int), error(String)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.blue)
                    .font(.title2)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Notion To-Do Widget")
                        .font(.headline)
                    Text(databaseName.isEmpty ? "Connect your Notion database" : databaseName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                syncButton
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(.bar)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    credentialsSection
                    propertyMappingSection
                    debugSection
                    if !previewItems.isEmpty {
                        previewSection
                    }
                }
                .padding(20)
            }
        }
        .onAppear { loadPreview() }
    }

    // MARK: - Sections

    var credentialsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label("Notion Connection", systemImage: "key.fill")
                    .font(.subheadline.weight(.semibold))

                LabeledField("API Key", placeholder: "secret_...", text: $apiKey, isSecure: true)
                    .help("Create an integration at notion.so/my-integrations and copy the secret.")

                LabeledField("Database ID", placeholder: "32-character hex ID", text: $databaseID)
                    .help("Copy from your Notion database URL: notion.so/username/[THIS-PART]?v=...")

                if case .error(let msg) = syncStatus {
                    Label(msg, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
    }

    var propertyMappingSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label("Property Mapping", systemImage: "list.bullet")
                    .font(.subheadline.weight(.semibold))

                Text("Match these to your Notion database column names (case-sensitive).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledField("Title property", placeholder: "Task name", text: $titleProperty)
                        LabeledField("Completion property", placeholder: "Status", text: $completionPropertyName)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Completion type")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("", selection: $completionPropertyTypeRaw) {
                                ForEach(CompletionPropertyType.allCases, id: \.rawValue) { type in
                                    Text(type.displayName).tag(type.rawValue)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        if completionPropertyType == .status {
                            LabeledField("Done status value", placeholder: "Done", text: $doneStatusValue)
                                .help("The status name that marks a task as complete.")
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledField("Due date (optional)", placeholder: "Due date", text: $dueDateProperty)
                        LabeledField("Priority (optional)", placeholder: "Priority", text: $priorityProperty)
                        LabeledField("Assignee (optional)", placeholder: "Assignee", text: $assigneePropertyName)
                        LabeledField("My name in Notion", placeholder: "e.g. Kim", text: $myName)
                            .help("Leave blank to show all tasks. Enter your name exactly as it appears in Notion to show only tasks assigned to you.")
                    }
                }
            }
        }
    }

    var debugSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                Label("Cache diagnostics", systemImage: "ladybug")
                    .font(.subheadline.weight(.semibold))
                Text(debugInfo.isEmpty ? "Sync to see cache info" : debugInfo)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    var previewSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Preview (incomplete tasks)", systemImage: "eye")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(previewItems.count) items")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Divider()

                ForEach(previewItems.prefix(10)) { item in
                    HStack(spacing: 8) {
                        Image(systemName: "circle")
                            .foregroundStyle(.tertiary)
                            .font(.caption)
                        Text(item.title)
                            .lineLimit(1)
                        Spacer()
                        if let due = item.dueDate {
                            Text(due, style: .date)
                                .font(.caption2)
                                .foregroundStyle(due < .now ? .red : .secondary)
                        }
                        if let p = item.priority {
                            Text(p.rawValue)
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(priorityColor(p).opacity(0.15))
                                .foregroundStyle(priorityColor(p))
                                .clipShape(.capsule)
                        }
                    }
                }
            }
        }
    }

    var syncButton: some View {
        Button(action: syncNow) {
            switch syncStatus {
            case .syncing:
                ProgressView().controlSize(.small)
            case .success(let count):
                Label("\(count) synced", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            default:
                Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .disabled(syncStatus == .syncing || apiKey.isEmpty || databaseID.isEmpty)
        .buttonStyle(.bordered)
    }

    // MARK: - Actions

    func syncNow() {
        guard let config = NotionAPI.Config.fromUserDefaults() else { return }
        syncStatus = .syncing
        Task {
            do {
                async let items = NotionAPI.shared.fetchTodos(config: config)
                async let name = NotionAPI.shared.fetchDatabaseName(config: config)
                let fetched = try await items
                let dbName = try await name
                let widgetData = WidgetData(items: fetched, lastUpdated: .now, databaseName: dbName)
                NotionAPI.saveCache(widgetData)
                let udSize = UserDefaults.shared.data(forKey: StorageKey.widgetData)?.count ?? 0
                let fileSize = NotionAPI.cacheFileURL.flatMap { FileManager.default.contents(atPath: $0.path)?.count } ?? 0
                await MainActor.run {
                    previewItems = fetched.filter { !$0.isDone }
                    databaseName = dbName
                    syncStatus = .success(fetched.count)
                    debugInfo = """
                        Container: \(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)?.path ?? "NIL")
                        File bytes: \(fileSize)   UD bytes: \(udSize)
                        Items written: \(fetched.count)
                        """
                    WidgetCenter.shared.reloadAllTimelines()
                }
                try? await Task.sleep(for: .seconds(3))
                await MainActor.run { syncStatus = .idle }
            } catch {
                await MainActor.run {
                    syncStatus = .error(error.localizedDescription)
                }
            }
        }
    }

    func loadPreview() {
        let cached = NotionAPI.loadCached()
        previewItems = cached.items.filter { !$0.isDone }
        databaseName = cached.databaseName
    }

    func priorityColor(_ p: TodoItem.Priority) -> Color {
        switch p {
        case .high: return .red
        case .medium: return .orange
        case .low: return .blue
        }
    }
}

// MARK: - Helpers

struct LabeledField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var isSecure = false

    init(_ label: String, placeholder: String, text: Binding<String>, isSecure: Bool = false) {
        self.label = label
        self.placeholder = placeholder
        self._text = text
        self.isSecure = isSecure
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            if isSecure {
                SecureField(placeholder, text: $text)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
            } else {
                TextField(placeholder, text: $text)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }
}
