## Unreleased

- Breaking: retention offers are removed for the first release. The cancellation survey (`features.retention`, `/sdk/v1/surveys/*`), `identify(..., revenueCatAppUserId:)` and marketing opt-in stay.
- Removed the `FeedDeskRevenueCat` product and the RevenueCat (`purchases-ios-spm`) package dependency; the package has no third-party dependencies now.
- Removed APIs: `FeedDeskOffer`, `FeedDeskOfferPurchaseMode`, `FeedDeskOfferOutcome`, `FeedDeskOfferHandling`, `FeedDeskOptions.onOfferTapped`, `FeedDesk.offerHandler`, `FeedDesk.onOfferResult`, `FeedDesk.revenueCatAppUserIdProvider`, `FeedDeskDestination.offer`, `FeedDeskNotificationPayload.offer`.
- The survey no longer has an offer step; answers lead to a bug report/chat, the missing-feature form or the thank-you screen. Offer events are no longer sent.
- Old `offer` chat messages show as normal team messages with their text; `offer` in-app inbox items are ignored and `feeddesk://offer/...` links open the widget home.
- Removed strings: `offer.*`.

## 0.3.0

- Chat opens at the latest message: older pages load only after the thread is pinned to the bottom, and reopening the chat scrolls to the bottom too.
- Widget appearance from the panel (`widget.appearance`): light/dark colors, corner radius and font apply to every widget screen; `brandColorHex` and `theme` in code still win. Older servers without `appearance` keep the current look.
- `FeedDesk.show(tab:exclusive:)` and `FeedDesk.show(tabs:)` open the widget with only the given tabs; a single tab hides the tab bar and shows its title.
- `FeedDeskSupportSection`: ready-made "Support" section for settings screens with one row per enabled tab and a chat unread badge.
- New strings: `support.title`, `support.<tab>.description`.
- Chat: team messages can carry section buttons (`payload.actions`); tapping one opens that widget section (feedback, bug report, feature request, requests board, roadmap, what's new). Buttons for tabs that are turned off are hidden.
- Chat is one continuous thread: no conversation list or "new chat" button, the composer is always visible and a date divider marks where a new conversation starts. Uses `/sdk/v1/chat/messages` and `/sdk/v1/chat/read`; `FeedDesk.openChat()` no longer takes a conversation id and `FeedDeskDestination.conversation(_:)` is now `.chat` (`feeddesk://chat/<id>` opens the thread).
- Retention: tapping a win-back offer push or an `offer` in-app inbox banner opens a standalone offer card (shown/tapped/dismissed are tracked). Needs the retention feature; ignored without an offer payload. New `FeedDeskDestination.offer` case and `FeedDeskNotificationPayload.offer`.

## 0.2.0

- Initial public release of the `FeedDesk` Swift package (iOS 15+, Swift 5.9+, strict concurrency).
- In-app feedback with screenshots and annotation, shake to open, automatic context and logs.
- Requests board with voting, roadmap, changelog and live chat.
- Push and in-app messages, My feedback screen, PDF attachments, optional network logging.
- Subscription recovery survey and offers; optional `FeedDeskRevenueCat` product that opens RevenueCat paywalls.
- Default API: `https://api.feeddesk.app`.
