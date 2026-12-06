import Foundation

struct Price: Codable, Hashable {
    var p: Double // دلار به‌ازای ۱M توکن ورودی
    var c: Double // دلار به‌ازای ۱M توکن خروجی
}

struct APIKey: Codable, Identifiable, Hashable {
    var id = UUID()
    var label: String
    var key: String
    var disabled = false
    var tokens = 0
    var requests = 0
    var lastUsed: Date?
}

struct Provider: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var baseURL: String
    var enabled = true
    var serveAll = true
    var models: [String] = []
    var keys: [APIKey] = []
}

struct GoogleConfig: Codable {
    var clientId = ""
    var clientSecret = ""
    var refreshToken = ""
    var accessToken = ""
    var expiresAt: Date?
}

struct Message: Codable, Identifiable, Hashable {
    enum Role: String, Codable { case user, assistant, error, tool }

    var id = UUID()
    var role: Role = .user
    var content = ""
    var createdAt = Date()
    var model: String?
    var provider: String?
    var keyLabel: String?
    var promptTokens: Int?
    var completionTokens: Int?
    var cost: Double?
    var estimate = false
    var images: [String] = []      // data:image/jpeg;base64,…
    var toolName: String?          // نام ابزار برای مرحله‌های ایجنت
    var toolArgs: String?          // آرگومان‌ها برای نمایش
    var toolID: String?            // tool_call_id
    var toolCallsJSON: String?     // tool_calls خام مدل

    init() {}

    init(role: Role, content: String, images: [String] = [],
         toolName: String? = nil, toolArgs: String? = nil,
         toolID: String? = nil, toolCallsJSON: String? = nil) {
        self.role = role
        self.content = content
        self.images = images
        self.toolName = toolName
        self.toolArgs = toolArgs
        self.toolID = toolID
        self.toolCallsJSON = toolCallsJSON
    }

    enum CodingKeys: String, CodingKey {
        case id, role, content, createdAt, model, provider, keyLabel
        case promptTokens, completionTokens, cost, estimate, images
        case toolName, toolArgs, toolID, toolCallsJSON
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        role = try c.decodeIfPresent(Role.self, forKey: .role) ?? .user
        content = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        model = try c.decodeIfPresent(String.self, forKey: .model)
        provider = try c.decodeIfPresent(String.self, forKey: .provider)
        keyLabel = try c.decodeIfPresent(String.self, forKey: .keyLabel)
        promptTokens = try c.decodeIfPresent(Int.self, forKey: .promptTokens)
        completionTokens = try c.decodeIfPresent(Int.self, forKey: .completionTokens)
        cost = try c.decodeIfPresent(Double.self, forKey: .cost)
        estimate = try c.decodeIfPresent(Bool.self, forKey: .estimate) ?? false
        images = try c.decodeIfPresent([String].self, forKey: .images) ?? []
        toolName = try c.decodeIfPresent(String.self, forKey: .toolName)
        toolArgs = try c.decodeIfPresent(String.self, forKey: .toolArgs)
        toolID = try c.decodeIfPresent(String.self, forKey: .toolID)
        toolCallsJSON = try c.decodeIfPresent(String.self, forKey: .toolCallsJSON)
    }
}

struct Conversation: Codable, Identifiable, Hashable {
    var id = UUID()
    var title = "گفتگوی جدید"
    var createdAt = Date()
    var modelId: String?
    var system = ""
    var temperature: Double?
    var maxTokens: Int?
    var messages: [Message] = []
    var agentEnabled = false

    var usedTokens: Int { messages.reduce(0) { $0 + ($1.promptTokens ?? 0) + ($1.completionTokens ?? 0) } }
    var totalCost: Double { messages.reduce(0) { $0 + ($1.cost ?? 0) } }

    init() {}

    enum CodingKeys: String, CodingKey {
        case id, title, createdAt, modelId, system, temperature, maxTokens, messages, agentEnabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "گفتگوی جدید"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        modelId = try c.decodeIfPresent(String.self, forKey: .modelId)
        system = try c.decodeIfPresent(String.self, forKey: .system) ?? ""
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature)
        maxTokens = try c.decodeIfPresent(Int.self, forKey: .maxTokens)
        messages = try c.decodeIfPresent([Message].self, forKey: .messages) ?? []
        agentEnabled = try c.decodeIfPresent(Bool.self, forKey: .agentEnabled) ?? false
    }
}

struct Settings: Codable {
    var strategy = "least_used"
    var failover = true
    var lastModel: String?
    var pricing: [String: Price] = Settings.defaultPricing
    // ایجنت
    var agentMaxSteps = 6
    var askApproval = true
    var toolWebFetch = true
    var toolCalculator = true
    var mcp: [MCPServer] = []
    // کانکتورها
    var google: GoogleConfig?

    init() {}

    enum CodingKeys: String, CodingKey {
        case strategy, failover, lastModel, pricing
        case agentMaxSteps, askApproval, toolWebFetch, toolCalculator, mcp, google
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        strategy = try c.decodeIfPresent(String.self, forKey: .strategy) ?? "least_used"
        failover = try c.decodeIfPresent(Bool.self, forKey: .failover) ?? true
        lastModel = try c.decodeIfPresent(String.self, forKey: .lastModel)
        pricing = try c.decodeIfPresent([String: Price].self, forKey: .pricing) ?? Settings.defaultPricing
        agentMaxSteps = try c.decodeIfPresent(Int.self, forKey: .agentMaxSteps) ?? 6
        askApproval = try c.decodeIfPresent(Bool.self, forKey: .askApproval) ?? true
        toolWebFetch = try c.decodeIfPresent(Bool.self, forKey: .toolWebFetch) ?? true
        toolCalculator = try c.decodeIfPresent(Bool.self, forKey: .toolCalculator) ?? true
        mcp = try c.decodeIfPresent([MCPServer].self, forKey: .mcp) ?? []
        google = try c.decodeIfPresent(GoogleConfig.self, forKey: .google)
    }

    static let defaultPricing: [String: Price] = [
        "gpt-4o": Price(p: 2.5, c: 10),
        "gpt-4o-mini": Price(p: 0.15, c: 0.6),
        "gpt-4.1": Price(p: 2, c: 8),
        "gpt-4.1-mini": Price(p: 0.4, c: 1.6),
        "o3": Price(p: 2, c: 8),
        "o4-mini": Price(p: 1.1, c: 4.4),
        "claude-sonnet-4": Price(p: 3, c: 15),
        "claude-opus-4": Price(p: 15, c: 75),
        "gemini-2.5-pro": Price(p: 1.25, c: 10),
        "gemini-2.5-flash": Price(p: 0.3, c: 2.5),
        "deepseek-chat": Price(p: 0.27, c: 1.1)
    ]
}

func fmtTokens(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
    if n >= 1_000 { return String(format: "%.1fK", Double(n) / 1_000) }
    return String(n)
}

func fmtCost(_ c: Double) -> String {
    if c <= 0 { return "۰" }
    return "$" + (c < 0.01 ? String(format: "%.4f", c) : String(format: "%.2f", c))
}
