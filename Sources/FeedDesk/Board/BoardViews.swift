#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct BoardView: View {
    @ObservedObject var model: BoardModel
    @ObservedObject var navigator: FeedDeskNavigator
    let makeDetail: (String, BoardItem?) -> BoardDetailModel
    let makeNewRequest: () -> NewRequestModel

    @State private var openedItemId: String?
    @State private var showsNewRequest = false
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        List {
            Section {
                header
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            content
        }
        .listStyle(.insetGrouped)
        .feedDeskListBackground()
        .refreshable { await model.reload() }
        .task { await model.loadIfNeeded() }
        .background(
            NavigationLink(
                destination: detailDestination,
                isActive: Binding(get: { openedItemId != nil }, set: { if !$0 { openedItemId = nil } })
            ) { EmptyView() }
            .hidden()
        )
        .background(
            NavigationLink(destination: newRequestDestination, isActive: $showsNewRequest) { EmptyView() }
                .hidden()
        )
        .onAppear(perform: consumeRequest)
        .onChange(of: navigator.boardItemRequest) { _ in consumeRequest() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t("board.title"))
                    .font(appearance.font(.title3).weight(.bold))
                    .feedDeskTextColor()
                    .accessibilityAddTraits(.isHeader)
                Text(t("board.subtitle"))
                    .font(appearance.font(.subheadline))
                    .foregroundColor(appearance.mutedText)
            }
            SearchField(placeholder: t("board.search"), text: $model.query)
            HStack(spacing: 12) {
                Picker(t("board.title"), selection: $model.sort) {
                    Text(t("board.sort.votes")).tag(BoardSort.votes)
                    Text(t("board.sort.newest")).tag(BoardSort.newest)
                }
                .pickerStyle(.segmented)
                Button {
                    showsNewRequest = true
                } label: {
                    Label(t("board.new"), systemImage: "plus")
                        .font(appearance.font(.subheadline).weight(.semibold))
                        .foregroundColor(appearance.onPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(appearance.primary))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(t("board.new"))
            }
            if model.voteFailed {
                Text(t("error.generic"))
                    .font(appearance.font(.footnote))
                    .foregroundColor(.red)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isLoading && model.state.items.isEmpty {
            LoadingStateView()
                .listRowBackground(Color.clear)
        } else if let failure = model.failure, model.state.items.isEmpty {
            ErrorStateView(error: failure) { Task { await model.reload() } }
                .listRowBackground(Color.clear)
        } else if model.state.items.isEmpty {
            MessageStateView(symbol: "lightbulb", title: t("board.empty.title"), message: t("board.empty.message"))
                .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(model.state.items) { item in
                    Button {
                        openedItemId = item.id
                    } label: {
                        BoardRow(item: item) { model.toggleVote(id: item.id) }
                    }
                    .buttonStyle(.plain)
                    .onAppear { model.loadMoreIfNeeded(after: item) }
                }
                if model.isLoadingMore {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .listRowBackground(appearance.rowSurface)
        }
    }

    @ViewBuilder
    private var detailDestination: some View {
        if let id = openedItemId {
            BoardDetailView(model: makeDetail(id, model.state.item(id: id)))
        }
    }

    private var newRequestDestination: some View {
        NewRequestView(model: makeNewRequest()) {
            showsNewRequest = false
            Task { await model.didCreateRequest() }
        }
    }

    private func consumeRequest() {
        guard let id = navigator.boardItemRequest else { return }
        navigator.boardItemRequest = nil
        openedItemId = id
    }
}

struct SearchField: View {
    let placeholder: String
    @Binding var text: String

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(appearance.mutedText)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .feedDeskTextColor()
                .disableAutocorrection(true)
                .submitLabel(.search)
                .accessibilityLabel(placeholder)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(appearance.mutedText)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(t("action.cancel"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: appearance.radius(10), style: .continuous).fill(appearance.subtleFill))
    }
}

struct BoardRow: View {
    let item: BoardItem
    let onVote: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VoteButton(item: item, action: onVote)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(appearance.font(.headline))
                    .foregroundColor(appearance.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let description = item.description, !description.isEmpty {
                    Text(MarkdownText.attributed(description))
                        .font(appearance.font(.subheadline))
                        .foregroundColor(appearance.mutedText)
                        .lineLimit(3)
                }
                HStack(spacing: 8) {
                    StatusChip(text: t.status(item.status), color: FeedDeskFormatting.statusColor(item.status))
                    if item.commentCount > 0 {
                        Label(t("board.comments", ["count": String(item.commentCount)]), systemImage: "bubble.left")
                            .font(appearance.font(.caption))
                            .foregroundColor(appearance.mutedText)
                    }
                    if item.mine {
                        Text(t("board.mine"))
                            .font(appearance.font(.caption))
                            .foregroundColor(appearance.mutedText)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }
}

struct VoteButton: View {
    let item: BoardItem
    let action: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    private var isLocked: Bool { item.voted && !item.canUnvote }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: item.voted ? "arrowtriangle.up.fill" : "arrowtriangle.up")
                    .font(appearance.font(.footnote).weight(.bold))
                Text("\(item.voteCount)")
                    .font(appearance.font(.subheadline).weight(.bold))
                    .monospacedDigit()
            }
            .foregroundColor(item.voted ? appearance.onPrimary : appearance.primary)
            .frame(minWidth: 48, minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: appearance.radius(12), style: .continuous)
                    .fill(item.voted ? appearance.primary : appearance.primary.opacity(0.1))
            )
        }
        .buttonStyle(.borderless)
        .disabled(isLocked)
        .opacity(isLocked ? 0.85 : 1)
        .accessibilityLabel(item.voted ? t("board.voted") : t("board.vote"))
        .accessibilityValue(t("board.votes", ["count": String(item.voteCount)]))
        .accessibilityHint(isLocked ? t("board.mine") : "")
        .accessibilityAddTraits(item.voted ? .isSelected : [])
    }
}

struct BoardDetailView: View {
    @StateObject var model: BoardDetailModel

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    init(model: BoardDetailModel) {
        _model = StateObject(wrappedValue: model)
    }

    var body: some View {
        ScrollView {
            if let detail = model.detail {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 14) {
                        VoteButton(item: detail.item, action: model.toggleVote)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(detail.item.title)
                                .font(appearance.font(.title3).weight(.bold))
                                .feedDeskTextColor()
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            HStack(spacing: 8) {
                                StatusChip(text: t.status(detail.item.status), color: FeedDeskFormatting.statusColor(detail.item.status))
                                Text(t("board.votes", ["count": String(detail.item.voteCount)]))
                                    .font(appearance.font(.caption))
                                    .foregroundColor(appearance.mutedText)
                            }
                            if detail.item.mine {
                                Text(t("board.mine"))
                                    .font(appearance.font(.caption))
                                    .foregroundColor(appearance.mutedText)
                            }
                        }
                    }
                    if model.voteFailed {
                        Text(t("error.generic"))
                            .font(appearance.font(.footnote))
                            .foregroundColor(.red)
                    }
                    if let description = detail.item.description, !description.isEmpty {
                        Text(MarkdownText.attributed(description))
                            .font(appearance.font(.body))
                            .feedDeskTextColor()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !detail.teamReplies.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(t("board.teamReply"))
                                .font(appearance.font(.headline))
                                .feedDeskTextColor()
                                .accessibilityAddTraits(.isHeader)
                            ForEach(detail.teamReplies) { reply in
                                TeamReplyView(reply: reply)
                            }
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let failure = model.failure {
                ErrorStateView(error: failure) { Task { await model.load() } }
            } else {
                LoadingStateView()
            }
        }
        .background(appearance.background.ignoresSafeArea())
        .navigationTitle(t("board.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }
}

struct TeamReplyView: View {
    let reply: BoardComment

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(appearance.primary)
                    .accessibilityHidden(true)
                Text(reply.authorName ?? t("chat.team"))
                    .font(appearance.font(.subheadline).weight(.semibold))
                    .feedDeskTextColor()
                Spacer(minLength: 0)
                if let date = FeedDeskFormatting.relative(reply.createdAt, locale: locale) {
                    Text(date)
                        .font(appearance.font(.caption))
                        .foregroundColor(appearance.mutedText)
                }
            }
            Text(MarkdownText.attributed(reply.body))
                .font(appearance.font(.body))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: appearance.radius(14), style: .continuous).fill(appearance.surface))
        .accessibilityElement(children: .combine)
    }
}

struct NewRequestView: View {
    @StateObject var model: NewRequestModel
    let onCreated: () -> Void

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @FocusState private var focused: Bool

    init(model: NewRequestModel, onCreated: @escaping () -> Void) {
        _model = StateObject(wrappedValue: model)
        self.onCreated = onCreated
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: t("form.title.label"))
                    TextField(t("form.title.placeholder"), text: $model.title)
                        .focused($focused)
                        .modifier(FieldBackground(isInvalid: model.showsTitleError))
                        .accessibilityLabel(t("form.title.label"))
                }
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: t("form.message.label"))
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $model.message)
                            .frame(minHeight: 140)
                            .accessibilityLabel(t("form.message.label"))
                        if model.message.isEmpty {
                            Text(t("form.message.placeholder.feature"))
                                .foregroundColor(appearance.mutedText(or: Color(.placeholderText)))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 8)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .modifier(FieldBackground())
                }
                if model.showsTitleError {
                    Text(t("form.message.required"))
                        .font(appearance.font(.footnote))
                        .foregroundColor(.red)
                }
                if let failure = model.failure {
                    Text(t(failure == .offline ? "error.offline" : "error.generic"))
                        .font(appearance.font(.footnote))
                        .foregroundColor(.red)
                }
                PrimaryButton(title: model.isSending ? t("action.sending") : t("action.send"), isLoading: model.isSending) {
                    focused = false
                    Task {
                        if await model.submit() {
                            onCreated()
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(appearance.background.ignoresSafeArea())
        .navigationTitle(t("board.new"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focused = true }
    }
}

extension Localizer {
    func status(_ status: String) -> String {
        let key = FeedDeskFormatting.statusKey(status)
        let text = self(key)
        return text == key ? status : text
    }
}
#endif
