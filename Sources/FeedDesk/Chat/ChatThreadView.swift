#if canImport(UIKit)
import FeedDeskCore
import SwiftUI
import UIKit

struct ChatThreadView: View {
    @ObservedObject var model: ChatThreadModel
    @ObservedObject var hub: ChatHub

    @State private var pinnedFirstId: String?
    @State private var isPinnedToBottom = false
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    private static let bottomId = "feeddesk.chat.bottom"

    var body: some View {
        VStack(spacing: 0) {
            ChatStatusLine(status: hub.status)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(appearance.surface)
            FeedDeskDivider()
            messages
            if model.canTalkToHuman(aiEnabled: hub.status?.isAIEnabled ?? false) {
                TalkToHumanBar(model: model)
            }
            ChatComposerView(model: model)
        }
        .background(appearance.background.ignoresSafeArea())
        .onAppear(perform: model.appear)
        .onDisappear(perform: model.disappear)
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if model.timeline.hasMoreBefore && isPinnedToBottom {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .onAppear {
                                pinnedFirstId = model.timeline.messages.first?.id
                                model.loadOlder()
                            }
                    }
                    if model.isLoadingInitial {
                        LoadingStateView()
                    } else if model.loadFailed {
                        ErrorStateView(error: nil) { Task { await model.loadInitial() } }
                    } else if model.timeline.isEmpty {
                        MessageStateView(symbol: "bubble.left.and.bubble.right", title: t("chat.empty.title"), message: t("chat.empty.message"))
                    }
                    let conversationStarts = model.timeline.conversationStartIds
                    ForEach(model.timeline.messages) { message in
                        if conversationStarts.contains(message.id) {
                            ConversationDivider(createdAt: message.createdAt)
                        }
                        ChatMessageRow(
                            message: message,
                            showsRead: message.id == model.timeline.lastReadOwnMessageId
                        )
                        .id(message.id)
                    }
                    ForEach(model.timeline.pending) { pending in
                        PendingMessageRow(
                            pending: pending,
                            retry: { model.retry(pending) },
                            discard: { model.discard(pending) }
                        )
                        .id(pending.id)
                    }
                    if let typing = hub.typing {
                        TypingIndicatorRow(typing: typing)
                    }
                    Color.clear
                        .frame(height: 1)
                        .id(Self.bottomId)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
            .simultaneousGesture(TapGesture().onEnded(dismissKeyboard))
            .onAppear {
                if !model.isLoadingInitial && !model.timeline.isEmpty { pinToBottom(proxy) }
            }
            .onChange(of: model.timeline.lastMessageId) { _ in scrollToBottom(proxy) }
            .onChange(of: model.timeline.pending.count) { _ in scrollToBottom(proxy) }
            .onChange(of: hub.typing) { _ in scrollToBottom(proxy) }
            .onChange(of: model.isLoadingInitial) { loading in
                if loading {
                    isPinnedToBottom = false
                } else {
                    pinToBottom(proxy)
                }
            }
            .onChange(of: model.timeline.messages.first?.id) { _ in
                guard let pinnedFirstId else { return }
                self.pinnedFirstId = nil
                proxy.scrollTo(pinnedFirstId, anchor: .top)
            }
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func pinToBottom(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo(Self.bottomId, anchor: .bottom)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                proxy.scrollTo(Self.bottomId, anchor: .bottom)
                if !model.isLoadingInitial { isPinnedToBottom = true }
            }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool = true) {
        guard pinnedFirstId == nil else { return }
        DispatchQueue.main.async {
            if animated {
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.bottomId, anchor: .bottom) }
            } else {
                proxy.scrollTo(Self.bottomId, anchor: .bottom)
            }
        }
    }
}

struct ChatStatusLine: View {
    let status: ChatStatus?

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        let online = status?.online ?? false
        VStack(alignment: .leading, spacing: 4) {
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
            if status?.isAIEnabled == true {
                Text(t("chat.ai.notice"))
                    .font(appearance.font(.caption))
                    .foregroundColor(appearance.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .opacity(status == nil ? 0 : 1)
        .accessibilityElement(children: .combine)
    }
}

private struct ConversationDivider: View {
    let createdAt: String

    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 10) {
            line
            if let day = FeedDeskFormatting.day(createdAt, locale: locale) {
                Text(day)
                    .font(appearance.font(.caption))
                    .foregroundColor(appearance.mutedText)
                    .fixedSize()
                line
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var line: some View {
        VStack { FeedDeskDivider() }
    }
}

struct ChatMessageRow: View {
    let message: ChatMessage
    let showsRead: Bool

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    @ObservedObject private var presenter = FeedDeskPresenter.shared

    var body: some View {
        if message.isSystem {
            if !systemText.isEmpty {
                systemRow
            }
        } else if actions.isEmpty {
            bubbleRow
        } else {
            VStack(alignment: .leading, spacing: 6) {
                bubbleRow
                ChatActionButtons(actions: actions) { action in
                    presenter.present(destination: .tab(action.tab), feedbackType: action.feedbackType)
                }
            }
        }
    }

    private var systemRow: some View {
        Text(systemText)
                .font(appearance.font(.footnote))
                .foregroundColor(appearance.mutedText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(appearance.subtleFill))
                .frame(maxWidth: .infinity)
                .accessibilityLabel(systemText)
    }

    private var actions: [ChatAction] {
        message.actions.filter { $0.isAvailable(in: presenter.availableTabs) }
    }

    private var hasBubbleContent: Bool {
        !(message.body ?? "").isEmpty || !message.attachments.isEmpty
    }

    private var isMine: Bool { message.sender == .endUser }

    private var systemText: String {
        switch message.systemEvent?.event {
        case "converted":
            return t(message.systemEvent?.type == "feature" ? "chat.converted.feature" : "chat.converted.bug")
        case "closed":
            return t("chat.closed")
        case "reopened":
            return t("chat.reopened")
        case "ai_handoff":
            return nonEmpty(message.body) ?? t("chat.ai.handedOff")
        default:
            break
        }
        return nonEmpty(message.body) ?? ""
    }

    private func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private var senderLabel: String {
        if isMine { return t("chat.you") }
        if message.isAI { return message.aiPersona ?? nonEmpty(message.senderName) ?? t("chat.ai.assistant") }
        return message.senderName ?? t("chat.team")
    }

    private var bubbleRow: some View {
        HStack(alignment: .bottom, spacing: 0) {
            if isMine { Spacer(minLength: 48) }
            VStack(alignment: isMine ? .trailing : .leading, spacing: 4) {
                if !isMine {
                    HStack(spacing: 6) {
                        Text(senderLabel)
                            .font(appearance.font(.caption).weight(.semibold))
                            .foregroundColor(appearance.mutedText)
                        if message.isAI {
                            AIBadge()
                        }
                    }
                }
                if hasBubbleContent {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(message.attachments) { attachment in
                        AttachmentThumbnail(attachment: attachment)
                    }
                    if let body = message.body, !body.isEmpty {
                        Text(MarkdownText.attributed(body))
                            .font(appearance.font(.body))
                            .foregroundColor(isMine ? appearance.onPrimary : appearance.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: appearance.radius(18), style: .continuous)
                        .fill(isMine ? appearance.primary : appearance.surface)
                )
                }
                HStack(spacing: 4) {
                    if let time = FeedDeskFormatting.time(message.createdAt, locale: locale) {
                        Text(time)
                    }
                    if showsRead {
                        Text("·")
                        Text(t("chat.read"))
                    }
                }
                .font(appearance.font(.caption2))
                .foregroundColor(appearance.mutedText)
            }
            if !isMine { Spacer(minLength: 48) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = message.isAI ? [senderLabel, t("chat.ai.badge")] : [senderLabel]
        if let body = message.body, !body.isEmpty { parts.append(body) }
        if !message.attachments.isEmpty { parts.append(t("chat.attach")) }
        if showsRead { parts.append(t("chat.read")) }
        return parts.joined(separator: ", ")
    }
}

struct ChatActionButtons: View {
    let actions: [ChatAction]
    let open: (ChatAction) -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(actions) { action in
                    Button { open(action) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: action.symbol)
                                .accessibilityHidden(true)
                            Text(t(action.titleKey))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.forward")
                                .font(appearance.font(.caption).weight(.semibold))
                                .accessibilityHidden(true)
                        }
                        .font(appearance.font(.subheadline).weight(.semibold))
                        .foregroundColor(appearance.primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous)
                                .stroke(appearance.primary.opacity(0.35), lineWidth: 1)
                                .background(
                                    RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous)
                                        .fill(appearance.surface)
                                )
                        )
                        .contentShape(RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t(action.titleKey))
                    .accessibilityAddTraits(.isButton)
                }
            }
            Spacer(minLength: 48)
        }
    }
}

extension ChatAction {
    var titleKey: String {
        switch self {
        case .tab(let tab): return tab.titleKey
        case .feedbackForm(let type): return type.titleKey
        }
    }

    var symbol: String {
        switch self {
        case .tab(let tab): return tab.symbolName
        case .feedbackForm(let type): return type.symbolName
        }
    }
}

private struct AttachmentThumbnail: View {
    @Environment(\.feedDeskAppearance) private var appearance

    let attachment: ChatAttachment

    var body: some View {
        if attachment.isImage, let url = attachment.url.flatMap(URL.init(string:)) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    Image(systemName: "photo").foregroundColor(appearance.mutedText)
                default:
                    ProgressView()
                }
            }
            .frame(width: 200, height: thumbnailHeight)
            .clipShape(RoundedRectangle(cornerRadius: appearance.radius(12), style: .continuous))
            .accessibilityHidden(true)
        } else if let url = attachment.url.flatMap(URL.init(string:)) {
            Link(destination: url) {
                Label(attachment.fileName ?? "PDF", systemImage: "doc.richtext")
                    .font(appearance.font(.subheadline).weight(.semibold))
                    .lineLimit(2)
            }
        } else {
            Label(attachment.fileName ?? "PDF", systemImage: "doc.richtext")
                .font(appearance.font(.subheadline))
        }
    }

    private var thumbnailHeight: CGFloat {
        guard let width = attachment.width, let height = attachment.height, width > 0 else { return 160 }
        return min(280, max(90, 200 * CGFloat(height) / CGFloat(width)))
    }
}

private struct PendingMessageRow: View {
    let pending: PendingChatMessage
    let retry: () -> Void
    let discard: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    if pending.imageCount > 0 {
                        Label("\(pending.imageCount)", systemImage: "photo")
                            .font(appearance.font(.caption))
                            .foregroundColor(appearance.onPrimary.opacity(0.9))
                    }
                    if !pending.body.isEmpty {
                        Text(pending.body)
                            .font(appearance.font(.body))
                            .foregroundColor(appearance.onPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: appearance.radius(18), style: .continuous).fill(appearance.primary.opacity(0.6)))
                if pending.failed {
                    HStack(spacing: 12) {
                        Button(t("action.retry"), action: retry)
                        Button(t("action.cancel"), role: .destructive, action: discard)
                    }
                    .font(appearance.font(.caption).weight(.semibold))
                    .buttonStyle(.borderless)
                } else {
                    Text(t("action.sending"))
                        .font(appearance.font(.caption2))
                        .foregroundColor(appearance.mutedText)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct TypingIndicatorRow: View {
    let typing: ChatTypingIndicator

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack {
            Text(label)
                .font(appearance.font(.footnote).italic())
                .foregroundColor(appearance.mutedText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(appearance.surface))
            Spacer()
        }
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var label: String {
        if typing.isAI {
            return t("chat.typing", ["name": typing.name.isEmpty ? t("chat.ai.assistant") : typing.name])
        }
        return typing.name.isEmpty ? t("chat.typingTeam") : t("chat.typing", ["name": typing.name])
    }
}

private struct AIBadge: View {
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        Text(t("chat.ai.badge"))
            .font(appearance.font(.caption2).weight(.bold))
            .foregroundColor(appearance.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(appearance.primary.opacity(0.12)))
            .fixedSize()
    }
}

private struct TalkToHumanBar: View {
    @ObservedObject var model: ChatThreadModel

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(spacing: 6) {
            Button(action: model.talkToHuman) {
                    HStack(spacing: 8) {
                        if model.isHandingOff {
                            ProgressView()
                        } else {
                            Image(systemName: "person.fill")
                                .accessibilityHidden(true)
                        }
                        Text(t("chat.ai.talkToHuman"))
                    }
                    .font(appearance.font(.subheadline).weight(.semibold))
                    .foregroundColor(appearance.primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(minHeight: 44)
                    .background(
                        Capsule()
                            .stroke(appearance.primary.opacity(0.35), lineWidth: 1)
                            .background(Capsule().fill(appearance.surface))
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(model.isHandingOff)
                .accessibilityLabel(t("chat.ai.talkToHuman"))
            if model.handoffFailed {
                Text(t("error.generic"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }
}
#endif
