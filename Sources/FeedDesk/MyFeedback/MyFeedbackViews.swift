#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct MyFeedbackListView: View {
    @StateObject private var resource: RemoteResource<[MyFeedbackItem]>
    let makeDetail: (String) -> RemoteResource<MyFeedbackDetail>

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    init(service: MyFeedbackServicing, makeDetail: @escaping (String) -> RemoteResource<MyFeedbackDetail>) {
        _resource = StateObject(wrappedValue: RemoteResource { try await service.list() })
        self.makeDetail = makeDetail
    }

    var body: some View {
        List {
            switch resource.phase {
            case .idle, .loading:
                LoadingStateView()
                    .accessibilityLabel(t("common.loading"))
                    .listRowBackground(Color.clear)
            case .failed(let error):
                ErrorStateView(error: error) { Task { await resource.reload() } }
                    .listRowBackground(Color.clear)
            case .loaded(let items):
                if items.isEmpty {
                    MessageStateView(symbol: "tray", title: nil, message: t("myFeedback.empty"))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(items) { item in
                        NavigationLink(destination: MyFeedbackDetailView(resource: makeDetail(item.id))) {
                            MyFeedbackRow(item: item)
                        }
                        .listRowBackground(appearance.rowSurface)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .feedDeskListBackground()
        .refreshable { await resource.reload() }
        .task { await resource.loadIfNeeded() }
        .navigationTitle(t("myFeedback.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct MyFeedbackRow: View {
    let item: MyFeedbackItem

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let type = item.type.flatMap(FeedbackType.init(rawValue:)) {
                    Image(systemName: type.symbolName)
                        .foregroundColor(appearance.mutedText)
                        .accessibilityLabel(t(type.titleKey))
                }
                Text(item.title?.isEmpty == false ? item.title! : (item.preview ?? ""))
                    .font(appearance.font(.headline))
                    .feedDeskTextColor()
                    .lineLimit(2)
            }
            if item.title?.isEmpty == false, let preview = item.preview, !preview.isEmpty {
                Text(preview)
                    .font(appearance.font(.subheadline))
                    .foregroundColor(appearance.mutedText)
                    .lineLimit(2)
            }
            HStack(spacing: 8) {
                StatusChip(text: t.status(item.status), color: FeedDeskFormatting.statusColor(item.status))
                if let replies = item.replyCount, replies > 0 {
                    Label(t("myFeedback.replies", ["count": String(replies)]), systemImage: "bubble.left")
                        .font(appearance.font(.caption))
                        .foregroundColor(appearance.mutedText)
                }
                Spacer(minLength: 0)
                if let date = FeedDeskFormatting.relative(item.createdAt, locale: locale) {
                    Text(date)
                        .font(appearance.font(.caption))
                        .foregroundColor(appearance.mutedText)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct MyFeedbackDetailView: View {
    @StateObject private var resource: RemoteResource<MyFeedbackDetail>

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance
    @Environment(\.locale) private var locale

    init(resource: RemoteResource<MyFeedbackDetail>) {
        _resource = StateObject(wrappedValue: resource)
    }

    var body: some View {
        ScrollView {
            switch resource.phase {
            case .idle, .loading:
                LoadingStateView()
                    .accessibilityLabel(t("common.loading"))
            case .failed(let error):
                ErrorStateView(error: error) { Task { await resource.reload() } }
            case .loaded(let detail):
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = detail.title, !title.isEmpty {
                            Text(title)
                                .font(appearance.font(.title3).weight(.bold))
                                .feedDeskTextColor()
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                        }
                        HStack(spacing: 8) {
                            StatusChip(text: t.status(detail.status), color: FeedDeskFormatting.statusColor(detail.status))
                            if let roadmap = detail.roadmapItem, let status = roadmap.status {
                                StatusChip(text: t.status(status), color: FeedDeskFormatting.statusColor(status))
                            }
                            if let date = FeedDeskFormatting.day(detail.createdAt, locale: locale) {
                                Text(date)
                                    .font(appearance.font(.caption))
                                    .foregroundColor(appearance.mutedText)
                            }
                        }
                    }
                    if let message = detail.message, !message.isEmpty {
                        Text(message)
                            .font(appearance.font(.body))
                            .feedDeskTextColor()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    let replies = detail.comments.filter(\.fromTeam)
                    if !replies.isEmpty {
                        Text(t("board.teamReply"))
                            .font(appearance.font(.headline))
                            .feedDeskTextColor()
                            .accessibilityAddTraits(.isHeader)
                        ForEach(replies) { reply in
                            TeamReplyView(reply: reply)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(appearance.background.ignoresSafeArea())
        .navigationTitle(t("myFeedback.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await resource.loadIfNeeded() }
    }
}
#endif
