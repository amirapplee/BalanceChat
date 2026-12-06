import Foundation

/// کانکتور گوگل (Gmail) با OAuth Device Flow — بدون مک و بدون redirect URI
enum GoogleConnector {
    struct DeviceCode {
        let code: String
        let userCode: String
        let url: String
        let interval: Int
        let expiresAt: Date
    }

    static func start(settings: Settings) async throws -> DeviceCode {
        guard let g = settings.google, !g.clientId.isEmpty, !g.clientSecret.isEmpty else {
            throw ToolError.message("Client ID و Client secret کلاینت OAuth (نوع «TV and Limited Input») را وارد کنید")
        }
        let scope = "https://www.googleapis.com/auth/gmail.modify"
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/device/code")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form(["client_id": g.clientId, "scope": scope]).data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: req)
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let code = j["device_code"] as? String,
              let userCode = j["user_code"] as? String,
              let url = j["verification_url"] as? String else {
            throw ToolError.message(String(data: data, encoding: .utf8) ?? "خطای OAuth گوگل")
        }
        return DeviceCode(
            code: code,
            userCode: userCode,
            url: url,
            interval: j["interval"] as? Int ?? 5,
            expiresAt: Date().addingTimeInterval(Double(j["expires_in"] as? Int ?? 1800))
        )
    }

    /// تا تأیید کاربر در صفحهٔ گوگل صبر می‌کند و توکن‌ها را ذخیره می‌کند
    static func poll(settings: Settings, device: DeviceCode) async throws -> GoogleConfig {
        guard var g = settings.google else { throw ToolError.message("تنظیمات گوگل نیست") }
        var waited = 0
        while Date() < device.expiresAt {
            try await Task.sleep(nanoseconds: UInt64(max(device.interval, 5)) * 1_000_000_000)
            waited += max(device.interval, 5)

            var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = form([
                "client_id": g.clientId,
                "client_secret": g.clientSecret,
                "device_code": device.code,
                "grant_type": "urn:ietf:params:oauth:grant-type:device_code"
            ]).data(using: .utf8)

            let (data, _) = try await URLSession.shared.data(for: req)
            let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            if let refresh = j["refresh_token"] as? String {
                g.refreshToken = refresh
                g.accessToken = j["access_token"] as? String ?? ""
                if let exp = j["expires_in"] as? Int {
                    g.expiresAt = Date().addingTimeInterval(Double(exp))
                }
                return g
            }
            if let err = j["error"] as? String, err != "authorization_pending", err != "slow_down" {
                throw ToolError.message(err == "access_denied" ? "دسترسی رد شد" : err)
            }
            if waited > 1200 { break }
        }
        throw ToolError.message("زمان تأیید تمام شد؛ «وصل شدن» را دوباره بزنید")
    }

    static func token(_ settings: Settings) async throws -> String {
        guard let g = settings.google, !g.refreshToken.isEmpty else {
            throw ToolError.message("اول Google/Gmail را وصل کنید (تب کانکتورها)")
        }
        if let exp = g.expiresAt, exp > Date().addingTimeInterval(90), !g.accessToken.isEmpty {
            return g.accessToken
        }
        var req = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form([
            "client_id": g.clientId,
            "client_secret": g.clientSecret,
            "refresh_token": g.refreshToken,
            "grant_type": "refresh_token"
        ]).data(using: .utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        guard let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = j["access_token"] as? String else {
            throw ToolError.message("رفرش توکن گوگل ناموفق: " + (String(data: data, encoding: .utf8)?.prefix(180).description ?? ""))
        }
        return token
    }

    private static func authGet(_ url: String, _ settings: Settings) async throws -> [String: Any] {
        let token = try await token(settings)
        var req = URLRequest(url: URL(string: url)!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 45
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode < 400 else {
            throw ToolError.message("HTTP \((response as? HTTPURLResponse)?.statusCode ?? -1): " + (String(data: data.prefix(200), encoding: .utf8) ?? ""))
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    // MARK: - ابزارها

    static func search(_ settings: Settings, query: String) async throws -> String {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        let list = try await authGet("https://gmail.googleapis.com/gmail/v1/users/me/messages?maxResults=8&q=\(q)", settings)
        guard let items = list["messages"] as? [[String: Any]], !items.isEmpty else {
            return "چیزی پیدا نشد"
        }
        var out: [String] = []
        for item in items.prefix(6) {
            guard let id = item["id"] as? String else { continue }
            let meta = (try? await authGet("https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)?format=metadata&metadataHeaders=Subject&metadataHeaders=From&metadataHeaders=Date", settings)) ?? [:]
            let headers = ((meta["payload"] as? [String: Any])?["headers"] as? [[String: Any]]) ?? []
            func head(_ name: String) -> String {
                headers.first { (($0["name"] as? String) ?? "").caseInsensitiveCompare(name) == .orderedSame }?["value"] as? String ?? ""
            }
            out.append("• \(head("Subject")) — \(head("From")) (\(head("Date")))\n  id: \(id)")
        }
        return out.joined(separator: "\n")
    }

    static func read(_ settings: Settings, id: String) async throws -> String {
        let j = try await authGet("https://gmail.googleapis.com/gmail/v1/users/me/messages/\(id)?format=full", settings)
        let headers = ((j["payload"] as? [String: Any])?["headers"] as? [[String: Any]]) ?? []
        func head(_ name: String) -> String {
            headers.first { (($0["name"] as? String) ?? "").caseInsensitiveCompare(name) == .orderedSame }?["value"] as? String ?? ""
        }
        var body = ""
        if let payload = j["payload"] as? [String: Any] { body = text(from: payload) }
        if body.isEmpty { body = j["snippet"] as? String ?? "" }
        let clipped = body.count > 8000 ? String(body.prefix(8000)) + "…" : body
        return "Subject: \(head("Subject"))\nFrom: \(head("From"))\nDate: \(head("Date"))\n\n\(clipped)"
    }

    static func send(_ settings: Settings, to: String, subject: String, body: String) async throws -> String {
        let token = try await token(settings)
        let raw = [
            "To: \(to)",
            "Subject: \(subject)",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=\"UTF-8\"",
            "",
            body
        ].joined(separator: "\r\n")
        let encoded = base64Url(Data(raw.utf8))
        var req = URLRequest(url: URL(string: "https://gmail.googleapis.com/gmail/v1/users/me/messages/send")!)
        req.httpMethod = "POST"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["raw": encoded])
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, http.statusCode < 400 else {
            throw ToolError.message("ارسال ناموفق: " + (String(data: data.prefix(200), encoding: .utf8) ?? ""))
        }
        return "ایمیل به \(to) فرستاده شد"
    }

    // MARK: - کمکی‌ها

    private static func text(from payload: [String: Any]) -> String {
        if let body = payload["body"] as? [String: Any],
           let data = body["data"] as? String, !data.isEmpty,
           let raw = Data(base64Encoded: base64UrlToBase64(data)),
           let string = String(data: raw, encoding: .utf8) {
            return string
        }
        if let parts = payload["parts"] as? [[String: Any]] {
            let texts = parts.map { text(from: $0) }.filter { !$0.isEmpty }
            return texts.joined(separator: "\n")
        }
        return ""
    }

    private static func base64Url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func base64UrlToBase64(_ s: String) -> String {
        var out = s.replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while out.count % 4 != 0 { out += "=" }
        return out
    }

    private static func form(_ dict: [String: String]) -> String {
        dict.map { k, v in
            let value = v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? v
            return "\(k)=\(value)"
        }.joined(separator: "&")
    }
}
