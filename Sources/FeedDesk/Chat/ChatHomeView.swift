#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct ChatHomeView: View {
    @ObservedObject var hub: ChatHub
    @ObservedObject var navigator: FeedDeskNavigator
    let makeThread: (String?) -> ChatThreadModel

    @State private var openedThread: OpenedThread?
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    private struct OpenedThread: Identifiable {
        let id = UUID()
        let conversationId: String?
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    ChatStatusLine(status: hub.status)
                    PrimaryButton(title: t("chat.new"), isLoading: false) {
                        openedThread = OpenedThread(conversationId: nil)
                    }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            if !hub.hasLoadedConversations {
                LoadingStateView().listRowBackground(Color.clear)
            } else if hub.conversations.isEmpty {
                MessageStateView(symbol: "bubble.left.and.bubble.right", title: t("chat.empty.title"), message: t("chat.empty.message"))
                    .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(hub.conversations) { conversation in
                        Button {
                            openedThread = OpenedThread(conversationId: conversation.id)
                        } label: {
                            ConversationRow(conversation: conversation, isTyping: hub.typing[conversation.id] != nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowBackground(appearance.rowSurface)
            }
        }
        .listStyle(.insetGrouped)
        .feedDeskListBackground()
        .refreshable { await hub.refresh() }
        .task { await hub.refresh() }
        .background(
            NavigationLink(
                destination: threadDestination,
                isActive: Binding(get: { openedThread != nil }, set: { if !$0 { openedThread = nil } })
            ) { EmptyView() }
            .hidden()
        )
        .onAppear(perform: consumeRequest)
        .onChange(of: navigator.conversationRequest) { _ in consumeRequest() }
    }

    @ViewBuilder
    private var threadDestination: some View {
        if let openedThread {
            ChatThreadView(model: makeThread(openedThread.conversationId), hub: hub)
                .id(openedThread.id)
        }
    }

    private func consumeRequest() {
        guard let request = navigator.conversationRequest else { return }
        navigator.conversationRequest = nil
        openedThread = OpenedThread(conversationId: request.conversationId)
    }
}

struct ChatStatusLine: View {
    let status: ChatStatus?

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        let online = status?.online ?? false
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle()
                .fill(online ? Color.green : Color.gray)
                .frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(t(online ? "chat.subtitle.online" : "chat.subtitle.offline"))
                .font(appearance.font(.subheadline))
                .foregroundColor(appearance.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opacity(status == nil ? 0 : 1)
        .accessibilityElement(children: .combine)
    }
}

private struct ConversationRow: View {
    let conversation: ConversationSummary
    let isTyping: Bool

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: conversation.isClosed ? "checkmark.bubble" : "bubble.left.and.bubble.right.fill")
                .font(appearance.font(.title3))
                .foregroundColor(appearance.primary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(appearance.primary.opacity(0.12)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(conversation.subject ?? t("chat.title"))
                        .font(appearance.font(.headline))
                        .feedDeskTextColor()
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let time = FeedDeskFormatting.relative(conversation.lastMessageAt ?? conversation.createdAt, locale: locale) {
                        Text(time)
                            .font(appearance.font(.caption))
                            .foregroundColor(appearance.mutedText)
                    }
                }
                HStack {
                    Text(isTyping ? t("chat.typingTeam") : (conversation.lastMessagePreview ?? ""))
                        .font(appearance.font(.subheadline))
                        .foregroundColor(isTyping ? appearance.primary : appearance.mutedText)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if conversation.unread > 0 {
                        Text("\(conversation.unread)")
                            .font(appearance.font(.caption).weight(.bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(appearance.accent))
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif
