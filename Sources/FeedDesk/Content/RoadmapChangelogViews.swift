#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct RoadmapView: View {
    @ObservedObject var resource: RemoteResource<RoadmapBoard>

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        List {
            switch resource.phase {
            case .idle, .loading:
                LoadingStateView().listRowBackground(Color.clear)
            case .failed(let error):
                ErrorStateView(error: error) { Task { await resource.reload() } }
                    .listRowBackground(Color.clear)
            case .loaded(let board):
                if board.isEmpty {
                    MessageStateView(symbol: "map", title: nil, message: t("roadmap.empty"))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(board.orderedColumns) { column in
                        Section {
                            if column.items.isEmpty {
                                Text("—")
                                    .foregroundColor(appearance.mutedText)
                                    .accessibilityHidden(true)
                                    .listRowBackground(appearance.rowSurface)
                            }
                            ForEach(column.items) { item in
                                RoadmapRow(item: item)
                                    .listRowBackground(appearance.rowSurface)
                            }
                        } header: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(FeedDeskFormatting.statusColor(column.status))
                                    .frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                                Text(t("roadmap.\(column.status)"))
                                Text("\(column.items.count)")
                                    .foregroundColor(appearance.mutedText)
                            }
                            .font(appearance.font(.subheadline).weight(.semibold))
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .feedDeskListBackground()
        .refreshable { await resource.reload() }
        .task { await resource.loadIfNeeded() }
    }
}

private struct RoadmapRow: View {
    let item: RoadmapEntry

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(item.title)
                .font(appearance.font(.headline))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
            if let description = item.description, !description.isEmpty {
                Text(MarkdownText.attributed(description))
                    .font(appearance.font(.subheadline))
                    .foregroundColor(appearance.mutedText)
                    .lineLimit(4)
            }
            HStack(spacing: 10) {
                if let votes = item.voteCount, votes > 0 {
                    Label(t("board.votes", ["count": String(votes)]), systemImage: "arrowtriangle.up")
                }
                if item.status == "released", let date = FeedDeskFormatting.day(item.releasedAt, locale: locale) {
                    Label(date, systemImage: "checkmark.circle")
                }
            }
            .font(appearance.font(.caption))
            .foregroundColor(appearance.mutedText)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct ChangelogView: View {
    @ObservedObject var resource: RemoteResource<ChangelogPage>

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        List {
            switch resource.phase {
            case .idle, .loading:
                LoadingStateView().listRowBackground(Color.clear)
            case .failed(let error):
                ErrorStateView(error: error) { Task { await resource.reload() } }
                    .listRowBackground(Color.clear)
            case .loaded(let page):
                if page.items.isEmpty {
                    MessageStateView(symbol: "sparkles", title: nil, message: t("changelog.empty"))
                        .listRowBackground(Color.clear)
                } else {
                    ForEach(page.items) { entry in
                        Section {
                            ChangelogEntryView(entry: entry)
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
    }
}

private struct ChangelogEntryView: View {
    let entry: ChangelogEntry

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.locale) private var locale
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let version = entry.version, !version.isEmpty {
                    StatusChip(text: t("changelog.version", ["version": version]), color: .green)
                }
                if let date = FeedDeskFormatting.day(entry.publishedAt, locale: locale) {
                    Text(date)
                        .font(appearance.font(.caption))
                        .foregroundColor(appearance.mutedText)
                }
            }
            Text(entry.title)
                .font(appearance.font(.title3).weight(.bold))
                .feedDeskTextColor()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            MarkdownView(entry.body)
        }
        .padding(.vertical, 6)
    }
}
#endif
