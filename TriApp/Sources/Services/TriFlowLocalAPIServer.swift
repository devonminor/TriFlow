import Foundation
import Network
import TriCore

/// Built-in local loopback MCP (Model Context Protocol, JSON-RPC 2.0) + REST API server
/// using Apple's native `Network.framework` (`NWListener`).
///
/// Allows external AI assistants (Claude, ChatGPT, Gemini, Cursor, Shortcuts, or scripts)
/// to pull athlete profile/workouts/calendar data and write scheduled workouts (including
/// structured Running & Swimming plans synced to Apple Watch), races, and off-days — with
/// every AI write automatically logged for 1-tap Undo in Settings.
@MainActor
public final class TriFlowLocalAPIServer: ObservableObject {
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var lastError: String?
    @Published public private(set) var activePort: UInt16 = 8765
    @Published public private(set) var requestCount: Int = 0
    @Published public private(set) var lastClientActivity: Date?

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.devonminor.triflow.localapi", qos: .userInitiated)
    private weak var store: TriFlowStore?
    private var apiToken: String = ""

    public init() {}

    public var baseURLString: String {
        "http://127.0.0.1:\(activePort)"
    }

    public var mcpEndpointURLString: String {
        "\(baseURLString)/mcp"
    }

    /// Ready-to-paste MCP client configuration snippet (Streamable HTTP MCP server).
    public func mcpConfigSnippet(token: String) -> String {
        """
        {
          "mcpServers": {
            "triflow": {
              "url": "\(mcpEndpointURLString)",
              "headers": {
                "Authorization": "Bearer \(token)"
              }
            }
          }
        }
        """
    }

    public func start(port: UInt16 = 8765, token: String, store: TriFlowStore) {
        stop()
        self.store = store
        self.apiToken = token
        self.activePort = port
        self.lastError = nil

        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            self.lastError = "Invalid port \(port)"
            return
        }

        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        // Bind strictly to loopback 127.0.0.1 for local-only privacy & security
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: nwPort)

        do {
            let newListener = try NWListener(using: params)
            newListener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.lastError = nil
                    case .failed(let err):
                        self.isRunning = false
                        self.lastError = err.localizedDescription
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleNewConnection(connection)
            }
            newListener.start(queue: queue)
            self.listener = newListener
        } catch {
            self.isRunning = false
            self.lastError = error.localizedDescription
        }
    }

    public func updateToken(_ token: String) {
        self.apiToken = token
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    // MARK: - HTTP Connection Handling

    private nonisolated func handleNewConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        receiveHTTPRequest(on: connection, buffer: Data())
    }

    private nonisolated func receiveHTTPRequest(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            if let error {
                _ = error
                connection.cancel()
                return
            }

            var accumulated = buffer
            if let data, !data.isEmpty {
                accumulated.append(data)
            }

            if accumulated.count > 2_000_000 {
                self.sendRawHTTP(
                    status: 413,
                    statusText: "Payload Too Large",
                    body: Data(#"{"error":"Payload too large"}"#.utf8),
                    on: connection
                )
                return
            }

            if let parsed = Self.tryParseHTTPRequest(from: accumulated) {
                Task { @MainActor [weak self] in
                    guard let self else {
                        connection.cancel()
                        return
                    }
                    let response = await self.routeRequest(parsed)
                    self.sendRawHTTP(
                        status: response.status,
                        statusText: response.statusText,
                        body: response.body,
                        on: connection
                    )
                }
            } else if isComplete {
                connection.cancel()
            } else {
                self.receiveHTTPRequest(on: connection, buffer: accumulated)
            }
        }
    }

    private struct ParsedHTTPRequest: Sendable {
        let method: String
        let path: String
        let queryItems: [String: String]
        let headers: [String: String]
        let body: Data
    }

    private struct HTTPResponseData: Sendable {
        let status: Int
        let statusText: String
        let body: Data
    }

    private nonisolated static func tryParseHTTPRequest(from data: Data) -> ParsedHTTPRequest? {
        let separator = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: separator) else { return nil }

        let headerData = data[..<headerRange.lowerBound]
        guard let headerString = String(data: headerData, encoding: .utf8) else { return nil }
        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else { return nil }

        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                headers[key] = value
            }
        }

        let contentLength = Int(headers["content-length"] ?? "0") ?? 0
        let bodyStart = headerRange.upperBound
        let availableBodyCount = data.count - bodyStart
        guard availableBodyCount >= contentLength else {
            return nil // wait for remaining bytes
        }

        let bodySlice = data[bodyStart..<(bodyStart + contentLength)]
        var path = rawTarget
        var queryDict: [String: String] = [:]
        if let qIdx = rawTarget.firstIndex(of: "?") {
            path = String(rawTarget[..<qIdx])
            let queryStr = String(rawTarget[rawTarget.index(after: qIdx)...])
            for pair in queryStr.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                if kv.count == 2 {
                    let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
                    let v = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                    queryDict[k] = v
                }
            }
        }

        return ParsedHTTPRequest(
            method: method,
            path: path,
            queryItems: queryDict,
            headers: headers,
            body: Data(bodySlice)
        )
    }

    private nonisolated func sendRawHTTP(status: Int, statusText: String, body: Data, on connection: NWConnection) {
        var header = "HTTP/1.1 \(status) \(statusText)\r\n"
        header += "Content-Type: application/json; charset=utf-8\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Access-Control-Allow-Headers: Authorization, Content-Type, X-API-Key, Mcp-Session-Id\r\n"
        header += "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
        header += "Connection: close\r\n\r\n"

        var payload = Data(header.utf8)
        payload.append(body)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - Routing & Auth

    private func isAuthorized(_ req: ParsedHTTPRequest) -> Bool {
        let token = apiToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return true }
        if let auth = req.headers["authorization"] {
            let trimmed = auth.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("bearer ") {
                let provided = String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespaces)
                if provided == token { return true }
            }
        }
        if let key = req.headers["x-api-key"], key == token {
            return true
        }
        return false
    }

    private func routeRequest(_ req: ParsedHTTPRequest) async -> HTTPResponseData {
        requestCount += 1
        lastClientActivity = Date()

        if req.method == "OPTIONS" {
            return HTTPResponseData(status: 204, statusText: "No Content", body: Data())
        }

        if req.method == "GET" && (req.path == "/api/v1/health" || req.path == "/health") {
            return jsonResponse(status: 200, object: [
                "status": "ok",
                "app": "TriFlow",
                "mcp_endpoint": "/mcp",
                "api_version": "v1"
            ])
        }

        guard isAuthorized(req) else {
            return jsonResponse(status: 401, statusText: "Unauthorized", object: [
                "error": "Unauthorized. Pass Authorization: Bearer <TriFlow API Token>."
            ])
        }

        guard let store else {
            return jsonResponse(status: 503, statusText: "Service Unavailable", object: [
                "error": "TriFlow store unavailable."
            ])
        }

        // Direct Model Context Protocol (MCP) Streamable HTTP JSON-RPC 2.0 endpoint
        if req.path == "/mcp" && req.method == "POST" {
            return await handleMCPRequest(body: req.body, store: store)
        }

        // Direct REST API endpoints
        switch (req.method, req.path) {
        case ("GET", "/api/v1/profile"):
            return jsonResponse(status: 200, object: buildProfilePayload(store: store))

        case ("GET", "/api/v1/workouts"):
            let limit = min(100, max(1, Int(req.queryItems["limit"] ?? "25") ?? 25))
            return jsonResponse(status: 200, object: buildWorkoutsPayload(store: store, limit: limit))

        case ("GET", "/api/v1/calendar"):
            return jsonResponse(status: 200, object: buildCalendarPayload(store: store))

        case ("GET", "/api/v1/ai-writes"):
            return jsonResponse(status: 200, object: buildAIWritesPayload(store: store))

        case ("POST", "/api/v1/schedule"):
            let result = await applyScheduleWrite(body: req.body, source: "REST API", store: store)
            return jsonResponse(status: result.ok ? 200 : 400, statusText: result.ok ? "OK" : "Bad Request", object: result.payload)

        case ("POST", "/api/v1/races"):
            let result = applyRaceWrite(body: req.body, source: "REST API", store: store)
            return jsonResponse(status: result.ok ? 200 : 400, statusText: result.ok ? "OK" : "Bad Request", object: result.payload)

        case ("POST", "/api/v1/day-status"):
            let result = applyDayStatusWrite(body: req.body, source: "REST API", store: store)
            return jsonResponse(status: result.ok ? 200 : 400, statusText: result.ok ? "OK" : "Bad Request", object: result.payload)

        case ("POST", "/api/v1/undo"):
            let result = applyUndoWrite(body: req.body, store: store)
            return jsonResponse(status: result.ok ? 200 : 400, statusText: result.ok ? "OK" : "Bad Request", object: result.payload)

        default:
            return jsonResponse(status: 404, statusText: "Not Found", object: [
                "error": "Unknown route \(req.method) \(req.path)",
                "endpoints": [
                    "POST /mcp",
                    "GET /api/v1/health",
                    "GET /api/v1/profile",
                    "GET /api/v1/workouts",
                    "GET /api/v1/calendar",
                    "GET /api/v1/ai-writes",
                    "POST /api/v1/schedule",
                    "POST /api/v1/races",
                    "POST /api/v1/day-status",
                    "POST /api/v1/undo"
                ]
            ])
        }
    }

    // MARK: - MCP JSON-RPC 2.0 Handler

    private func handleMCPRequest(body: Data, store: TriFlowStore) async -> HTTPResponseData {
        guard let rpc = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let method = rpc["method"] as? String else {
            return jsonResponse(status: 400, statusText: "Bad Request", object: [
                "jsonrpc": "2.0",
                "id": NSNull(),
                "error": ["code": -32600, "message": "Invalid JSON-RPC request"]
            ])
        }

        let rpcID: Any = rpc["id"] ?? NSNull()
        let params = (rpc["params"] as? [String: Any]) ?? [:]

        switch method {
        case "initialize":
            return jsonResponse(status: 200, object: [
                "jsonrpc": "2.0",
                "id": rpcID,
                "result": [
                    "protocolVersion": "2024-11-05",
                    "capabilities": [
                        "tools": ["listChanged": false]
                    ],
                    "serverInfo": [
                        "name": "triflow-mcp",
                        "version": "1.0.0"
                    ]
                ]
            ])

        case "notifications/initialized":
            return HTTPResponseData(status: 202, statusText: "Accepted", body: Data())

        case "ping":
            return jsonResponse(status: 200, object: [
                "jsonrpc": "2.0",
                "id": rpcID,
                "result": [:]
            ])

        case "tools/list":
            return jsonResponse(status: 200, object: [
                "jsonrpc": "2.0",
                "id": rpcID,
                "result": ["tools": Self.mcpToolDefinitions]
            ])

        case "tools/call":
            guard let toolName = params["name"] as? String else {
                return jsonResponse(status: 200, object: [
                    "jsonrpc": "2.0",
                    "id": rpcID,
                    "error": ["code": -32602, "message": "Missing tool name"]
                ])
            }
            let args = (params["arguments"] as? [String: Any]) ?? [:]
            let (ok, payload) = await executeMCPTool(name: toolName, arguments: args, store: store)
            let textJSON = stringifyJSON(payload)
            return jsonResponse(status: 200, object: [
                "jsonrpc": "2.0",
                "id": rpcID,
                "result": [
                    "content": [
                        ["type": "text", "text": textJSON]
                    ],
                    "isError": !ok
                ]
            ])

        default:
            return jsonResponse(status: 200, object: [
                "jsonrpc": "2.0",
                "id": rpcID,
                "error": ["code": -32601, "message": "Method not found: \(method)"]
            ])
        }
    }

    private func executeMCPTool(name: String, arguments: [String: Any], store: TriFlowStore) async -> (Bool, [String: Any]) {
        switch name {
        case "get_athlete_profile":
            return (true, buildProfilePayload(store: store))

        case "get_recent_activities":
            let limit = min(100, max(1, (arguments["limit"] as? Int) ?? 25))
            return (true, buildWorkoutsPayload(store: store, limit: limit))

        case "get_training_calendar":
            return (true, buildCalendarPayload(store: store))

        case "schedule_workouts":
            let rawData = (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data()
            return await applyScheduleWrite(body: rawData, source: "MCP", store: store)

        case "schedule_race":
            let rawData = (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data()
            return applyRaceWrite(body: rawData, source: "MCP", store: store)

        case "set_day_status":
            let rawData = (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data()
            return applyDayStatusWrite(body: rawData, source: "MCP", store: store)

        case "list_ai_writes":
            return (true, buildAIWritesPayload(store: store))

        case "undo_ai_write":
            let rawData = (try? JSONSerialization.data(withJSONObject: arguments)) ?? Data()
            return applyUndoWrite(body: rawData, store: store)

        default:
            return (false, ["error": "Unknown MCP tool: \(name)"])
        }
    }

    // MARK: - Read Payloads

    private func buildProfilePayload(store: TriFlowStore) -> [String: Any] {
        let s = store.settings
        let t = s.weeklyTargets
        return [
            "name": s.fullName,
            "ftp_watts": s.ftpWatts,
            "max_heart_rate_bpm": s.maxHeartRate,
            "weight_kg": round(s.weightKg * 10) / 10,
            "height_cm": round(s.heightCm * 10) / 10,
            "unit_system": s.unitSystem.rawValue,
            "weekly_targets": [
                "lifting": t.strengthSessionsPerWeek,
                "swimming": t.swimSessionsPerWeek,
                "running": t.runSessionsPerWeek,
                "cycling": t.bikeSessionsPerWeek,
                "enabled_support_disciplines": t.enabledSupportDisciplines.map(\.rawValue)
            ]
        ]
    }

    private func buildWorkoutsPayload(store: TriFlowStore, limit: Int) -> [String: Any] {
        let iso = ISO8601DateFormatter()
        let sessions = MultiSportSession.deduplicated(store.healthWorkouts + store.stravaWorkouts + store.manualSessions)
        let list: [[String: Any]] = sessions.prefix(limit).map { s in
            var dict: [String: Any] = [
                "id": s.id.uuidString,
                "date": CalendarDayKey.key(for: s.startDate),
                "start_iso": iso.string(from: s.startDate),
                "discipline": s.discipline.rawValue,
                "title": s.title,
                "duration_minutes": Int((s.durationSeconds / 60.0).rounded()),
                "source": s.source
            ]
            if let dist = s.distanceMeters { dict["distance_meters"] = Int(dist.rounded()) }
            if let kcal = s.activeCalories { dict["active_calories"] = Int(kcal.rounded()) }
            if let hr = s.averageHeartRateBPM { dict["avg_hr_bpm"] = hr }
            if let watts = s.averagePowerWatts { dict["avg_power_watts"] = watts }
            if let effort = s.effortScore { dict["effort_score"] = effort }
            return dict
        }
        return [
            "count": list.count,
            "workouts": list
        ]
    }

    private func buildCalendarPayload(store: TriFlowStore) -> [String: Any] {
        let races: [[String: Any]] = store.scheduledRaces.map { r in
            [
                "id": r.id.uuidString,
                "date": r.dayKey,
                "name": r.name,
                "category": r.category.rawValue,
                "priority": r.priority,
                "location": r.location,
                "goal_time": r.goalTime,
                "days_until": r.daysUntil()
            ]
        }
        let workouts: [[String: Any]] = store.scheduledWorkouts.map { w in
            var dict: [String: Any] = [
                "id": w.id.uuidString,
                "date": w.dayKey,
                "discipline": w.discipline.rawValue,
                "title": w.title,
                "duration_minutes": w.plannedDurationMinutes,
                "intensity": w.targetIntensityLabel,
                "notes": w.notes,
                "source": w.sourceAI,
                "completed": w.isCompleted,
                "synced_to_apple_watch": w.isSyncedToAppleFitness
            ]
            if let watts = w.targetPowerWatts { dict["target_watts"] = watts }
            if let dist = w.plannedDistanceMeters { dict["distance_meters"] = Int(dist.rounded()) }
            if let summary = w.intervalSummary(unitSystem: store.settings.unitSystem) {
                dict["intervals_summary"] = summary
            }
            return dict
        }
        let statuses: [[String: Any]] = store.calendarDayStatuses.values.sorted { $0.dayKey < $1.dayKey }.map { st in
            [
                "date": st.dayKey,
                "reasons": st.reasons.map(\.rawValue),
                "summary": st.summaryLabel,
                "note": st.note
            ]
        }
        return [
            "races": races,
            "scheduled_workouts": workouts,
            "day_statuses": statuses
        ]
    }

    private func buildAIWritesPayload(store: TriFlowStore) -> [String: Any] {
        let iso = ISO8601DateFormatter()
        let items: [[String: Any]] = store.aiWriteHistory.map { rec in
            [
                "write_id": rec.id.uuidString,
                "timestamp": iso.string(from: rec.timestamp),
                "source": rec.source,
                "action": rec.action,
                "summary": rec.summary,
                "is_undone": rec.isUndone
            ]
        }
        return [
            "count": items.count,
            "writes": items
        ]
    }

    // MARK: - Undoable Write Handlers

    private func applyScheduleWrite(body: Data, source: String, store: TriFlowStore) async -> (ok: Bool, payload: [String: Any]) {
        guard let rawText = String(data: body, encoding: .utf8), !rawText.isEmpty else {
            return (false, ["error": "Empty request body"])
        }
        let rawDict = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        let syncToWatch = (rawDict?["sync_to_apple_watch"] as? Bool) ?? false

        do {
            let parsed = try AIScheduleImporter.parse(rawText: rawText, defaultSource: source)
            let writeRecord = store.importAIScheduleWithAudit(parsed, sourceChannel: source)

            var watchSyncedCount = 0
            if syncToWatch {
                watchSyncedCount = await store.syncRunAndSwimWorkoutsToAppleFitness(parsed.workouts)
            }

            return (true, [
                "ok": true,
                "write_id": writeRecord.id.uuidString,
                "summary": writeRecord.summary,
                "workouts_added": parsed.workouts.count,
                "day_statuses_updated": parsed.dayStatuses.count,
                "synced_to_apple_watch": watchSyncedCount,
                "undo_hint": "User can undo this write anytime in TriFlow Settings → AI Write History."
            ])
        } catch {
            return (false, ["error": error.localizedDescription])
        }
    }

    private func applyRaceWrite(body: Data, source: String, store: TriFlowStore) -> (ok: Bool, payload: [String: Any]) {
        guard let dict = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let rawDate = (dict["date"] as? String) ?? (dict["day"] as? String),
              let _ = CalendarDayKey.date(from: String(rawDate.prefix(10))) else {
            return (false, ["error": "Provide a valid YYYY-MM-DD `date` and `name`."])
        }

        let dayKey = String(rawDate.prefix(10))
        let name = ((dict["name"] as? String) ?? "Target Race").trimmingCharacters(in: .whitespacesAndNewlines)
        let priority = ((dict["priority"] as? String) ?? "A").uppercased()
        let location = (dict["location"] as? String) ?? ""
        let goalTime = (dict["goal_time"] as? String) ?? (dict["goalTime"] as? String) ?? ""
        let notes = (dict["notes"] as? String) ?? ""
        let rawCat = ((dict["category"] as? String) ?? "").lowercased()
        let category: RaceCategory = {
            if rawCat.contains("sprint") { return .sprintTri }
            if rawCat.contains("70.3") || (rawCat.contains("half") && rawCat.contains("iron")) { return .halfIronman }
            if rawCat.contains("140.6") || rawCat.contains("full") || rawCat.contains("iron") { return .fullIronman }
            if rawCat.contains("half") || rawCat.contains("13.1") { return .halfMarathon }
            if rawCat.contains("marathon") || rawCat.contains("26.2") { return .marathon }
            if rawCat.contains("10k") { return .run10K }
            if rawCat.contains("5k") { return .run5K }
            if rawCat.contains("run") { return .run10K }
            if rawCat.contains("bike") || rawCat.contains("cycl") || rawCat.contains("fondo") { return .cyclingEvent }
            if rawCat.contains("swim") { return .swimEvent }
            if rawCat.contains("olympic") { return .olympicTri }
            return .olympicTri
        }()

        let race = ScheduledRace(
            dayKey: dayKey,
            name: name.isEmpty ? category.rawValue : name,
            category: category,
            priority: ["A", "B", "C"].contains(priority) ? priority : "A",
            location: location,
            goalTime: goalTime,
            notes: notes
        )
        let writeRecord = store.addScheduledRaceWithAudit(race, sourceChannel: source)
        return (true, [
            "ok": true,
            "write_id": writeRecord.id.uuidString,
            "race_id": race.id.uuidString,
            "summary": writeRecord.summary
        ])
    }

    private func applyDayStatusWrite(body: Data, source: String, store: TriFlowStore) -> (ok: Bool, payload: [String: Any]) {
        guard let dict = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
              let rawDate = (dict["date"] as? String) ?? (dict["day"] as? String),
              let _ = CalendarDayKey.date(from: String(rawDate.prefix(10))) else {
            return (false, ["error": "Provide a valid YYYY-MM-DD `date`."])
        }

        let dayKey = String(rawDate.prefix(10))
        var reasons: [MissedDayReason] = []
        if let arr = dict["reasons"] as? [String] {
            reasons = arr.compactMap { MissedDayReason.fromFlexibleString($0) }
        } else if let single = dict["reason"] as? String {
            reasons = single.split(whereSeparator: { $0 == "," || $0 == "/" || $0 == "+" })
                .compactMap { MissedDayReason.fromFlexibleString(String($0)) }
        }
        let note = (dict["note"] as? String) ?? (dict["notes"] as? String) ?? ""
        let writeRecord = store.setDayStatusWithAudit(for: dayKey, reasons: reasons, note: note, sourceChannel: source)
        return (true, [
            "ok": true,
            "write_id": writeRecord.id.uuidString,
            "summary": writeRecord.summary
        ])
    }

    private func applyUndoWrite(body: Data, store: TriFlowStore) -> (ok: Bool, payload: [String: Any]) {
        let dict = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
        if let idStr = (dict?["write_id"] as? String) ?? (dict?["writeId"] as? String),
           let uuid = UUID(uuidString: idStr) {
            let undone = store.undoAIWrite(id: uuid)
            return undone
                ? (true, ["ok": true, "undone_write_id": uuid.uuidString])
                : (false, ["error": "Write ID not found or already undone."])
        }
        if let latest = store.aiWriteHistory.first(where: { !$0.isUndone }) {
            let undone = store.undoAIWrite(id: latest.id)
            return undone
                ? (true, ["ok": true, "undone_write_id": latest.id.uuidString, "summary": latest.summary])
                : (false, ["error": "Could not undo latest AI write."])
        }
        return (false, ["error": "No active AI writes to undo."])
    }

    // MARK: - Helpers & MCP Tool Schema

    private func jsonResponse(status: Int, statusText: String = "OK", object: Any) -> HTTPResponseData {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data("{}".utf8)
        return HTTPResponseData(status: status, statusText: statusText, body: data)
    }

    private func stringifyJSON(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private static let mcpToolDefinitions: [[String: Any]] = [
        [
            "name": "get_athlete_profile",
            "description": "Pull the athlete's TriFlow profile including FTP, max heart rate, weight, units, and weekly triathlon & recovery targets.",
            "inputSchema": ["type": "object", "properties": [:]]
        ],
        [
            "name": "get_recent_activities",
            "description": "Pull recent completed workouts synced from Apple Health, Strava, and Wahoo KICKR rides.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "limit": ["type": "integer", "description": "Maximum number of workouts to return (1-100, default 25)."]
                ]
            ]
        ],
        [
            "name": "get_training_calendar",
            "description": "Pull scheduled workouts (cycling, running, swimming, strength, recovery), upcoming target races, and marked missed/off days.",
            "inputSchema": ["type": "object", "properties": [:]]
        ],
        [
            "name": "schedule_workouts",
            "description": "Write scheduled cycling, running, or swimming workouts (with optional structured intervals) and/or off days into TriFlow's calendar. Every write is logged so the user can Undo it from Settings.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "source_ai": ["type": "string", "description": "Name of the AI client (e.g. Claude, ChatGPT, Gemini)."],
                    "sync_to_apple_watch": ["type": "boolean", "description": "On iPhone, immediately push scheduled running & swimming workouts to Apple Watch Workout app."],
                    "workouts": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "date": ["type": "string", "description": "YYYY-MM-DD local date"],
                                "discipline": ["type": "string", "description": "cycling, running, swimming, lifting, physical_therapy, mobility, pilates, yoga, core_stability, walking, hiking"],
                                "title": ["type": "string"],
                                "duration_minutes": ["type": "integer"],
                                "target_watts": ["type": "integer"],
                                "distance_yards": ["type": "number"],
                                "distance_miles": ["type": "number"],
                                "distance_meters": ["type": "number"],
                                "indoor": ["type": "boolean"],
                                "intensity": ["type": "string"],
                                "notes": ["type": "string"],
                                "intervals": ["type": "object", "description": "Optional structured warmup, blocks (iterations + steps), and cooldown for Apple Watch Run/Swim sync."]
                            ],
                            "required": ["date", "discipline", "title"]
                        ]
                    ],
                    "day_statuses": [
                        "type": "array",
                        "items": [
                            "type": "object",
                            "properties": [
                                "date": ["type": "string"],
                                "reasons": ["type": "array", "items": ["type": "string"]],
                                "note": ["type": "string"]
                            ],
                            "required": ["date"]
                        ]
                    ]
                ]
            ]
        ],
        [
            "name": "schedule_race",
            "description": "Add a target race (e.g., April 25, 2027) to TriFlow's calendar with priority and countdown. Undoable in Settings.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "date": ["type": "string", "description": "YYYY-MM-DD race date"],
                    "name": ["type": "string"],
                    "category": ["type": "string", "description": "Sprint Triathlon, Olympic Triathlon, 70.3, 140.6, 5K, 10K, Half Marathon, Marathon, Cycling Race, Open Water Swim"],
                    "priority": ["type": "string", "description": "A, B, or C"],
                    "location": ["type": "string"],
                    "goal_time": ["type": "string"],
                    "notes": ["type": "string"]
                ],
                "required": ["date", "name"]
            ]
        ],
        [
            "name": "set_day_status",
            "description": "Mark or clear a past/future calendar day as missed or off with one or more reasons (vacation, sick, burnt_out, rest_day, injury_recovery, travel_work) and a custom note. Undoable in Settings.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "date": ["type": "string", "description": "YYYY-MM-DD"],
                    "reasons": ["type": "array", "items": ["type": "string"]],
                    "note": ["type": "string"]
                ],
                "required": ["date"]
            ]
        ],
        [
            "name": "list_ai_writes",
            "description": "List recent AI write operations recorded in TriFlow's audit log.",
            "inputSchema": ["type": "object", "properties": [:]]
        ],
        [
            "name": "undo_ai_write",
            "description": "Undo a specific AI write by write_id (or the most recent active AI write if omitted).",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "write_id": ["type": "string", "description": "UUID of the AI write record to revert."]
                ]
            ]
        ]
    ]
}
