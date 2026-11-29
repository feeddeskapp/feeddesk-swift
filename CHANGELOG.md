## Unreleased

- `FeedDesk.show(tab:exclusive:)` and `FeedDesk.show(tabs:)` open the widget with only the given tabs; a single tab hides the tab bar and shows its title.
- `FeedDeskSupportSection`: ready-made "Support" section for settings screens with one row per enabled tab and a chat unread badge.
- New strings: `support.title`, `support.<tab>.description`.
- Chat: team messages can carry section buttons (`payload.actions`); tapping one opens that widget section (feedback, bug report, feature request, requests board, roadmap, what's new). Buttons for tabs that are turned off are hidden.

## 0.2.0

- Initial public release of the `FeedDesk` Swift package (iOS 15+, Swift 5.9+, strict concurrency).
- In-app feedback with screenshots and annotation, shake to open, automatic context and logs.
- Requests board with voting, roadmap, changelog and live chat.
- Push and in-app messages, My feedback screen, PDF attachments, optional network logging.
- Subscription recovery survey and offers; optional `FeedDeskRevenueCat` product that opens RevenueCat paywalls.
- Default API: `https://api.feeddesk.app`.
