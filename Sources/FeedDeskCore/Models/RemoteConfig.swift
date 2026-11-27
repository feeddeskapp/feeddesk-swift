package struct RemoteConfig: Codable, Sendable, Equatable {
    package struct Project: Codable, Sendable, Equatable {
        package var id: String?
        package var name: String?
        package var brandColor: String?
        package var defaultLanguage: String?
    }

    package struct Features: Codable, Sendable, Equatable {
        package var feedback: Bool?
        package var chat: Bool?
        package var board: Bool?
        package var changelog: Bool?
        package var roadmap: Bool?
        package var retention: Bool?

        package init(feedback: Bool? = nil, chat: Bool? = nil, board: Bool? = nil, changelog: Bool? = nil, roadmap: Bool? = nil, retention: Bool? = nil) {
            self.feedback = feedback
            self.chat = chat
            self.board = board
            self.changelog = changelog
            self.roadmap = roadmap
            self.retention = retention
        }
    }

    package struct Privacy: Codable, Sendable, Equatable {
        package var piiMasking: Bool?
    }

    package struct Widget: Codable, Sendable, Equatable {
        package var position: String?
        package var theme: String?
        package var showLauncher: Bool?
        package var shakeToOpen: Bool?
    }

    package var project: Project?
    package var features: Features?
    package var privacy: Privacy?
    package var widget: Widget?

    package init(project: Project? = nil, features: Features? = nil, privacy: Privacy? = nil, widget: Widget? = nil) {
        self.project = project
        self.features = features
        self.privacy = privacy
        self.widget = widget
    }

    package var piiMaskingEnabled: Bool { privacy?.piiMasking ?? true }
    package var shakeToOpen: Bool { widget?.shakeToOpen ?? true }
    package var showLauncher: Bool { widget?.showLauncher ?? true }
    package var theme: FeedDeskTheme? { widget?.theme.flatMap(FeedDeskTheme.init(rawValue:)) }
    package var feedbackEnabled: Bool { features?.feedback ?? true }
}

extension RemoteConfig {
    package var boardEnabled: Bool { features?.board ?? false }
    package var changelogEnabled: Bool { features?.changelog ?? false }
    package var chatEnabled: Bool { features?.chat ?? false }
    package var roadmapEnabled: Bool { features?.roadmap ?? boardEnabled }
    package var retentionEnabled: Bool { features?.retention ?? false }

    package var visibleTabs: [FeedDeskTab] {
        FeedDeskTab.allCases.filter(isEnabled)
    }

    package func isEnabled(_ tab: FeedDeskTab) -> Bool {
        switch tab {
        case .feedback: return feedbackEnabled
        case .board: return boardEnabled
        case .roadmap: return roadmapEnabled
        case .changelog: return changelogEnabled
        case .chat: return chatEnabled
        }
    }
}
