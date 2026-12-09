import Foundation

actor NotionAPI {
    static let shared = NotionAPI()
    private let session: URLSession
    private let notionVersion = "2022-06-28"
    private let baseURL = "https://api.notion.com/v1"

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        self.session = URLSession(configuration: config)
    }

    struct Config {
        let apiKey: String
        let databaseID: String
        let titleProperty: String
        let completionPropertyName: String
        let completionPropertyType: CompletionPropertyType
        let doneStatusValue: String
        let dueDateProperty: String?
        let priorityProperty: String?
        let assigneePropertyName: String?
        let myName: String?

        static func fromUserDefaults() -> Config? {
            let defaults = UserDefaults.shared
            guard
                let key = defaults.string(forKey: StorageKey.notionAPIKey), !key.isEmpty,
                let dbID = defaults.string(forKey: StorageKey.databaseID), !dbID.isEmpty
            else { return nil }
            let typeRaw = defaults.string(forKey: StorageKey.completionPropertyType) ?? CompletionPropertyType.status.rawValue
            let propType = CompletionPropertyType(rawValue: typeRaw) ?? .status
            return Config(
                apiKey: key,
                databaseID: dbID,
                titleProperty: defaults.string(forKey: StorageKey.titleProperty) ?? "Task name",
                completionPropertyName: defaults.string(forKey: StorageKey.completionPropertyName) ?? "Status",
                completionPropertyType: propType,
                doneStatusValue: defaults.string(forKey: StorageKey.doneStatusValue) ?? "Done",
                dueDateProperty: defaults.string(forKey: StorageKey.dueDateProperty).flatMap { $0.isEmpty ? nil : $0 },
                priorityProperty: defaults.string(forKey: StorageKey.priorityProperty).flatMap { $0.isEmpty ? nil : $0 },
                assigneePropertyName: defaults.string(forKey: StorageKey.assigneePropertyName).flatMap { $0.isEmpty ? nil : $0 },
                myName: defaults.string(forKey: StorageKey.myName).flatMap { $0.isEmpty ? nil : $0 }
            )
        }
    }

    func fetchTodos(config: Config) async throws -> [TodoItem] {
        let url = URL(string: "\(baseURL)/databases/\(config.databaseID)/query")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(notionVersion, forHTTPHeaderField: "Notion-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let completionFilter: [String: Any]
        switch config.completionPropertyType {
        case .checkbox:
            completionFilter = ["property": config.completionPropertyName, "checkbox": ["equals": false]]
        case .status:
            completionFilter = ["property": config.completionPropertyName, "status": ["does_not_equal": config.doneStatusValue]]
        }

        // Build compound filter: completion + optional assignee
        let filter: [String: Any]
        if let assigneeProp = config.assigneePropertyName,
           let myName = config.myName, !myName.isEmpty {
            // Fetch everything and filter client-side by name (people filter needs user IDs)
            filter = completionFilter
        } else {
            filter = completionFilter
        }

        let body: [String: Any] = [
            "filter": filter,
            "sorts": [["timestamp": "created_time", "direction": "ascending"]],
            "page_size": 100
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.httpError(statusCode, body)
        }

        var items = try parseResults(data: data, config: config)

        // Client-side filter by assignee name
        if let assigneeProp = config.assigneePropertyName,
           let myName = config.myName, !myName.isEmpty {
            let lower = myName.lowercased()
            items = items.filter { item in
                item.assigneeNames.contains { $0.lowercased().contains(lower) }
            }
        }

        return items
    }

    func fetchDatabaseName(config: Config) async throws -> String {
        try await fetchDatabaseInfo(config: config).name
    }

    func fetchDatabaseInfo(config: Config) async throws -> (name: String, statusOptions: [String]) {
        let url = URL(string: "\(baseURL)/databases/\(config.databaseID)")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(notionVersion, forHTTPHeaderField: "Notion-Version")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw APIError.httpError(statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let name = (json?["title"] as? [[String: Any]])?.first?["plain_text"] as? String ?? "Notion"

        var statusOptions: [String] = []
        if let props = json?["properties"] as? [String: Any],
           let statusProp = props[config.completionPropertyName] as? [String: Any],
           let statusDef = statusProp["status"] as? [String: Any],
           let options = statusDef["options"] as? [[String: Any]],
           let groups = statusDef["groups"] as? [[String: Any]] {
            let optionMap = Dictionary(uniqueKeysWithValues: options.compactMap { opt -> (String, String)? in
                guard let id = opt["id"] as? String, let name = opt["name"] as? String else { return nil }
                return (id, name)
            })
            for group in groups {
                if let ids = group["option_ids"] as? [String] {
                    statusOptions += ids.compactMap { optionMap[$0] }
                }
            }
        }

        return (name, statusOptions)
    }

    func updateDueDate(pageID: String, newDate: Date, config: Config) async throws {
        guard let dueDateProperty = config.dueDateProperty else { return }

        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let dateString = f.string(from: newDate)

        let url = URL(string: "\(baseURL)/pages/\(pageID)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(notionVersion, forHTTPHeaderField: "Notion-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = ["properties": [dueDateProperty: ["date": ["start": dateString]]]]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1,
                                     String(data: data, encoding: .utf8) ?? "")
        }
    }

    func updateTaskStatus(pageID: String, newStatus: String, config: Config) async throws {
        let url = URL(string: "\(baseURL)/pages/\(pageID)")!
        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue(notionVersion, forHTTPHeaderField: "Notion-Version")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let propertyValue: Any
        switch config.completionPropertyType {
        case .status:
            propertyValue = ["status": ["name": newStatus]]
        case .checkbox:
            propertyValue = ["checkbox": newStatus == config.doneStatusValue]
        }

        let body: [String: Any] = ["properties": [config.completionPropertyName: propertyValue]]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.httpError((response as? HTTPURLResponse)?.statusCode ?? -1,
                                     String(data: data, encoding: .utf8) ?? "")
        }
    }

    private func parseResults(data: Data, config: Config) throws -> [TodoItem] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]] else {
            throw APIError.invalidResponse
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        return results.compactMap { page -> TodoItem? in
            guard let id = page["id"] as? String,
                  let props = page["properties"] as? [String: Any] else { return nil }

            // Title
            let titleProp = props[config.titleProperty] as? [String: Any]
            let titleArr = titleProp?["title"] as? [[String: Any]]
            let title = titleArr?.first?["plain_text"] as? String ?? "Untitled"

            // Completion status
            let isDone: Bool
            let statusName: String
            switch config.completionPropertyType {
            case .checkbox:
                let checkProp = props[config.completionPropertyName] as? [String: Any]
                let checked = checkProp?["checkbox"] as? Bool ?? false
                isDone = checked
                statusName = checked ? config.doneStatusValue : "Not started"
            case .status:
                let statusProp = props[config.completionPropertyName] as? [String: Any]
                let statusObj = statusProp?["status"] as? [String: Any]
                let name = statusObj?["name"] as? String ?? ""
                isDone = name == config.doneStatusValue
                statusName = name
            }

            // Due date
            var dueDate: Date? = nil
            if let duePropName = config.dueDateProperty,
               let dateProp = props[duePropName] as? [String: Any],
               let dateObj = dateProp["date"] as? [String: Any],
               let startStr = dateObj["start"] as? String {
                dueDate = iso.date(from: startStr)
                    ?? parseShortDate(startStr) // fallback for date-only strings
            }

            // Priority
            var priority: TodoItem.Priority? = nil
            if let priPropName = config.priorityProperty,
               let priProp = props[priPropName] as? [String: Any],
               let select = priProp["select"] as? [String: Any],
               let name = select["name"] as? String {
                priority = TodoItem.Priority(rawValue: name)
            }

            // Assignee
            var assigneeNames: [String] = []
            if let assigneePropName = config.assigneePropertyName,
               let assigneeProp = props[assigneePropName] as? [String: Any],
               let people = assigneeProp["people"] as? [[String: Any]] {
                assigneeNames = people.compactMap { $0["name"] as? String }
            }

            return TodoItem(id: id, title: title, isDone: isDone, dueDate: dueDate,
                            priority: priority, assigneeNames: assigneeNames, status: statusName)
        }
    }

    private func parseShortDate(_ string: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone.current
        return f.date(from: string)
    }

    enum APIError: LocalizedError {
        case httpError(Int, String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .httpError(401, _): return "Invalid Notion API key"
            case .httpError(404, _): return "Database not found — check your database ID"
            case .httpError(let code, let body):
                if let data = body.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let msg = json["message"] as? String {
                    return "Notion error (\(code)): \(msg)"
                }
                return "Notion API error (\(code))"
            case .invalidResponse: return "Invalid response from Notion"
            }
        }
    }
}

// MARK: - Cache

extension NotionAPI {
    // The cache file lives in the App Group container. The main app writes here via its
    // App Group entitlement. The widget reads here unsandboxed (no sandbox entitlement).
    static var cacheFileURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)?
            .appendingPathComponent("widget-data.json")
        ?? {
            // Fallback: resolve the well-known path directly when containerURL returns nil.
            guard let home = FileManager.default.homeDirectoryForCurrentUser.path as String? else { return nil }
            return URL(fileURLWithPath: "\(home)/Library/Group Containers/\(AppGroup.id)/widget-data.json")
        }()
    }

    func syncAndStore() async {
        guard let config = Config.fromUserDefaults() else { return }
        do {
            async let items = fetchTodos(config: config)
            async let name = fetchDatabaseName(config: config)
            let widgetData = WidgetData(items: try await items, lastUpdated: .now, databaseName: try await name)
            NotionAPI.saveCache(widgetData)
        } catch {
            // Keep existing cached data on failure
        }
    }

    static func saveCache(_ data: WidgetData) {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        // Write to Group Container file (readable by widget via sandbox exception).
        if let url = cacheFileURL {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: url.path, contents: encoded)
        }
        // Also write to UserDefaults as a fallback.
        UserDefaults.shared.set(encoded, forKey: StorageKey.widgetData)
        UserDefaults.shared.synchronize()
    }

    static func loadCached() -> WidgetData {
        // Try the Group Container file first (widget uses this via sandbox exception).
        if let url = cacheFileURL,
           let data = FileManager.default.contents(atPath: url.path),
           let decoded = try? JSONDecoder().decode(WidgetData.self, from: data) {
            return decoded
        }
        // Fallback: UserDefaults (works in main app process).
        if let data = UserDefaults.shared.data(forKey: StorageKey.widgetData),
           let decoded = try? JSONDecoder().decode(WidgetData.self, from: data) {
            return decoded
        }
        return .empty
    }
}
