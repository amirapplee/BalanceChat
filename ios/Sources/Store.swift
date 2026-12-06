import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {
    @Published var providers: [Provider] = [] { didSet { persist() } }
    @Published var conversations: [Conversation] = [] { didSet { persist() } }
    @Published var settings = Settings() { didSet { persist() } }
    @Published var activeId: UUID? { didSet { persist() } }
    @Published var generating = false
    @Published var streamText = ""
    @Published var toast: String?
    @Published var lastChoice: String?
    @Published var pendingTool: ToolAsk?
    @Published var toolStatus: String?
    @Published var googleDevice: GoogleConnector.DeviceCode?
    @Published var googleBusy = false

    private var approvalCont: CheckedContinuation<Bool, Never>?

    private var task: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let stateKey = "bc_state_v1"

    private struct Snapshot: Codable {
        var providers: [Provider]
        var conversations: [Conversation]
        var settings: Settings
        var activeId: UUID?
    }

    init() {
        load()
        ensureActive()
    }

    // MARK: - ذخیره‌سازی

    private func load() {
        guard let data = defaults.data(forKey: stateKey),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        providers = snap.providers
        conversations = snap.conversations
        settings = snap.settings
        activeId = snap.activeId
    }

    private func persist() {
        let snap = Snapshot(providers: providers, conversations: conversations, settings: settings, activeId: activeId)
        if let data = try? JSONEncoder().encode(snap) { defaults.set(data, forKey: stateKey) }
    }

    // MARK: - گفتگوها

    var activeIndex: Int? { conversations.firstIndex { $0.id == activeId } }
    var activeConversation: Conversation? { activeIndex.map { conversations[$0] } }

    func ensureActive() {
        if conversations.isEmpty {
            var c = Conversation()
            c.modelId = settings.lastModel ?? availableModels.first
            conversations.insert(c, at: 0)
            activeId = c.id
        } else if !conversations.contains(where: { $0.id == activeId }) {
            activeId = conversations.first?.id
        }
    }

    func newConversation() {
        var c = Conversation()
        c.modelId = settings.lastModel ?? availableModels.first
        conversations.insert(c, at: 0)
        activeId = c.id
    }

    func deleteConversation(_ id: UUID) {
        conversations.removeAll { $0.id == id }
        ensureActive()
    }

    func setModel(_ model: String) {
        guard let i = activeIndex else { return }
        conversations[i].modelId = model
        settings.lastModel = model
    }

    func conversationBinding(_ id: UUID) -> Binding<Conversation> {
        Binding(get: { self.conversations.first(where: { $0.id == id }) ?? Conversation() },
                set: { c in if let i = self.conversations.firstIndex(where: { $0.id == id }) { self.conversations[i] = c } })
    }

    // MARK: - پروایدرها و کلیدها

    static let templates: [(String, String)] = [
        ("OpenAI", "https://api.openai.com/v1"),
        ("OpenRouter", "https://openrouter.ai/api/v1"),
        ("Groq", "https://api.groq.com/openai/v1"),
        ("DeepSeek", "https://api.deepseek.com/v1"),
        ("LiteLLM", "http://localhost:4000/v1"),
        ("Ollama", "http://localhost:11434/v1"),
        ("کاستوم", "")
    ]

    var availableModels: [String] {
        var s = Set<String>()
        for p in providers where p.enabled { for m in p.models { s.insert(m) } }
        return s.sorted()
    }

    var maxKeyTokens: Int {
        max(1, providers.flatMap { $0.keys }.map { $0.tokens }.max() ?? 0)
    }
    var totalTokens: Int { providers.reduce(0) { $0 + $1.keys.reduce(0) { $0 + $1.tokens } } }
    var totalRequests: Int { providers.reduce(0) { $0 + $1.keys.reduce(0) { $0 + $1.requests } } }

    func addProvider(_ name: String, _ url: String) {
        var p = Provider(name: url.isEmpty ? "پروایدر دلخواه" : name, baseURL: url)
        p.keys = [APIKey(label: "کلید ۱", key: "")]
        providers.append(p)
        if url.isEmpty { setToast("نام و Base URL پروایدر کاستوم را وارد کنید") }
    }

    func deleteProvider(_ id: UUID) {
        providers.removeAll { $0.id == id }
    }

    func addKey(_ pid: UUID) {
        guard let i = providers.firstIndex(where: { $0.id == pid }) else { return }
        providers[i].keys.append(APIKey(label: "کلید \(providers[i].keys.count + 1)", key: ""))
    }

    func deleteKey(_ pid: UUID, _ kid: UUID) {
        guard let i = providers.firstIndex(where: { $0.id == pid }) else { return }
        providers[i].keys.removeAll { $0.id == kid }
    }

    func resetKey(_ pid: UUID, _ kid: UUID) {
        guard let i = providers.firstIndex(where: { $0.id == pid }),
              let j = providers[i].keys.firstIndex(where: { $0.id == kid }) else { return }
        providers[i].keys[j].tokens = 0
        providers[i].keys[j].requests = 0
    }

    func providerBinding(_ id: UUID) -> Binding<Provider> {
        Binding(get: { self.providers.first(where: { $0.id == id }) ?? Provider(name: "", baseURL: "") },
                set: { p in if let i = self.providers.firstIndex(where: { $0.id == id }) { self.providers[i] = p } })
    }

    func keyBinding(_ pid: UUID, _ kid: UUID) -> Binding<APIKey> {
        Binding(get: { self.providers.first(where: { $0.id == pid })?.keys.first(where: { $0.id == kid }) ?? APIKey(label: "", key: "") },
                set: { k in
                    guard let i = self.providers.firstIndex(where: { $0.id == pid }),
                          let j = self.providers[i].keys.firstIndex(where: { $0.id == kid }) else { return }
                    self.providers[i].keys[j] = k
                })
    }

    func addModels(_ pid: UUID, from text: String) {
        guard let i = providers.firstIndex(where: { $0.id == pid }) else { return }
        let ids = text.split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !ids.isEmpty else { return }
        providers[i].models = Array(Set(providers[i].models + ids)).sorted()
    }

    func fetchModels(_ pid: UUID) async {
        guard let i = providers.firstIndex(where: { $0.id == pid }) else { return }
        let p = providers[i]
        guard let raw = p.keys.first(where: { !$0.key.trimmingCharacters(in: .whitespaces).isEmpty })?.key else {
            setToast("اول یک کلید وارد کنید"); return
        }
        guard let url = URL(string: trimmedSlash(p.baseURL) + "/models") else { setToast("Base URL نامعتبر است"); return }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(raw)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 45
        setToast("در حال دریافت مدل‌ها…")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw ChatError.http((response as? HTTPURLResponse)?.statusCode ?? -1, "خطا در دریافت مدل‌ها")
            }
            struct Wrapper: Decodable {
                struct Item: Decodable { let id: String?; let name: String? }
                let data: [Item]?
                let models: [Item]?
            }
            let w = try JSONDecoder().decode(Wrapper.self, from: data)
            let ids = ((w.data ?? w.models) ?? []).compactMap { $0.id ?? $0.name }
            guard !ids.isEmpty else { throw ChatError.server("لیست خالی بود") }
            guard let idx = providers.firstIndex(where: { $0.id == pid }) else { return }
            providers[idx].models = Array(Set(providers[idx].models + ids)).sorted()
            setToast("\(ids.count) مدل دریافت شد")
        } catch {
            setToast("دریافت مدل‌ها ناموفق: \(error.localizedDescription)")
        }
    }

    // MARK: - بالانس و هزینه

    func candidates(for model: String) -> [Candidate] {
        var out: [Candidate] = []
        for p in providers where p.enabled {
            if !p.serveAll && !p.models.contains(model) { continue }
            for k in p.keys where !k.disabled && !k.key.trimmingCharacters(in: .whitespaces).isEmpty {
                out.append(Candidate(provider: p, key: k))
            }
        }
        if settings.strategy == "round_robin" {
            out.sort { ($0.key.lastUsed ?? .distantPast) < ($1.key.lastUsed ?? .distantPast) }
        } else {
            out.sort { $0.key.tokens < $1.key.tokens }
        }
        return out
    }

    func price(for model: String) -> Price? {
        if let p = settings.pricing[model] { return p }
        for (k, v) in settings.pricing where model.hasSuffix(k) || model.hasSuffix("/" + k) { return v }
        return nil
    }

    func cost(model: String, pt: Int, ct: Int) -> Double {
        guard let pr = price(for: model) else { return 0 }
        return (Double(pt) * pr.p + Double(ct) * pr.c) / 1_000_000
    }

    private func record(_ cand: Candidate, _ pt: Int, _ ct: Int) {
        guard let i = providers.firstIndex(where: { $0.id == cand.provider.id }),
              let j = providers[i].keys.firstIndex(where: { $0.id == cand.key.id }) else { return }
        providers[i].keys[j].tokens += pt + ct
        providers[i].keys[j].requests += 1
        providers[i].keys[j].lastUsed = Date()
        lastChoice = "\(cand.provider.name.isEmpty ? "پروایدر" : cand.provider.name) / \(cand.key.label.isEmpty ? "کلید" : cand.key.label)"
    }

    // MARK: - ارسال و استریم

    func send(_ text: String, images: [String] = []) {
        guard !generating, let i = activeIndex else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty || !images.isEmpty else { return }
        conversations[i].messages.append(Message(role: .user, content: t, images: images))
        if conversations[i].title == "گفتگوی جدید" {
            conversations[i].title = t.isEmpty ? "پیام تصویری" : String(t.prefix(32))
        }
        if conversations[i].agentEnabled { startAgent(i) } else { start(i) }
    }

    func regenerate() {
        guard !generating, let i = activeIndex else { return }
        while let last = conversations[i].messages.last, last.role != .user {
            conversations[i].messages.removeLast()
        }
        if conversations[i].agentEnabled { startAgent(i) } else { start(i) }
    }

    func toggleAgent() {
        guard let i = activeIndex else { return }
        conversations[i].agentEnabled.toggle()
        setToast(conversations[i].agentEnabled ? "ایجنت روشن شد — مرحله‌ها در چت دیده می‌شوند" : "ایجنت خاموش شد")
    }

    // MARK: - ایجنت

    func resolveApproval(_ ok: Bool) {
        approvalCont?.resume(returning: ok)
        approvalCont = nil
        pendingTool = nil
    }

    private func approval(for ask: ToolAsk) async -> Bool {
        if !settings.askApproval { return true }
        pendingTool = ask
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            approvalCont = continuation
        }
    }

    private struct ChatOnce {
        let content: String
        let calls: [ToolCall]
        let rawToolCalls: String?
    }

    private func startAgent(_ i: Int) {
        guard conversations.indices.contains(i) else { return }
        if conversations[i].modelId == nil { conversations[i].modelId = availableModels.first ?? settings.lastModel }
        guard let model = conversations[i].modelId else { setToast("اول یک مدل انتخاب کنید"); return }
        generating = true
        streamText = ""
        task = Task { [weak self] in
            await self?.agentLoop(index: i, model: model)
        }
    }

    private func agentLoop(index i: Int, model: String) async {
        let maxSteps = max(2, min(settings.agentMaxSteps, 12))
        for _ in 0..<maxSteps {
            if Task.isCancelled { break }
            do {
                guard conversations.indices.contains(i) else { break }
                let tools = ToolBox.payload(settings: settings)
                let r = try await chatOnce(index: i, model: model, tools: tools)
                if !r.content.isEmpty || !r.calls.isEmpty {
                    var m = Message(role: .assistant, content: r.content)
                    m.model = model
                    m.toolCallsJSON = r.rawToolCalls
                    if !r.calls.isEmpty {
                        m.toolName = r.calls.map { $0.name }.joined(separator: ", ")
                        m.toolArgs = r.calls.map { $0.arguments }.joined(separator: "\n")
                    }
                    conversations[i].messages.append(m)
                }
                if r.calls.isEmpty { break }
                for call in r.calls {
                    if Task.isCancelled { break }
                    let ok = await approval(for: ToolAsk(name: call.name, arguments: call.arguments))
                    if !ok {
                        conversations[i].messages.append(Message(role: .tool, content: "⛔ رد شد", toolName: call.name, toolID: call.id))
                        continue
                    }
                    toolStatus = "اجرای \(call.name)…"
                    do {
                        let out = try await ToolBox.execute(call, settings: settings)
                        toolStatus = nil
                        conversations[i].messages.append(Message(role: .tool, content: String(out.prefix(20000)), toolName: call.name, toolArgs: call.arguments, toolID: call.id))
                    } catch {
                        toolStatus = nil
                        conversations[i].messages.append(Message(role: .tool, content: "خطا: \(error.localizedDescription)", toolName: call.name, toolID: call.id))
                    }
                }
            } catch {
                if isCancelled(error) { break }
                if conversations.indices.contains(i) {
                    conversations[i].messages.append(Message(role: .error, content: "⛔ " + error.localizedDescription))
                }
                break
            }
        }
        toolStatus = nil
        generating = false
    }

    private func chatOnce(index i: Int, model: String, tools: [[String: Any]]) async throws -> ChatOnce {
        let conv = conversations[i]
        var messages: [[String: Any]] = []
        let sys = conv.system.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty { messages.append(["role": "system", "content": sys]) }
        for m in conv.messages {
            switch m.role {
            case .user:
                messages.append(["role": "user", "content": m.content])
            case .assistant:
                var item: [String: Any] = ["role": "assistant", "content": m.content]
                if let raw = m.toolCallsJSON, let data = raw.data(using: .utf8),
                   let arr = try? JSONSerialization.jsonObject(with: data) {
                    item["tool_calls"] = arr
                }
                messages.append(item)
            case .tool:
                messages.append(["role": "tool", "tool_call_id": m.toolID ?? "", "content": m.content])
            case .error:
                break
            }
        }

        var cands = candidates(for: model)
        if !settings.failover { cands = Array(cands.prefix(1)) }
        if cands.isEmpty { throw ToolError.message("هیچ کلید فعالی برای «\(model)» نیست") }

        var lastError = "درخواست ناموفق بود"
        for cand in cands {
            do {
                var body: [String: Any] = ["model": model, "messages": messages, "stream": false]
                if !tools.isEmpty {
                    body["tools"] = tools
                    body["tool_choice"] = "auto"
                }
                if let t = conv.temperature { body["temperature"] = t }
                if let mx = conv.maxTokens { body["max_tokens"] = mx }
                guard let url = URL(string: trimmedSlash(cand.provider.baseURL) + "/chat/completions"),
                      url.scheme != nil else { throw ChatError.badURL }
                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 300
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("Bearer \(cand.key.key.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
                req.httpBody = try JSONSerialization.data(withJSONObject: body)

                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse else { throw ToolError.message("پاسخی از سرور نیامد") }
                if http.statusCode != 200 {
                    throw ChatError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
                }
                guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = root["choices"] as? [[String: Any]],
                      let first = choices.first,
                      let message = first["message"] as? [String: Any] else {
                    throw ToolError.message("پاسخ قابل خواندن نبود")
                }
                if let usage = root["usage"] as? [String: Any] {
                    record(cand, usage["prompt_tokens"] as? Int ?? 0, usage["completion_tokens"] as? Int ?? 0)
                }
                let content = message["content"] as? String ?? ""
                var calls: [ToolCall] = []
                var raw: String?
                if let arr = message["tool_calls"] as? [[String: Any]] {
                    if let d = try? JSONSerialization.data(withJSONObject: arr),
                       let s = String(data: d, encoding: .utf8) { raw = s }
                    for item in arr {
                        guard let fn = item["function"] as? [String: Any],
                              let name = fn["name"] as? String else { continue }
                        calls.append(ToolCall(id: item["id"] as? String ?? UUID().uuidString,
                                              name: name,
                                              arguments: fn["arguments"] as? String ?? "{}"))
                    }
                }
                return ChatOnce(content: content, calls: calls, rawToolCalls: raw)
            } catch {
                if isCancelled(error) { throw error }
                lastError = error.localizedDescription
                if !settings.failover { break }
            }
        }
        throw ToolError.message(lastError)
    }

    func addMCPServer() {
        settings.mcp.append(MCPServer(name: "MCP", url: "", key: ""))
    }

    func deleteMCPServer(_ id: UUID) {
        settings.mcp.removeAll { $0.id == id }
    }

    func mcpBinding(_ id: UUID) -> Binding<MCPServer> {
        Binding(get: { self.settings.mcp.first(where: { $0.id == id }) ?? MCPServer(name: "", url: "", key: "") },
                set: { s in if let i = self.settings.mcp.firstIndex(where: { $0.id == id }) { self.settings.mcp[i] = s } })
    }

    func connectMCP(_ id: UUID) async {        guard let server = settings.mcp.first(where: { $0.id == id }) else { return }
        setToast("اتصال به MCP…")
        do {
            let tools = try await MCPClient.listTools(server)
            if let i = settings.mcp.firstIndex(where: { $0.id == id }) {
                settings.mcp[i].tools = tools
            }
            setToast("\(tools.count) ابزار از \(server.name.isEmpty ? "MCP" : server.name) دریافت شد")
        } catch {
            setToast("MCP ناموفق: \(error.localizedDescription)")
        }
    }

    func stop() {
        task?.cancel()
    }

    private func start(_ i: Int) {
        guard conversations.indices.contains(i) else { return }
        if conversations[i].modelId == nil { conversations[i].modelId = availableModels.first ?? settings.lastModel }
        guard let model = conversations[i].modelId else { setToast("اول یک مدل انتخاب کنید"); return }
        let conv = conversations[i]
        var payload: [ChatMsg] = []
        let sys = conv.system.trimmingCharacters(in: .whitespacesAndNewlines)
        if !sys.isEmpty { payload.append(ChatMsg(role: "system", content: sys)) }
        for m in conv.messages where m.role == .user || m.role == .assistant {
            payload.append(ChatMsg(role: m.role.rawValue, content: m.content, images: m.images))
        }
        streamText = ""
        generating = true
        let temp = conv.temperature
        let maxT = conv.maxTokens
        task = Task { [weak self] in
            await self?.run(index: i, model: model, payload: payload, temp: temp, maxT: maxT)
        }
    }

    private func run(index i: Int, model: String, payload: [ChatMsg], temp: Double?, maxT: Int?) async {
        var cands = candidates(for: model)
        if !settings.failover { cands = Array(cands.prefix(1)) }
        if cands.isEmpty {
            fail(i, "هیچ کلید فعالی برای مدل «\(model)» نیست. در تنظیمات پروایدر و کلید اضافه کنید یا «سرو همه مدل‌ها» را روشن کنید.")
            return
        }
        var lastError = "درخواست ناموفق بود"
        for cand in cands {
            for attempt in 0..<2 {
                do {
                    let r = try await streamOnce(cand: cand, model: model, payload: payload, temp: temp, maxT: maxT, withUsage: attempt == 0)
                    if Task.isCancelled { abort(i); return }
                    record(cand, r.promptTokens, r.completionTokens)
                    finish(i, text: r.text, model: model, cand: cand, pt: r.promptTokens, ct: r.completionTokens, estimate: r.estimate)
                    return
                } catch {
                    if isCancelled(error) { abort(i); return }
                    lastError = error.localizedDescription
                    if case ChatError.http(400, let body) = error, body.lowercased().contains("stream_options") { continue }
                    break
                }
            }
            if !settings.failover { break }
        }
        fail(i, lastError)
    }

    private func streamOnce(cand: Candidate, model: String, payload: [ChatMsg], temp: Double?, maxT: Int?, withUsage: Bool) async throws -> StreamResult {
        guard let url = URL(string: trimmedSlash(cand.provider.baseURL) + "/chat/completions"), url.scheme != nil else {
            throw ChatError.badURL
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 240
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(cand.key.key.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        var body: [String: Any] = [
            "model": model,
            "stream": true,
            "messages": payload.map { $0.json }
        ]
        if let temp { body["temperature"] = temp }
        if let maxT { body["max_tokens"] = maxT }
        if withUsage { body["stream_options"] = ["include_usage": true] }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        guard let http = response as? HTTPURLResponse else { throw ChatError.server("پاسخی از سرور نیامد") }
        if http.statusCode != 200 {
            var b = ""
            for try await line in bytes.lines {
                b += line + "\n"
                if b.count > 1500 { break }
            }
            throw ChatError.http(http.statusCode, b)
        }

        var text = ""
        var pt = 0, ct = 0
        var sawUsage = false
        for try await line in bytes.lines {
            if Task.isCancelled { throw CancellationError() }
            guard line.hasPrefix("data:") else { continue }
            let raw = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            if raw.isEmpty { continue }
            if raw == "[DONE]" { break }
            guard let data = raw.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String {
                throw ChatError.server(msg)
            }
            if let u = obj["usage"] as? [String: Any] {
                if let v = u["prompt_tokens"] as? Int { pt = v }
                if let v = u["completion_tokens"] as? Int { ct = v }
                sawUsage = true
            }
            if let choices = obj["choices"] as? [[String: Any]],
               let first = choices.first,
               let delta = first["delta"] as? [String: Any],
               let piece = delta["content"] as? String {
                text += piece
                streamText = text
            }
        }
        if !sawUsage {
            pt = estimateTokens(payload.map { $0.content }.joined(separator: " "))
            ct = estimateTokens(text)
        }
        return StreamResult(text: text, promptTokens: pt, completionTokens: ct, estimate: !sawUsage)
    }

    private func finish(_ i: Int, text: String, model: String, cand: Candidate, pt: Int, ct: Int, estimate: Bool) {
        var m = Message(role: .assistant, content: text)
        m.model = model
        m.provider = cand.provider.name
        m.keyLabel = cand.key.label
        m.promptTokens = pt
        m.completionTokens = ct
        m.cost = cost(model: model, pt: pt, ct: ct)
        m.estimate = estimate
        if conversations.indices.contains(i) { conversations[i].messages.append(m) }
        streamText = ""
        generating = false
    }

    private func fail(_ i: Int, _ message: String) {
        if conversations.indices.contains(i) {
            conversations[i].messages.append(Message(role: .error, content: "⛔ " + message))
        }
        streamText = ""
        generating = false
    }

    private func abort(_ i: Int) {
        if !streamText.isEmpty, conversations.indices.contains(i) {
            var m = Message(role: .assistant, content: streamText)
            let conv = conversations[i]
            m.model = conv.modelId
            conversations[i].messages.append(m)
        }
        streamText = ""
        generating = false
    }

    private func isCancelled(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if let u = error as? URLError, u.code == .cancelled { return true }
        return Task.isCancelled
    }

    // MARK: - کانکتورها

    func googleBinding() -> Binding<GoogleConfig> {
        Binding(get: { self.settings.google ?? GoogleConfig() },
                set: { self.settings.google = $0 })
    }

    var googleConnected: Bool { settings.google?.refreshToken.isEmpty == false }

    func googleStart() async {
        googleBusy = true
        defer { googleBusy = false }
        do {
            googleDevice = try await GoogleConnector.start(settings: settings)
            setToast("کد را در google.com/device وارد کن و تأیید کن", 6000)
        } catch {
            setToast("Google: \(error.localizedDescription)")
        }
    }

    func googleFinish() async {
        guard let device = googleDevice else { return }
        googleBusy = true
        defer { googleBusy = false }
        do {
            let config = try await GoogleConnector.poll(settings: settings, device: device)
            settings.google = config
            googleDevice = nil
            setToast("Gmail وصل شد — gmail_search / gmail_read / gmail_send فعال شد", 6000)
        } catch {
            setToast("Google: \(error.localizedDescription)")
        }
    }

    func googleDisconnect() {
        settings.google?.refreshToken = ""
        settings.google?.accessToken = ""
        settings.google?.expiresAt = nil
        setToast("Gmail قطع شد")
    }

    // MARK: - کمکی‌ها

    func setToast(_ message: String, _ milliseconds: UInt64 = 2600) {
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: milliseconds * 1_000_000)
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func resetAll() {
        providers = []
        conversations = []
        settings = Settings()
        activeId = nil
        ensureActive()
    }
}
