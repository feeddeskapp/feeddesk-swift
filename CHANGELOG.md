## 0.6.0

- **Changed:** the SDK no longer takes a screenshot when the widget opens and no longer attaches one to bug reports. The screen behind the widget is captured only when the user taps "Add screenshot" in the form or chat.
- Feedback forms have a "Choose photo" button that opens the system photo picker (no permission needed).
- Live chat messages carry the same masked logs as feedback (`logs` in `POST /sdk/v1/chat/messages`), so your team sees errors in the conversation and in feedback created from it. A crash of the previous session is sent with the first report or chat message.

## 0.5.0

- Crashes of the previous session are read from Apple's MetricKit and attached to the first report sent after the restart (`FeedDeskOptions.captureCrashes`, on by default; kept for 7 days, removed by `reset()`). No signal or exception handlers are installed.
- `FeedDesk.fatal(_:)` replaces `fatalError(_:)`: it saves the message, file, line and call stack before stopping the app, so they reach the next report (also in the Simulator).
- `FeedDesk.recordError(_:)` records an error you caught, with the file, line and call stack.

## 0.4.0

- AI chat assistant: the SDK declares the `ai-sender` feature (`X-FeedDesk-Features` header and socket `auth.features`), so AI replies arrive as `sender: "ai"`. They show on the team side with the persona name (`payload.persona`) and an "AI" badge that cannot be hidden.
- "Talk to a human" button (`POST /sdk/v1/chat/handoff`) when `chat/status` reports `ai.enabled` and the current conversation has an AI reply; it hides after the handoff or once the `ai_handoff` system message arrives.
- AI typing indicator (`typing.from = "ai"`), an AI notice under the chat status line, and empty unknown system messages are no longer rendered.
- New strings: `chat.ai.badge`, `chat.ai.assistant`, `chat.ai.talkToHuman`, `chat.ai.handedOff`, `chat.ai.notice`.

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
