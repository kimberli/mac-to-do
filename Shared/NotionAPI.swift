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
                priorityProperty: defaults.string(forKey: StorageKey.priorityProperty).flatMap { $0.isEmpty ? nil : $0 }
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

        // Filter for incomplete items, sort by creation time
        let completionFilter: [String: Any]
        switch config.completionPropertyType {
        case .checkbox:
            completionFilter = ["property": config.completionPropertyName, "checkbox": ["equals": false]]
        case .status:
            completionFilter = ["property": config.completionPropertyName, "status": ["does_not_equal": config.doneStatusValue]]
        }
        let body: [String: Any] = [
            "filter": completionFilter,
            "sorts": [
                ["timestamp": "created_time", "direction": "ascending"]
            ],
            "page_size": 20
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError.httpError(statusCode, body)
        }

        return try parseResults(data: data, config: config)
    }

    func fetchDatabaseName(config: Config) async throws -> String {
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
        let titleArray = json?["title"] as? [[String: Any]]
        return titleArray?.first?["plain_text"] as? String ?? "Notion"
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
            switch config.completionPropertyType {
            case .checkbox:
                let checkProp = props[config.completionPropertyName] as? [String: Any]
                isDone = checkProp?["checkbox"] as? Bool ?? false
            case .status:
                let statusProp = props[config.completionPropertyName] as? [String: Any]
                let statusObj = statusProp?["status"] as? [String: Any]
                isDone = (statusObj?["name"] as? String) == config.doneStatusValue
            }

            // Due date
            var dueDate: Date? = nil
            if let duePropName = config.dueDateProperty,
               let dateProp = props[duePropName] as? [String: Any],
               let dateObj = dateProp["date"] as? [String: Any],
               let startStr = dateObj["start"] as? String {
                dueDate = iso.date(from: startStr)
            }

            // Priority
            var priority: TodoItem.Priority? = nil
            if let priPropName = config.priorityProperty,
               let priProp = props[priPropName] as? [String: Any],
               let select = priProp["select"] as? [String: Any],
               let name = select["name"] as? String {
                priority = TodoItem.Priority(rawValue: name)
            }

            return TodoItem(id: id, title: title, isDone: isDone, dueDate: dueDate, priority: priority)
        }
    }

    enum APIError: LocalizedError {
        case httpError(Int, String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .httpError(401, _): return "Invalid Notion API key"
            case .httpError(404, _): return "Database not found — check your database ID"
            case .httpError(let code, let body):
                // Pull Notion's message field out of the JSON body if present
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

extension NotionAPI {
    func syncAndStore() async {
        guard let config = Config.fromUserDefaults() else { return }
        do {
            async let items = fetchTodos(config: config)
            async let name = fetchDatabaseName(config: config)
            let widgetData = WidgetData(items: try await items, lastUpdated: .now, databaseName: try await name)
            if let encoded = try? JSONEncoder().encode(widgetData) {
                UserDefaults.shared.set(encoded, forKey: StorageKey.widgetData)
            }
        } catch {
            // Store error state without clearing existing data
        }
    }

    static func loadCached() -> WidgetData {
        guard let data = UserDefaults.shared.data(forKey: StorageKey.widgetData),
              let decoded = try? JSONDecoder().decode(WidgetData.self, from: data) else {
            return .empty
        }
        return decoded
    }
}
