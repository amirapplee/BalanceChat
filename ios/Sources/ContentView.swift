import SwiftUI
import PhotosUI
import PDFKit
import UniformTypeIdentifiers
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var dictation = Dictation()

    @State private var showSidebar = false
    @State private var showSettings = false
    @State private var showChatSettings = false
    @State private var draft = ""
    @State private var pendingImages: [String] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var importingFile = false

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
            VStack(spacing: 8) {
                if let status = store.toolStatus {
                    HStack(spacing: 8) {
                        ProgressView().tint(Theme.accent)
                        Text(status).font(.system(size: 12)).foregroundStyle(Theme.dim)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.bg2.opacity(0.95)))
                    .overlay(Capsule().stroke(Theme.line))
                }
                if let ask = store.pendingTool {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("اجرای ابزار: \(ask.name)")
                            .font(.system(size: 13, weight: .bold))
                        Text(ask.arguments)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.dim)
                            .lineLimit(5)
                            .environment(\.layoutDirection, .leftToRight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        HStack(spacing: 8) {
                            Button {
                                store.resolveApproval(true)
                            } label: {
                                Text("اجرا")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 20).padding(.vertical, 9)
                                    .background(Capsule().fill(Theme.brand))
                            }
                            .buttonStyle(Pressable())
                            Button {
                                store.resolveApproval(false)
                            } label: {
                                Text("رد")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Theme.danger)
                                    .padding(.horizontal, 18).padding(.vertical, 9)
                                    .background(Capsule().fill(Theme.danger.opacity(0.12)))
                            }
                            .buttonStyle(Pressable())
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.bg2))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Theme.mint.opacity(0.4)))
                    .padding(.horizontal, 12)
                }
                if let t = store.toast {
                    Text(t)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Theme.bg2))
                        .overlay(Capsule().stroke(Theme.line))
                        .transition(.opacity)
                }
            }
            .padding(.bottom, 118)
            .transition(.opacity)
        }
        .alert("خطا", isPresented: Binding(get: { dictation.error != nil },
                                         set: { if !$0 { dictation.error = nil } })) {
            Button("باشه", role: .cancel) {}
        } message: {
            Text(dictation.error ?? "")
        }
        .animation(.easeOut(duration: 0.2), value: showSidebar)
        .animation(.easeOut(duration: 0.2), value: store.toast)
        .animation(.easeOut(duration: 0.2), value: pendingImages.count)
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

            Button { store.toggleAgent() } label: {
                Image(systemName: "sparkles").font(.system(size: 16, weight: .semibold))
            }
            .buttonStyle(RoundButton(accent: store.activeConversation?.agentEnabled == true))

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
                        ForEach(conv.messages.indices, id: \.self) { idx in
                            let m = conv.messages[idx]
                            if m.role == .tool {
                                if idx == 0 || conv.messages[idx - 1].role != .tool {
                                    StepsCard(steps: Array(conv.messages[idx...].prefix { $0.role == .tool }))
                                }
                            } else {
                                MessageBubble(role: m.role, text: m.content,
                                              meta: m.role == .assistant ? metaLine(m) : nil,
                                              images: m.images, toolName: m.toolName)
                            }
                        }
                        if store.generating {
                            MessageBubble(role: .assistant, text: store.streamText)
                        }
                        if !store.generating, conv.messages.last?.role == .assistant {
                            HStack {
                                Spacer(minLength: 0)
                                Button { store.regenerate() } label: {
                                    Label("دوباره", systemImage: "arrow.clockwise")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(Theme.dim)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(Theme.field))
                                        .overlay(Capsule().stroke(Theme.line))
                                }
                                .buttonStyle(Pressable())
                            }
                            .frame(maxWidth: .infinity)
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
            Image("AppLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 74, height: 74)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Theme.accent.opacity(0.45), radius: 22, y: 10)

            Text("BalanceChat")
                .font(.system(size: 26, weight: .heavy))

            Text("چند پروایدر و چند کلید API اضافه کنید؛\nمصرف توکن خودکار بین‌شان بالانس می‌شود.\nعکس/فایل بفرستید یا با میکروفون حرف بزنید.")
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
        VStack(spacing: 8) {
            if !pendingImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pendingImages.indices, id: \.self) { i in
                            ZStack(alignment: .topTrailing) {
                                if let img = decodeImage(pendingImages[i]) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 62, height: 62)
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                Button {
                                    pendingImages.remove(at: i)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 16))
                                        .symbolRenderingMode(.palette)
                                        .foregroundStyle(.white, Color.black.opacity(0.65))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                }
            }

            HStack(alignment: .bottom, spacing: 4) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .images) {
                    Image(systemName: "paperclip")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 36, height: 38)
                }
                .onChange(of: pickerItems) { items in loadImages(items) }

                Button { importingFile = true } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 34, height: 38)
                }
                .foregroundStyle(Theme.dim)

                TextField("پیام…", text: $draft, axis: .vertical)
                    .lineLimit(1...6)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 11)

                Button {
                    dictation.toggle { text in draft = text }
                } label: {
                    Image(systemName: dictation.listening ? "mic.fill" : "mic")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(dictation.listening ? Theme.danger : Theme.dim)
                        .frame(width: 34, height: 38)
                }

                Button {
                    if store.generating {
                        store.stop()
                    } else {
                        let v = draft
                        let imgs = pendingImages
                        draft = ""
                        pendingImages = []
                        store.send(v, images: imgs)
                    }
                } label: {
                    Text(store.generating ? "توقف" : "ارسال")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(store.generating ? AnyShapeStyle(Theme.stop) : AnyShapeStyle(Theme.brand)))
                        .shadow(color: (store.generating ? Theme.danger : Theme.accent).opacity(0.35), radius: 14, y: 6)
                }
                .buttonStyle(Pressable())
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.bg2.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Theme.line))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        .fileImporter(isPresented: $importingFile,
                      allowedContentTypes: [.plainText, .json, .pdf],
                      allowsMultipleSelection: false) { result in
            handleFile(result)
        }
    }

    // MARK: - کمکی‌ها

    private func loadImages(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            var loaded: [String] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    let jpeg = image.jpegData(compressionQuality: 0.7) ?? data
                    if jpeg.count > 2_500_000 {
                        store.setToast("عکس بزرگ‌تر از ۲.۵ مگابایت رد شد")
                    } else {
                        loaded.append("data:image/jpeg;base64," + jpeg.base64EncodedString())
                    }
                }
            }
            pendingImages.append(contentsOf: loaded)
            pickerItems = []
        }
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if url.pathExtension.lowercased() == "pdf",
           let doc = PDFDocument(url: url), let text = doc.string, !text.isEmpty {
            appendText(text)
            return
        }
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            appendText(text)
        } else {
            store.setToast("خواندن فایل ناموفق بود")
        }
    }

    private func appendText(_ text: String) {
        let clipped = text.count > 20000 ? String(text.prefix(20000)) : text
        draft += (draft.isEmpty ? "" : "\n") + clipped
    }

    private func decodeImage(_ dataURL: String) -> UIImage? {
        guard let range = dataURL.range(of: "base64,") else { return nil }
        let b64 = String(dataURL[range.upperBound...])
        guard let data = Data(base64Encoded: b64) else { return nil }
        return UIImage(data: data)
    }
}

struct MessageBubble: View {
    let role: Message.Role
    let text: String
    var meta: String? = nil
    var images: [String] = []
    var toolName: String? = nil

    var body: some View {
        VStack(alignment: role == .user ? .trailing : .leading, spacing: 5) {
            if role == .tool {
                HStack(spacing: 6) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.mint)
                    Text(toolName ?? "ابزار")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !images.isEmpty {
                HStack(spacing: 6) {
                    ForEach(images.indices, id: \.self) { i in
                        if let img = decodeImage(images[i]) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 92, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: role == .user ? .trailing : .leading)
            }

            Text(text.isEmpty ? "…" : text)
                .font(.system(size: 15))
                .foregroundStyle(role == .user ? Color.white : Theme.text)
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .background(shape.fill(fill))
                .overlay(shape.stroke(role == .assistant ? Theme.line : Color.clear))
                .textSelection(.enabled)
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

    private func decodeImage(_ dataURL: String) -> UIImage? {
        guard let range = dataURL.range(of: "base64,") else { return nil }
        let b64 = String(dataURL[range.upperBound...])
        guard let data = Data(base64Encoded: b64) else { return nil }
        return UIImage(data: data)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
    }

    private var fill: AnyShapeStyle {
        switch role {
        case .user: return AnyShapeStyle(Theme.brand)
        case .error: return AnyShapeStyle(Theme.danger.opacity(0.16))
        case .tool: return AnyShapeStyle(Theme.mint.opacity(0.1))
        case .assistant: return AnyShapeStyle(Theme.card)
        }
    }
}



/// مرحله‌های ایجنت زیر هر کار، مرحله‌به‌مرحله (باز/بسته)
struct StepsCard: View {
    let steps: [Message]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                    Text("\(steps.count) مرحله")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.mint)
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.dim)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(Pressable())

            if open {
                ForEach(steps) { s in
                    HStack(alignment: .top, spacing: 8) {
                        Rectangle().fill(Theme.mint.opacity(0.35)).frame(width: 2)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s.toolName ?? "ابزار")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.text)
                            if let a = s.toolArgs, !a.isEmpty {
                                Text(a)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(Theme.dim)
                                    .lineLimit(2)
                                    .environment(\.layoutDirection, .leftToRight)
                            }
                            Text(s.content)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.dim)
                                .lineLimit(6)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.bg2.opacity(0.7)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
