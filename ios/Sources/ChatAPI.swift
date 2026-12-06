import Foundation

struct ChatMsg: Codable {
    let role: String
    let content: String
    var images: [String] = []

    var json: [String: Any] {
        if images.isEmpty { return ["role": role, "content": content] }
        var parts: [[String: Any]] = [["type": "text", "text": content]]
        for url in images {
            parts.append(["type": "image_url", "image_url": ["url": url]])
        }
        return ["role": role, "content": parts]
    }
}

struct Candidate {
    let provider: Provider
    let key: APIKey
}

struct StreamResult {
    let text: String
    let promptTokens: Int
    let completionTokens: Int
    let estimate: Bool
}

enum ChatError: LocalizedError {
    case badURL
    case http(Int, String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "آدرس Base URL نامعتبر است"
        case .http(let code, let body): return "HTTP \(code) — \(ChatError.short(body))"
        case .server(let m): return m
        }
    }

    static func short(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count > 300 ? String(t.prefix(300)) + "…" : t
    }
}

func trimmedSlash(_ u: String) -> String {
    var s = u.trimmingCharacters(in: .whitespacesAndNewlines)
    while s.hasSuffix("/") { s.removeLast() }
    return s
}

func estimateTokens(_ s: String) -> Int {
    max(1, Int(ceil(Double(s.count) / 4.0)))
}
