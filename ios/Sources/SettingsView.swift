import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var showReset = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("پروایدرها").tag(0)
                    Text("بالانس").tag(1)
                    Text("ایجنت").tag(2)
                    Text("کانکتورها").tag(3)
                    Text("درباره").tag(4)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 10)

                ScrollView {
                    VStack(spacing: 12) {
                        if tab == 0 { providersTab }
                        else if tab == 1 { balanceTab }
                        else if tab == 2 { agentTab }
                        else if tab == 3 { connectorsTab }
                        else { aboutTab }
                    }
                    .padding(14)
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("تنظیمات")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("بستن") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - پروایدرها

    private var providersTab: some View {
        VStack(spacing: 12) {
            Text("هر پروایدر (سازگار با OpenAI) می‌تواند چند کلید داشته باشد. درخواست‌ها بین کلیدهای فعال «\(store.settings.strategy == "round_robin" ? "نوبتی" : "کم‌مصرف‌ترین")» بالانس می‌شوند. کلیدها فقط روی همین گوشی می‌مانند.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim)
                .frame(maxWidth: .infinity, alignment: .leading)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Store.templates.indices, id: \.self) { i in
                        let t = Store.templates[i]
                        Button("+ \(t.0)") { store.addProvider(t.0, t.1) }
                            .buttonStyle(Pressable())
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.field))
                            .overlay(Capsule().stroke(Theme.line))
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ForEach(store.providers) { p in
                ProviderCard(provider: store.providerBinding(p.id))
            }

            if store.providers.isEmpty {
                Text("هنوز پروایدری نیست. از دکمه‌های بالا اضافه کنید.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                    .padding(.vertical, 24)
            }
        }
    }

    // MARK: - بالانس

    private var balanceTab: some View {
        VStack(spacing: 12) {
            card {
                Text("استراتژی بالانس").font(.system(size: 14, weight: .bold))
                Picker("", selection: $store.settings.strategy) {
                    Text("کم‌مصرف‌ترین کلید").tag("least_used")
                    Text("نوبتی (Round-Robin)").tag("round_robin")
                }
                .pickerStyle(.segmented)
                Text("در حالت «کم‌مصرف‌ترین»، هر درخواست به کلیدی می‌رود که کمترین توکن را مصرف کرده؛ پس مصرف بین همه کلیدها و پروایدرها متعادل می‌شود.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
            }

            card {
                Toggle("در خطا، کلید/پروایدر بعدی امتحان شود (Failover)", isOn: $store.settings.failover)
                    .font(.system(size: 13))
                Text("اگر کلید اول خطا داد (سهمیه تمام‌شده، کلید نامعتبر، خطای شبکه)، درخواست خودکار به کلید بعدی می‌رود.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                if let last = store.lastChoice {
                    Text("آخرین پاسخ از: \(last)")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.mint)
                }
            }
        }
    }

    // MARK: - ایجنت

    private var agentTab: some View {
        VStack(spacing: 12) {
            card {
                HStack {
                    Text("ایجنت").font(.system(size: 15, weight: .bold))
                    Spacer()
                    Button {
                        store.toggleAgent()
                    } label: {
                        Text(store.activeConversation?.agentEnabled == true ? "روشن" : "خاموش")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(store.activeConversation?.agentEnabled == true ? AnyShapeStyle(Theme.brand) : AnyShapeStyle(Theme.field)))
                    }
                    .buttonStyle(Pressable())
                }
                Stepper("حداکثر مرحله: \(store.settings.agentMaxSteps)", value: $store.settings.agentMaxSteps, in: 2...12)
                    .font(.system(size: 13))
                Toggle("قبل از اجرای ابزار بپرس", isOn: $store.settings.askApproval)
                    .font(.system(size: 13))
                Text("ابزار خودکار: web_fetch (خواندن صفحهٔ وب) و calculator. مدل باید tool-calling را پشتیبانی کند (gpt-4o / gpt-4.1 / claude / gemini و…). با ایجنت روشن، پاسخ‌ها مرحله‌به‌مرحله و بدون استریم می‌آیند و مرحله‌ها در چت دیده می‌شوند.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                    .lineSpacing(3)
            }

            card {
                Toggle("web_fetch — خواندن صفحهٔ وب", isOn: $store.settings.toolWebFetch)
                    .font(.system(size: 13))
                Toggle("calculator — ماشین‌حساب", isOn: $store.settings.toolCalculator)
                    .font(.system(size: 13))
            }

            card {
                HStack {
                    Text("سرورهای MCP").font(.system(size: 14, weight: .bold))
                    Spacer()
                    Button {
                        store.addMCPServer()
                    } label: {
                        Text("+ افزودن")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.brand))
                    }
                    .buttonStyle(Pressable())
                }
                ForEach(store.settings.mcp) { s in
                    MCPServerRow(server: store.mcpBinding(s.id))
                }
                if store.settings.mcp.isEmpty {
                    Text("سرور MCP ریموت (https) اضافه کنید؛ با «اتصال»، ابزارهایش خودکار به ایجنت اضافه می‌شوند.")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.dim)
                        .lineSpacing(3)
                }
            }
        }
    }

    // MARK: - کانکتورها

    @State private var githubToken = ""
    @State private var sshURL = ""
    @State private var sshKey = ""

    private var connectorsTab: some View {
        VStack(spacing: 12) {
            Text("به ایجنت دسترسی بده: Gmail با OAuth (ورود دستگاهی، بدون redirect) و بقیه با MCP ریموت. هر کانکتور ابزارهایش خودکار در تب ایجنت ظاهر می‌شود.")
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Gmail / Google
            card {
                HStack(spacing: 8) {
                    Image(systemName: "envelope.fill").font(.system(size: 14)).foregroundStyle(Theme.danger)
                    Text("Google / Gmail").font(.system(size: 14, weight: .bold))
                    Spacer(minLength: 4)
                    Text(store.googleConnected ? "وصل" : "قطع")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(store.googleConnected ? Theme.mint : Theme.dim)
                }

                if store.googleConnected {
                    Text("ابزارها: gmail_search · gmail_read · gmail_send")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.mint)
                    HStack(spacing: 8) {
                        Text("Gmail به ایجنت دسترسی دارد").font(.system(size: 11)).foregroundStyle(Theme.dim)
                        Spacer(minLength: 0)
                        Button("قطع کردن") { store.googleDisconnect() }
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.danger)
                    }
                } else {
                    let g = store.googleBinding()
                    gField("Client ID", text: g.clientId, ltr: true)
                    gSecure("Client secret", text: g.clientSecret)
                    Text("در Google Cloud → APIs & Services → Credentials یک OAuth client از نوع «TVs and Limited Input devices» بساز، Gmail API را فعال کن و Client ID/secret را همین‌جا بگذار. (redirect لازم نیست.)")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.dim)
                        .lineSpacing(2)

                    if let d = store.googleDevice {
                        HStack(spacing: 8) {
                            Text("کد:").font(.system(size: 11)).foregroundStyle(Theme.dim)
                            Text(d.userCode)
                                .font(.system(size: 16, weight: .bold, design: .monospaced))
                            Button("کپی") { UIPasteboard.general.string = d.userCode }
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        Link("باز کردن google.com/device", destination: URL(string: d.url) ?? URL(string: "https://www.google.com/device")!)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                        Button {
                            Task { await store.googleFinish() }
                        } label: {
                            Text(store.googleBusy ? "در حال بررسی…" : "تأیید کردم — وصل کن")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Capsule().fill(Theme.brand))
                        }
                        .buttonStyle(Pressable())
                    } else {
                        Button {
                            Task { await store.googleStart() }
                        } label: {
                            Text(store.googleBusy ? "…" : "وصل شدن به گوگل")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16).padding(.vertical, 9)
                                .background(Capsule().fill(Theme.brand))
                        }
                        .buttonStyle(Pressable())
                    }
                }
            }

            // Cloudflare
            card {
                HStack(spacing: 8) {
                    Image(systemName: "cloud.fill").font(.system(size: 14)).foregroundStyle(Color(red: 0.96, green: 0.65, blue: 0.14))
                    Text("Cloudflare Docs (MCP)").font(.system(size: 14, weight: .bold))
                    Spacer(minLength: 0)
                }
                Text("بدون کلید — جستجو در مستندات Cloudflare").font(.system(size: 11)).foregroundStyle(Theme.dim)
                miniPrimary("افزودن و اتصال") {
                    let url = "https://docs.mcp.cloudflare.com/mcp"
                    if !store.settings.mcp.contains(where: { $0.url == url }) {
                        store.settings.mcp.append(MCPServer(name: "Cloudflare Docs", url: url, key: ""))
                    }
                    if let s = store.settings.mcp.last(where: { $0.url == url }) {
                        Task { await store.connectMCP(s.id) }
                    }
                }
            }

            // GitHub
            card {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.left.forwardslash.chevron.right").font(.system(size: 13)).foregroundStyle(Theme.text)
                    Text("GitHub (MCP)").font(.system(size: 14, weight: .bold))
                    Spacer(minLength: 0)
                }
                Text("PAT کلاسیک با scope «repo» از github.com/settings/tokens").font(.system(size: 11)).foregroundStyle(Theme.dim)
                gSecure("Personal access token", text: $githubToken)
                miniPrimary("افزودن و اتصال") {
                    let token = githubToken.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !token.isEmpty else { store.setToast("PAT را وارد کن"); return }
                    store.settings.mcp.append(MCPServer(name: "GitHub", url: "https://api.githubcopilot.com/mcp/", key: token))
                    if let s = store.settings.mcp.last(where: { $0.name == "GitHub" }) {
                        Task { await store.connectMCP(s.id) }
                    }
                    githubToken = ""
                }
            }

            // SSH شخصی
            card {
                HStack(spacing: 8) {
                    Image(systemName: "terminal.fill").font(.system(size: 13)).foregroundStyle(Theme.mint)
                    Text("سرور SSH شخصی (MCP)").font(.system(size: 14, weight: .bold))
                    Spacer(minLength: 0)
                }
                Text("آدرس یک سرور MCP ریموت (https) که به SSH شما وصل است").font(.system(size: 11)).foregroundStyle(Theme.dim)
                gField("https://…/mcp", text: $sshURL, ltr: true)
                gSecure("کلید (اختیاری)", text: $sshKey)
                miniPrimary("افزودن و اتصال") {
                    let url = sshURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard url.hasPrefix("https://") else { store.setToast("آدرس باید https باشد"); return }
                    store.settings.mcp.append(MCPServer(name: "SSH Server", url: url, key: sshKey))
                    if let s = store.settings.mcp.last(where: { $0.url == url }) {
                        Task { await store.connectMCP(s.id) }
                    }
                    sshURL = ""; sshKey = ""
                }
            }

            card {
                Text("Notion و Linear هنوز OAuth می‌خواهند و در نسخهٔ بعد می‌آیند. برای هر سرور دیگری، آدرسش را در تب ایجنت → سرورهای MCP اضافه کن.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                    .lineSpacing(3)
            }
        }
    }

    private func gField(_ label: String, text: Binding<String>, ltr: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.dim).frame(width: 86, alignment: .leading)
            TextField(label, text: text)
                .font(.system(size: 12))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .multilineTextAlignment(.leading)
                .environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
        }
    }

    private func gSecure(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.dim).frame(width: 86, alignment: .leading)
            SecureField(label, text: text)
                .font(.system(size: 12))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
        }
    }

    private func miniPrimary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Capsule().fill(Theme.brand))
        }
        .buttonStyle(Pressable())
    }

    // MARK: - درباره

    private var aboutTab: some View {
        card {
            Text("BalanceChat").font(.system(size: 18, weight: .heavy))
            Text("کلاینت چت برای سرورهای سازگار با OpenAI (OpenAI، OpenRouter، Groq، DeepSeek، LiteLLM، Ollama و…).\nچند پروایدر و چند کلید با بالانس خودکار مصرف توکن و جابجایی در خطا.\nهمه‌ی داده‌ها و کلیدها فقط روی همین گوشی می‌مانند.")
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim)
                .lineSpacing(4)
            Text("مصرف کل: \(fmtTokens(store.totalTokens)) توکن · \(store.totalRequests) درخواست")
                .font(.system(size: 12))
                .foregroundStyle(Theme.dim)

            if let json = exportText() {
                ShareLink(item: json) {
                    Text("اشتراک‌گذاری گفتگوها (JSON)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.brand))
                }
                .buttonStyle(Pressable())
            }

            Button(role: .destructive) {
                showReset = true
            } label: {
                Text("پاک کردن همه داده‌ها")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Capsule().fill(Theme.danger.opacity(0.12)))
            }
            .buttonStyle(Pressable())
        }
        .alert("همه گفتگوها، پروایدرها و کلیدها پاک شوند؟", isPresented: $showReset) {
            Button("پاک کن", role: .destructive) { store.resetAll() }
            Button("لغو", role: .cancel) {}
        }
    }

    private func exportText() -> String? {
        guard !store.conversations.isEmpty else { return nil }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? enc.encode(store.conversations) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line))
    }
}

struct ProviderCard: View {
    @EnvironmentObject private var store: Store
    @Binding var provider: Provider
    @State private var manual = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Toggle("", isOn: $provider.enabled).labelsHidden()
                Text(provider.name.isEmpty ? "پروایدر" : provider.name)
                    .font(.system(size: 14, weight: .bold))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button { store.deleteProvider(provider.id) } label: {
                    Text("حذف")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.danger.opacity(0.12)))
                }
                .buttonStyle(Pressable())
            }

            field("نام", text: $provider.name)
            field("Base URL", text: $provider.baseURL, ltr: true)

            HStack(spacing: 8) {
                Toggle("سرو همه مدل‌ها", isOn: $provider.serveAll)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                Spacer(minLength: 4)
                Button {
                    Task { await store.fetchModels(provider.id) }
                } label: {
                    Text("دریافت مدل‌ها")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Theme.brand))
                }
                .buttonStyle(Pressable())
            }

            if !provider.models.isEmpty {
                Text(provider.models.prefix(6).joined(separator: ", ") + (provider.models.count > 6 ? " +\(provider.models.count - 6)" : ""))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.dim)
                    .lineLimit(2)
            }

            HStack(spacing: 6) {
                TextField("افزودن مدل دستی (با کاما)", text: $manual)
                    .font(.system(size: 12))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(9)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
                Button {
                    store.addModels(provider.id, from: manual)
                    manual = ""
                } label: {
                    Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.field))
                        .overlay(Circle().stroke(Theme.line))
                }
                .foregroundStyle(Theme.text)
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            ForEach(provider.keys) { k in
                KeyRow(key: store.keyBinding(provider.id, k.id), pid: provider.id)
            }

            Button { store.addKey(provider.id) } label: {
                Text("+ کلید جدید")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.brand))
            }
            .buttonStyle(Pressable())
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.line))
    }

    private func field(_ label: String, text: Binding<String>, ltr: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.dim)
                .frame(width: 58, alignment: .leading)
            TextField(label, text: text)
                .font(.system(size: 13))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .multilineTextAlignment(.leading)
                .environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft)
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
        }
    }
}

struct KeyRow: View {
    @EnvironmentObject private var store: Store
    @Binding var key: APIKey
    let pid: UUID
    @State private var reveal = false

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                TextField("برچسب", text: $key.label)
                    .font(.system(size: 12))
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
                    .padding(8)
                    .frame(width: 84)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Theme.bg2))

                Group {
                    if reveal {
                        TextField("sk-…", text: $key.key)
                    } else {
                        SecureField("sk-…", text: $key.key)
                    }
                }
                .font(.system(size: 12))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 9).fill(Theme.bg2))

                Button { reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .font(.system(size: 12))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.field))
                }
                .foregroundStyle(Theme.dim)
            }

            HStack(spacing: 8) {
                Toggle("", isOn: Binding(get: { !key.disabled }, set: { key.disabled = !$0 }))
                    .labelsHidden()
                Text("\(fmtTokens(key.tokens)) · \(key.requests) req")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.dim)
                usageBar
                Button("صفر") { store.resetKey(pid, key.id) }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.dim)
                Spacer(minLength: 0)
                Button { store.deleteKey(pid, key.id) } label: {
                    Image(systemName: "trash").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Theme.danger)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg2.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line))
    }

    private var usageBar: some View {
        Capsule()
            .fill(Theme.field)
            .frame(width: 64, height: 6)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [Theme.mint, Theme.accent], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(2, 64 * CGFloat(key.tokens) / CGFloat(store.maxKeyTokens)))
            }
    }
}



struct MCPServerRow: View {
    @EnvironmentObject private var store: Store
    @Binding var server: MCPServer

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Toggle("", isOn: $server.enabled).labelsHidden()
                TextField("نام", text: $server.name)
                    .font(.system(size: 13))
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
                Button { store.deleteMCPServer(server.id) } label: {
                    Image(systemName: "trash").font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(Theme.danger)
            }

            TextField("https://mcp.example.com/mcp", text: $server.url)
                .font(.system(size: 12))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .environment(\.layoutDirection, .leftToRight)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))

            HStack(spacing: 8) {
                SecureField("API key (اختیاری)", text: $server.key)
                    .font(.system(size: 12))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.bg2))
                Button {
                    Task { await store.connectMCP(server.id) }
                } label: {
                    Text("اتصال")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(Theme.brand))
                }
                .buttonStyle(Pressable())
            }

            if !server.tools.isEmpty {
                Text("\(server.tools.count) ابزار — " + server.tools.prefix(4).map { $0.name }.joined(separator: ", "))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.mint)
                    .lineLimit(3)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bg2.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
    }
}
