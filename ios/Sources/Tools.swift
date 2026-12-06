import Foundation

// MARK: - مدل‌های ابزار

struct ToolCall: Codable, Hashable {
    var id: String
    var name: String
    var arguments: String
}

struct ToolAsk {
    let name: String
    let arguments: String
}

enum ToolError: Error, LocalizedError {
    case message(String)
    var errorDescription: String? {
        if case .message(let m) = self { return m }
        return nil
    }
}

struct MCPTool: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var description: String
    var schema: String // JSON Schema به‌صورت رشته
}

struct MCPServer: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var url: String
    var key: String
    var enabled = true
    var tools: [MCPTool] = []
}

// MARK: - toolbox

enum ToolBox {
    static let webFetchSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "url": ["type": "string", "description": "آدرس کامل https صفحهٔ وب"]
        ],
        "required": ["url"]
    ]

    static let calculatorSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "expression": ["type": "string", "description": "عبارت ریاضی مثل (12+3)*4"]
        ],
        "required": ["expression"]
    ]

    static func toolName(_ server: MCPServer, _ tool: MCPTool) -> String {
        "mcp__\(server.id.uuidString.prefix(6))__\(tool.name)"
    }

    static func findMCP(in servers: [MCPServer], named name: String) -> (MCPServer, String)? {
        for s in servers where s.enabled {
            for t in s.tools where toolName(s, t) == name {
                return (s, t.name)
            }
        }
        return nil
    }

    /// آرایهٔ tools سازگار با OpenAI برای درخواست
    static func payload(settings: Settings) -> [[String: Any]] {
        var out: [[String: Any]] = []

        if settings.toolWebFetch {
            out.append([
                "type": "function",
                "function": [
                    "name": "web_fetch",
                    "description": "محتوای متنی یک صفحهٔ وب را می‌خواند",
                    "parameters": webFetchSchema
                ]
            ])
        }
        if settings.toolCalculator {
            out.append([
                "type": "function",
                "function": [
                    "name": "calculator",
                    "description": "عبارت ریاضی را حساب می‌کند",
                    "parameters": calculatorSchema
                ]
            ])
        }
        if settings.google?.refreshToken.isEmpty == false {
            out.append([
                "type": "function",
                "function": [
                    "name": "gmail_search",
                    "description": "جستجو در ایمیل‌های Gmail (مثلا from:x subject:y)",
                    "parameters": [
                        "type": "object",
                        "properties": ["query": ["type": "string", "description": "عبارت جستجوی Gmail"]],
                        "required": ["query"]
                    ]
                ]
            ])
            out.append([
                "type": "function",
                "function": [
                    "name": "gmail_read",
                    "description": "خواندن یک ایمیل با شناسه",
                    "parameters": [
                        "type": "object",
                        "properties": ["id": ["type": "string", "description": "شناسهٔ پیام Gmail"]],
                        "required": ["id"]
                    ]
                ]
            ])
            out.append([
                "type": "function",
                "function": [
                    "name": "gmail_send",
                    "description": "فرستادن ایمیل با Gmail (پس از تأیید کاربر)",
                    "parameters": [
                        "type": "object",
                        "properties": [
                            "to": ["type": "string", "description": "ایمیل گیرنده"],
                            "subject": ["type": "string", "description": "موضوع"],
                            "body": ["type": "string", "description": "متن ایمیل"]
                        ],
                        "required": ["to", "subject", "body"]
                    ]
                ]
            ])
        }
        for s in settings.mcp where s.enabled && !s.url.isEmpty {
            for t in s.tools {
                let schema = (try? JSONSerialization.jsonObject(with: Data(t.schema.utf8)))
                    ?? ["type": "object", "properties": [String: Any]()]
                out.append([
                    "type": "function",
                    "function": [
                        "name": toolName(s, t),
                        "description": "\(s.name): \(t.description)",
                        "parameters": schema
                    ]
                ])
            }
        }
        return out
    }

    // MARK: - اجرا

    static func execute(_ call: ToolCall, settings: Settings) async throws -> String {
        if call.name == "web_fetch" {
            let args = arguments(call)
            guard let url = args["url"] as? String else { throw ToolError.message("url لازم است") }
            return try await webFetch(url)
        }
        if call.name == "calculator" {
            let args = arguments(call)
            guard let expr = args["expression"] as? String else { throw ToolError.message("expression لازم است") }
            return try calculator(expr)
        }
        if call.name.hasPrefix("gmail_") {
            guard let g = settings.google, !g.refreshToken.isEmpty else {
                throw ToolError.message("اول Google/Gmail را در تب کانکتورها وصل کنید")
            }
            let args = arguments(call)
            switch call.name {
            case "gmail_search":
                return try await GoogleConnector.search(settings, query: args["query"] as? String ?? "")
            case "gmail_read":
                return try await GoogleConnector.read(settings, id: args["id"] as? String ?? "")
            default:
                let to = args["to"] as? String ?? ""
                let subject = args["subject"] as? String ?? ""
                let body = args["body"] as? String ?? ""
                guard !to.isEmpty else { throw ToolError.message("گیرنده لازم است") }
                return try await GoogleConnector.send(settings, to: to, subject: subject, body: body)
            }
        }
        if call.name.hasPrefix("mcp__"),
           let hit = findMCP(in: settings.mcp, named: call.name) {
            return try await MCPClient.callTool(hit.0, name: hit.1, arguments: call.arguments)
        }
        throw ToolError.message("ابزار «\(call.name)» پیدا نشد")
    }

    private static func arguments(_ call: ToolCall) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8)) as? [String: Any]) ?? [:]
    }

    static func webFetch(_ urlString: String) async throws -> String {
        guard let url = URL(string: urlString),
              let scheme = url.scheme,
              scheme == "https" || scheme == "http" else {
            throw ToolError.message("آدرس نامعتبر است")
        }
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (iPhone) BalanceChat", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 45
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode < 400 else {
            throw ToolError.message("HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        var text = String(data: data, encoding: .utf8) ?? ""
        text = text.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text.count > 12000 ? String(text.prefix(12000)) + "…" : text
    }

    static func calculator(_ expression: String) throws -> String {
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/() e%")
        guard expression.count < 120, expression.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw ToolError.message("عبارت مجاز نیست")
        }
        let value = NSExpression(format: expression).expressionValue(with: nil, context: nil)
        if let n = value as? NSNumber { return n.stringValue }
        throw ToolError.message("نتیجه نامعتبر")
    }
}

// MARK: - کلاینت MCP (https، JSON-RPC 2.0)

enum MCPClient {
    struct RPCResult {
        let result: Any?
        let session: String?
    }

    static func post(url: URL, key: String, body: [String: Any], session: String?) async throws -> RPCResult {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        if let session, !session.isEmpty { req.setValue(session, forHTTPHeaderField: "Mcp-Session-Id") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 60

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw ToolError.message("پاسخی از سرور MCP نیامد") }
        if http.statusCode >= 400 {
            let body = String(data: data.prefix(220), encoding: .utf8) ?? ""
            throw ToolError.message("MCP HTTP \(http.statusCode): \(body)")
        }
        let sid = http.value(forHTTPHeaderField: "Mcp-Session-Id")
        let ctype = http.value(forHTTPHeaderField: "Content-Type") ?? ""
        let text = String(data: data, encoding: .utf8) ?? ""

        if ctype.contains("text/event-stream") {
            var lastResult: Any?
            for line in text.split(separator: "\n") where line.hasPrefix("data:") {
                if let d = String(line.dropFirst(5)).data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                    if let err = obj["error"] as? [String: Any] {
                        throw ToolError.message(err["message"] as? String ?? "خطای MCP")
                    }
                    if let r = obj["result"] { lastResult = r }
                }
            }
            return RPCResult(result: lastResult, session: sid)
        }

        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ToolError.message("پاسخ MCP قابل خواندن نبود")
        }
        if let err = obj["error"] as? [String: Any] {
            throw ToolError.message(err["message"] as? String ?? "خطای MCP")
        }
        return RPCResult(result: obj["result"], session: sid)
    }

    private static func initialize(_ server: MCPServer) async throws -> String? {
        guard let url = URL(string: server.url), url.scheme == "https" else {
            throw ToolError.message("آدرس MCP باید https باشد")
        }
        let res = try await post(url: url, key: server.key, body: [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "initialize",
            "params": [
                "protocolVersion": "2024-11-05",
                "capabilities": [String: Any](),
                "clientInfo": ["name": "BalanceChat", "version": "1.0"]
            ]
        ], session: nil)
        return res.session
    }

    static func listTools(_ server: MCPServer) async throws -> [MCPTool] {
        let session = try await initialize(server)
        guard let url = URL(string: server.url) else { throw ToolError.message("آدرس MCP نامعتبر") }
        _ = try? await post(url: url, key: server.key, body: [
            "jsonrpc": "2.0",
            "method": "notifications/initialized"
        ], session: session)

        let res = try await post(url: url, key: server.key, body: [
            "jsonrpc": "2.0",
            "id": 2,
            "method": "tools/list",
            "params": [String: Any]()
        ], session: session)

        guard let dict = res.result as? [String: Any],
              let list = dict["tools"] as? [[String: Any]] else {
            throw ToolError.message("ابزاری برنگشت")
        }
        return list.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            let description = item["description"] as? String ?? ""
            let schema: String
            if let input = item["inputSchema"],
               let data = try? JSONSerialization.data(withJSONObject: input),
               let string = String(data: data, encoding: .utf8) {
                schema = string
            } else {
                schema = "{\"type\":\"object\",\"properties\":{}}"
            }
            return MCPTool(name: name, description: description, schema: schema)
        }
    }

    static func callTool(_ server: MCPServer, name: String, arguments: String) async throws -> String {
        let session = try await initialize(server)
        guard let url = URL(string: server.url) else { throw ToolError.message("آدرس MCP نامعتبر") }
        let args = (try? JSONSerialization.jsonObject(with: Data(arguments.utf8))) ?? [String: Any]()
        let res = try await post(url: url, key: server.key, body: [
            "jsonrpc": "2.0",
            "id": 3,
            "method": "tools/call",
            "params": ["name": name, "arguments": args]
        ], session: session)

        guard let dict = res.result as? [String: Any] else { return "بدون نتیجه" }
        if let content = dict["content"] as? [[String: Any]] {
            let texts = content.compactMap { $0["text"] as? String }
            if !texts.isEmpty { return texts.joined(separator: "\n") }
        }
        if let data = try? JSONSerialization.data(withJSONObject: dict),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "بدون نتیجه"
    }
}
