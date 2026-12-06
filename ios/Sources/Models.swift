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

struct Message: Codable, Identifiable, Hashable {
    enum Role: String, Codable { case user, assistant, error, tool }
    var id = UUID()
    var role: Role
    var content: String
    var createdAt = Date()
    var model: String?
    var provider: String?
    var keyLabel: String?
    var promptTokens: Int?
    var completionTokens: Int?
    var cost: Double?
    var estimate = false
    var images: [String] = []        // data:image/jpeg;base64,…
    var toolName: String?            // نام ابزار (برای مرحله‌های ایجنت)
    var toolArgs: String?            // آرگومان‌ها برای نمایش
    var toolID: String?              // tool_call_id برای برگرداندن نتیجه به مدل
    var toolCallsJSON: String?       // tool_calls خام مدل برای پیام بعدی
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
