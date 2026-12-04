import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var showSidebar = false
    @State private var showSettings = false
    @State private var showChatSettings = false
    @State private var draft = ""

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Theme.bg.ignoresSafeArea()
            GlowBackground().ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                messages
                composer
            }

            if showSidebar {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { showSidebar = false } }
                    .zIndex(1)
                SidebarView(show: $showSidebar, showSettings: $showSettings)
                    .transition(.move(edge: .trailing))
                    .zIndex(2)
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showChatSettings) { ChatSettingsView() }
        .overlay(alignment: .bottom) {
            if let t = store.toast {
                Text(t)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Theme.bg2))
                    .overlay(Capsule().stroke(Theme.line))
                    .padding(.bottom, 108)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showSidebar)
        .animation(.easeOut(duration: 0.2), value: store.toast)
    }

    // MARK: - نوار بالا

    private var topBar: some View {
        HStack(spacing: 8) {
            Button { store.newConversation() } label: {
                Image(systemName: "plus").font(.system(size: 18, weight: .semibold))
            }
            .buttonStyle(RoundButton(accent: true))

            Spacer(minLength: 4)
            modelMenu

            Button { showChatSettings = true } label: {
                Image(systemName: "slider.horizontal.3").font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(RoundButton())

            Button { withAnimation(.easeOut(duration: 0.24)) { showSidebar = true } } label: {
                Image(systemName: "line.3.horizontal").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(RoundButton())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Theme.bg2.opacity(0.78))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private var modelMenu: some View {
        Menu {
            if store.availableModels.isEmpty {
                Button("مدلی نیست — تنظیمات") { showSettings = true }
            } else {
                ForEach(store.availableModels, id: \.self) { m in
                    Button {
                        store.setModel(m)
                    } label: {
                        if store.activeConversation?.modelId == m {
                            Label(m, systemImage: "checkmark")
                        } else {
                            Text(m)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(store.activeConversation?.modelId ?? "مدل")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.field))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.line))
            .foregroundStyle(Theme.text)
        }
    }

    // MARK: - پیام‌ها

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let conv = store.activeConversation {
                        if conv.messages.isEmpty && !store.generating {
                            emptyState
                        }
                        ForEach(conv.messages) { m in
                            MessageBubble(role: m.role, text: m.content, meta: m.role == .assistant ? metaLine(m) : nil)
                        }
                        if store.generating {
                            MessageBubble(role: .assistant, text: store.streamText, meta: nil)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 16)
            }
            .onChange(of: store.conversations.count) { _ in scroll(proxy) }
            .onChange(of: store.streamText) { _ in scroll(proxy) }
            .onChange(of: store.activeId) { _ in scroll(proxy) }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("bottom", anchor: .bottom) }
    }

    private func metaLine(_ m: Message) -> String {
        var parts: [String] = []
        if let model = m.model { parts.append(model) }
        if let p = m.provider {
            parts.append(p + (m.keyLabel.map { " / " + $0 } ?? ""))
        }
        if let pt = m.promptTokens, let ct = m.completionTokens {
            parts.append("↑\(fmtTokens(pt)) ↓\(fmtTokens(ct))" + (m.estimate ? " (تخمین)" : "") + " · " + fmtCost(m.cost ?? 0))
        }
        return parts.joined(separator: " · ")
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [Theme.accent, Theme.mint, Theme.violet],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 66, height: 66)
                .shadow(color: Theme.accent.opacity(0.5), radius: 22, y: 10)

            Text("BalanceChat")
                .font(.system(size: 26, weight: .heavy))

            Text("چند پروایدر و چند کلید API اضافه کنید؛\nمصرف توکن خودکار بین‌شان بالانس می‌شود.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.dim)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            Button { showSettings = true } label: {
                Text("افزودن پروایدر")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Theme.brand))
                    .shadow(color: Theme.accent.opacity(0.4), radius: 16, y: 8)
            }
            .buttonStyle(Pressable())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 64)
    }

    // MARK: - کامپوزر

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("پیام…", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .font(.system(size: 15))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)

            Button {
                if store.generating {
                    store.stop()
                } else {
                    let v = draft
                    draft = ""
                    store.send(v)
                }
            } label: {
                Text(store.generating ? "توقف" : "ارسال")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(store.generating ? AnyShapeStyle(Theme.stop) : AnyShapeStyle(Theme.brand)))
                    .shadow(color: (store.generating ? Theme.danger : Theme.accent).opacity(0.35), radius: 14, y: 6)
            }
            .buttonStyle(Pressable())
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.bg2.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }
}

struct MessageBubble: View {
    let role: Message.Role
    let text: String
    var meta: String?

    var body: some View {
        VStack(alignment: role == .user ? .trailing : .leading, spacing: 5) {
            bubble
                .frame(maxWidth: .infinity, alignment: role == .user ? .trailing : .leading)

            if let meta, role == .assistant, !meta.isEmpty {
                Text(meta)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.dim)
                    .lineLimit(3)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var bubble: some View {
        Text(text.isEmpty ? "…" : text)
            .font(.system(size: 15))
            .foregroundStyle(role == .user ? Color.white : Theme.text)
            .multilineTextAlignment(role == .user ? .leading : .leading)
            .padding(.horizontal, 15)
            .padding(.vertical, 11)
            .background(shape.fill(fill))
            .overlay(shape.stroke(role == .assistant ? Theme.line : Color.clear))
            .textSelection(.enabled)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
    }

    private var fill: AnyShapeStyle {
        switch role {
        case .user: return AnyShapeStyle(Theme.brand)
        case .error: return AnyShapeStyle(Theme.danger.opacity(0.16))
        case .assistant: return AnyShapeStyle(Theme.card)
        }
    }
}
