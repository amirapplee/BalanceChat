import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var store: Store
    @Binding var show: Bool
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("گفتگوها").font(.system(size: 18, weight: .heavy))
                Spacer()
                Button { withAnimation(.easeOut(duration: 0.2)) { show = false } } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                }
                .foregroundStyle(Theme.dim)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.field))
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(store.conversations) { c in
                        HStack(spacing: 8) {
                            Text(c.title.isEmpty ? "گفتگوی جدید" : c.title)
                                .font(.system(size: 14))
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Button { store.deleteConversation(c.id) } label: {
                                Image(systemName: "trash").font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(Theme.dim)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(c.id == store.activeId ? Theme.accent.opacity(0.16) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(c.id == store.activeId ? Theme.accent.opacity(0.3) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.activeId = c.id
                            withAnimation(.easeOut(duration: 0.2)) { show = false }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }

            Rectangle().fill(Theme.line).frame(height: 1)

            VStack(alignment: .leading, spacing: 11) {
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.dim)
                    .lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    withAnimation(.easeOut(duration: 0.2)) { show = false }
                    showSettings = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "gearshape").font(.system(size: 13))
                        Text("تنظیمات و پروایدرها").font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Theme.text)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.field))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line))
                }
                .buttonStyle(Pressable())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
        .frame(width: 320)
        .frame(maxHeight: .infinity)
        .background(LinearGradient(colors: [Theme.bg2, Theme.bg], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .leading) { Rectangle().fill(Theme.line).frame(width: 1) }
        .ignoresSafeArea()
    }

    private var summary: String {
        let strategy = store.settings.strategy == "round_robin" ? "استراتژی: نوبتی" : "استراتژی: کم‌مصرف‌ترین کلید"
        let failover = store.settings.failover ? " + جابجایی در خطا" : ""
        return "مصرف کل: \(fmtTokens(store.totalTokens)) توکن در \(store.totalRequests) درخواست\n" + strategy + failover
    }
}
