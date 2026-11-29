#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct FeedDeskSheetView: View {
    let context: FeedDeskSheetContext
    let onClose: () -> Void

    @ObservedObject private var navigator: FeedDeskNavigator
    @ObservedObject private var feedback: FeedbackFlowModel
    @ObservedObject private var presenter = FeedDeskPresenter.shared
    @ObservedObject private var unread = FeedDeskUnreadCounter.shared

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    init(context: FeedDeskSheetContext, onClose: @escaping () -> Void) {
        self.context = context
        self.onClose = onClose
        navigator = context.navigator
        feedback = context.feedback
    }

    private var resolution: FeedDeskTabResolution {
        presenter.windowTabs.scope.resolve(visible: presenter.remoteConfig?.visibleTabs ?? [.feedback])
    }

    private var tabs: [FeedDeskTab] {
        resolution.tabs
    }

    private var selectedTab: FeedDeskTab {
        resolution.selected(navigator.selectedTab)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if resolution.showsTabBar {
                    FeedDeskTabBar(tabs: tabs, selection: $navigator.selectedTab) { tab in
                        tab == .chat ? unread.unreadChatCount : 0
                    }
                    FeedDeskDivider()
                }
                tabContent
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(appearance.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if selectedTab == .feedback, feedback.canGoBack {
                        Button(action: feedback.backToHome) {
                            Image(systemName: "chevron.backward")
                        }
                        .accessibilityLabel(t("action.back"))
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text(resolution.showsTitle ? t(selectedTab.titleKey) : "")
                        .font(appearance.font(.headline))
                        .foregroundColor(appearance.text)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(t("action.close"), action: onClose)
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(appearance.primary)
        .environmentObject(context.hubs.offers)
        .fullScreenCover(isPresented: $feedback.isAnnotating) {
            if let image = feedback.originalScreenshot {
                AnnotationEditorView(
                    image: image,
                    pixelated: feedback.pixelatedScreenshot,
                    shapes: feedback.annotations,
                    onCancel: { feedback.isAnnotating = false },
                    onDone: feedback.applyAnnotations
                )
                .feedDeskEnvironment(localizer: t, appearance: appearance)
            }
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .feedback:
            FeedbackFlowContent(model: feedback, navigator: navigator, context: context, onClose: onClose)
        case .board:
            BoardView(
                model: context.board,
                navigator: navigator,
                makeDetail: { context.makeBoardDetail(id: $0, placeholder: $1) },
                makeNewRequest: context.makeNewRequest
            )
        case .roadmap:
            RoadmapView(resource: context.roadmap)
        case .changelog:
            ChangelogView(resource: context.changelog)
        case .chat:
            ChatHomeView(hub: context.hubs.chat, navigator: navigator) { context.makeThread(conversationId: $0) }
        }
    }
}

struct FeedbackFlowContent: View {
    @ObservedObject var model: FeedbackFlowModel
    @ObservedObject var navigator: FeedDeskNavigator
    let context: FeedDeskSheetContext
    let onClose: () -> Void

    @State private var openedFeedbackId: String?
    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        steps
            .background(
                NavigationLink(
                    destination: MyFeedbackListView(service: context.engine.myFeedback, makeDetail: context.makeMyFeedbackDetail),
                    isActive: $navigator.showsMyFeedback
                ) { EmptyView() }
                .hidden()
            )
            .background(
                NavigationLink(
                    destination: feedbackDetail,
                    isActive: Binding(get: { openedFeedbackId != nil }, set: { if !$0 { openedFeedbackId = nil } })
                ) { EmptyView() }
                .hidden()
            )
            .onAppear(perform: consumeRequest)
            .onChange(of: navigator.feedbackItemRequest) { _ in consumeRequest() }
    }

    @ViewBuilder
    private var feedbackDetail: some View {
        if let id = openedFeedbackId {
            MyFeedbackDetailView(resource: context.makeMyFeedbackDetail(id))
        }
    }

    private func consumeRequest() {
        guard let id = navigator.feedbackItemRequest else { return }
        navigator.feedbackItemRequest = nil
        openedFeedbackId = id
    }

    @ViewBuilder
    private var steps: some View {
        switch model.step {
        case .home:
            HomeView(onSelect: model.choose, onShowMine: { navigator.showsMyFeedback = true })
        case .form(let type):
            FeedbackFormView(model: model, type: type)
        case .success:
            StatusView(
                symbol: "checkmark.circle.fill",
                tint: .green,
                title: t("success.title"),
                message: t("success.message"),
                primary: StatusView.Action(title: t("action.close"), perform: onClose),
                secondary: nil
            )
        case .failure(let failure):
            StatusView(
                symbol: failure == .offline ? "wifi.slash" : "exclamationmark.triangle.fill",
                tint: appearance.accent,
                title: nil,
                message: t(failure.messageKey),
                primary: StatusView.Action(title: t("action.retry"), perform: model.retry),
                secondary: StatusView.Action(title: t("action.close"), perform: onClose)
            )
        }
    }
}

private extension FeedbackFlowModel.Failure {
    var messageKey: String {
        switch self {
        case .offline: return "error.offline"
        case .unavailable: return "error.unavailable"
        case .generic: return "error.generic"
        }
    }
}
#endif
