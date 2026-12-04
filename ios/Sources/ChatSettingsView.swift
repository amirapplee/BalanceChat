import SwiftUI

struct ChatSettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let conv = store.activeConversation {
                    Form {
                        Section("گفتگو") {
                            TextField("عنوان", text: store.conversationBinding(conv.id).title)
                        }

                        Section {
                            TextField("مثلا gpt-4o-mini", text: modelBinding(conv))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .environment(\.layoutDirection, .leftToRight)
                        } header: {
                            Text("مدل (دستی)")
                        } footer: {
                            Text("اگر همین شناسه را چند پروایدر سرو کند، مصرف بین همه‌شان بالانس می‌شود.")
                        }

                        Section("System Prompt") {
                            TextEditor(text: store.conversationBinding(conv.id).system)
                                .frame(minHeight: 96)
                        }

                        Section("پارامترها") {
                            HStack {
                                Text("دما")
                                Spacer()
                                TextField("پیش‌فرض", text: Binding(
                                    get: { store.conversationBinding(conv.id).wrappedValue.temperature.map { String($0) } ?? "" },
                                    set: { store.conversationBinding(conv.id).wrappedValue.temperature = Double($0) }))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                            }
                            HStack {
                                Text("حداکثر توکن")
                                Spacer()
                                TextField("پیش‌فرض", text: Binding(
                                    get: { store.conversationBinding(conv.id).wrappedValue.maxTokens.map { String($0) } ?? "" },
                                    set: { store.conversationBinding(conv.id).wrappedValue.maxTokens = Int($0) }))
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 90)
                            }
                        }

                        Section {
                            Text("توکن‌های این گفتگو: \(fmtTokens(conv.usedTokens)) · هزینه: \(fmtCost(conv.totalCost))")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.dim)
                            Button(role: .destructive) {
                                store.deleteConversation(conv.id)
                                dismiss()
                            } label: {
                                Text("حذف گفتگو")
                            }
                        }
                    }
                } else {
                    Text("گفتگویی انتخاب نشده").foregroundStyle(Theme.dim)
                }
            }
            .navigationTitle("تنظیمات گفتگو")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("بستن") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func modelBinding(_ conv: Conversation) -> Binding<String> {
        Binding(get: { store.conversationBinding(conv.id).wrappedValue.modelId ?? "" },
                set: { store.conversationBinding(conv.id).wrappedValue.modelId = $0.isEmpty ? nil : $0 })
    }
}
