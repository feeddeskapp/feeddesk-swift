# FeedDesk iOS SDK (SwiftUI)

FeedDesk lets you collect bug reports, feature requests and general reviews/ratings from inside your app. Users can draw, add arrows, text and blur on the screenshot; device info, recent logs and events are automatically attached to the report.

- iOS 15+, Swift 5.9+ (compatible with Swift 6 strict concurrency)
- No third-party dependencies
- Startup cost: `configure` only stores the settings and makes no network call

## Installation (Swift Package Manager)

In Xcode → **File › Add Package Dependencies…** → enter the repository URL and add the `FeedDesk` product to your target.

With `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/feeddeskapp/feeddesk-swift.git", from: "0.6.0")
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "FeedDesk", package: "feeddesk-swift")])
]
```

## Usage in 3 lines

```swift
import FeedDesk

@main
struct MyApp: App {
    init() { FeedDesk.configure(key: "pk_live_...") }

    var body: some Scene {
        WindowGroup { ContentView().feedDesk() }
    }
}
```

To open the widget from code: `FeedDesk.show()`, or directly with a type: `FeedDesk.show(.bug)`.

When `.feedDesk()` is added to the root view, shake-to-open and the presentation infrastructure are set up. If you use your own server: `FeedDesk.configure(key: "pk_...", apiURL: URL(string: "https://api.example.com")!)`.

## API

| API | Description |
|---|---|
| `FeedDesk.configure(key:apiURL:options:)` | Initializes the SDK. Makes no network call; `identify` runs in the background on first use. `options`: `language`, `theme` (`.light/.dark/.auto`), `brandColorHex`, `autoLinkPurchases` (default `true`), `captureCrashes` (default `true`). |
| `.feedDesk()` | Added to the root view. Shake detection, screenshot hook and background preloading of the configuration. |
| `FeedDesk.show(_ type: FeedbackType? = nil)` | Opens the widget. If no type is given, the home screen (Report a bug / Request a feature / Leave a comment) is shown. |
| `FeedDesk.dismiss()` | Closes the open widget. |
| `FeedDesk.identify(userId:email:name:traits:revenueCatAppUserId:adaptyProfileId:)` | Identifies the user. `traits` allows up to 50 keys; e.g. `["plan": "pro", "seats": 3]`. |
| `FeedDesk.linkPurchase(store:id:)` | Links a store purchase or Adapty profile to the current user (`.appStore`, `.playStore`, `.adapty`). Runs in the background, never throws, and sends each id once per user. |
| `FeedDesk.purchaseAccountToken` | The FeedDesk end user id as a `UUID` (`nil` before the first session), for StoreKit's `appAccountToken`. |
| `FeedDesk.reset()` | Call on sign-out: user info and session are deleted, and a new anonymous identity is generated. |
| `FeedDesk.setMarketingOptIn(_:)` / `FeedDesk.marketingOptIn` | Marketing consent (`PATCH /sdk/v1/preferences`). Ready-made switch: `FeedDeskMarketingOptInToggle()` (Apple 4.5.4). |
| `FeedDesk.show(tab:)` | Opens the `.feedback`, `.board`, `.roadmap`, `.changelog` or `.chat` tab. Tabs appear according to the server's `features` setting (the roadmap appears together with the board). |
| `FeedDesk.show(tab:exclusive: true)` / `FeedDesk.show(tabs:)` | Opens the widget with only the given tab(s), in the given order (intersected with the tabs enabled on the server). With one tab the tab bar is hidden and its name is shown as the title. If none of the tabs is enabled, all visible tabs are shown and a warning is logged. The restriction lasts while the window is open; a new `show` replaces it, and push, deep link and `openChat` open unrestricted. |
| `FeedDesk.openChat()` | Opens the chat thread. |
| `FeedDesk.setPushToken(_:sandbox:)` / `removePushToken()` | Registers/deletes the APNs token as hex. If `sandbox` is not provided, it is inferred from the provisioning profile. |
| `FeedDesk.handleNotification(userInfo:) -> Bool` | Handles the `feeddesk` push payload: opens the related screen and marks the in-app message as seen. Returns `false` if it is not a FeedDesk notification. |
| `FeedDesk.handleDeepLink(_:) -> Bool` | Opens `feeddesk://<type>/<id>` links. |
| `FeedDesk.requestPushAuthorization()` | Optional helper; the SDK never asks for permission on its own. |
| `FeedDesk.unreadCounter` / `FeedDesk.unreadCount` | Count of unread chat messages + unseen in-app messages (`ObservableObject`, `publisher`). |
| `FeedDesk.log(_:level:)` | Adds to the last 50 log entries (`.log/.info/.warn/.error/.debug`). |
| `FeedDesk.recordError(_:)` | Adds an error you caught to the log entries with its file, line and call stack. |
| `FeedDesk.fatal(_:)` | Use instead of `fatalError(_:)`: saves the message for the next report, then stops the app. |
| `FeedDesk.track(_:data:)` | Adds to the last 50 events (breadcrumbs). |
| `FeedDesk.setScreen(_:)` / `.feedDeskScreen("Name")` | Records the current screen name and navigation trail. |
| `FeedDesk.shakeToOpen` | Turns shake-to-open on or off. The default comes from the server's `widget.shakeToOpen` setting. |
| `FeedDesk.openOnScreenshot` | If `true`, the bug report opens when the user takes a system screenshot (default `false`). |
| `FeedDesk.captureNetwork(in:)` | Optional network metadata logging (see below). |
| `FeedDeskLauncherButton()` | Ready-made "Feedback" button; hidden if `showLauncher` is off on the server. |
| `FeedDeskSupportSection(tabs:title:showsTitle:showsDescriptions:)` | Ready-made "Support" `Section` for your settings `List`/`Form`: one row per enabled tab (icon, title, short description, unread badge on chat). A tap opens the widget with only that tab. Without `tabs`, all tabs enabled on the server are listed; before the configuration is known only the Feedback row is shown. |

### Ready-made support list

```swift
Form {
    Section("General") { /* your settings */ }
    FeedDeskSupportSection()
    FeedDeskSupportSection(tabs: [.chat, .feedback], title: "Contact", showsDescriptions: false)
}
```

From your own button: `FeedDesk.show(tab: .roadmap, exclusive: true)`.

### Requests, roadmap, what's new, chat

The window's tabs come from the project settings on the server. On the board, voting updates instantly (optimistic); the author of a request cannot withdraw their own vote. What's new is rendered as Markdown. The "Message us" tab is a single continuous thread (the server decides which conversation a message belongs to; a date divider marks where a new conversation starts) with online/offline status, older messages on scroll up, photo and screenshot attachments, two-way "typing" indicators and read receipts. The real-time connection is established with socket.io (`/sdk` namespace) over `URLSessionWebSocketTask`, without third-party dependencies; it closes when the app goes to the background and reconnects when it returns to the foreground.

### Push and in-app messages

```swift
func application(_ app: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
    FeedDesk.setPushToken(token)
}

func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
    Task { @MainActor in
        FeedDesk.handleNotification(userInfo: response.notification.request.content.userInfo)
        done()
    }
}
```

If push is off, as a fallback `GET /sdk/v1/inbox` is called after startup (in the background, delayed), and a dismissible notification strip is shown above the root view that has `.feedDesk()` attached.

### My feedback, PDF attachments

In the Feedback tab, the "My feedback" list shows the records the user has submitted, their statuses and team replies (`feeddesk://feedback/<id>` opens the detail directly). In the feedback form the user can add a screenshot of the screen behind the widget or choose a photo; in chat a PDF can also be attached (up to 10 MB). Chat messages carry the same recent logs as feedback. When the AI assistant is on, its replies carry an "AI" badge next to the assistant name and a "Talk to a human" button hands the conversation to the team.

### Subscription recovery (cancellation survey)

If `features.retention` is enabled on the server, for identified users (`identify(userId:)`) a pending survey is checked in the background at startup and when the app returns to the foreground; `feeddesk://survey/<id>`, a `survey`-type push or an in-app message also opens the survey. The options are: too expensive, not using it enough, couldn't find what I was looking for, technical issue, other (there is no discount option). Depending on the answer, it shows a bug report/chat, a "What was missing?" feature form, or a thank-you screen.

Pass the user's RevenueCat app user id with `identify(..., revenueCatAppUserId: Purchases.shared.appUserID)` so the server can match RevenueCat cancellation events to the user. The SDK itself does not depend on RevenueCat.

### Subscription recovery without RevenueCat

**Adapty.** Pass the Adapty profile id with `identify(..., adaptyProfileId: profile.profileId)`, or use the same customer user id in Adapty as in `identify(userId:)`. You can also call `FeedDesk.linkPurchase(store: .adapty, id: profile.profileId)` at any time.

**App Store (server notifications).** Store notifications do not say which user bought, so the SDK links purchases for you: after a session is established it reads StoreKit 2 `Transaction.currentEntitlements` and listens to `Transaction.updates`, and sends the `originalID` of each verified auto-renewable subscription to `POST /sdk/v1/subscriber-links`. It never finishes transactions, and each id is sent once per user (again after `identify` with another user or `reset()`). Turn it off with `FeedDeskOptions(autoLinkPurchases: false)`.

For an exact match, pass the FeedDesk user id as the app account token when buying:

```swift
var options: Set<Product.PurchaseOption> = []
if let token = FeedDesk.purchaseAccountToken {
    options.insert(.appAccountToken(token))
}
let result = try await product.purchase(options: options)
```

Manual linking (e.g. when auto linking is off): `FeedDesk.linkPurchase(store: .appStore, id: String(transaction.originalID))`.

### Appearance

Colors, corner radius and font come from the panel (Project settings → Widget appearance) or the MCP tool `update_widget_appearance`; the widget picks them up with the next configuration refresh, no app update needed. Light and dark palettes follow the system when the theme is `auto`. `brandColorHex` and `theme` set in code always win over the panel. The font is used only if it is registered in your app (bundle it and list it under `UIAppFonts`); otherwise the system font is used. Text keeps Dynamic Type scaling.

### Crashes and errors

**Crashes.** After a crash, iOS hands a report to the app on the next launch through MetricKit. The SDK keeps the latest one and attaches it to the first report the user sends, marked `[Previous session crash]`: exception and signal, reason (iOS 17+), app and iOS version, and the first 20 frames of the crashed thread. Nothing is sent on its own. It is dropped after 7 days or on `FeedDesk.reset()`. Turn it off with `FeedDeskOptions(captureCrashes: false)`.

The SDK installs no signal or exception handlers, so it works next to Crashlytics or Sentry. MetricKit reports crashes on real devices only, not in the Simulator. The text of a Swift `fatalError("...")` is not part of the report; use `FeedDesk.fatal` to keep it.

Frames are listed as `index binary address load-address`. The `uuid` line is the dSYM UUID in groups of eight (compare with `dwarfdump --uuid`). Symbolicate them with the dSYM of that build:

```bash
atos -arch arm64 -o MyApp.app.dSYM/Contents/Resources/DWARF/MyApp -l <load-address> <address>
```

**Fatal errors with a message.** Call `FeedDesk.fatal` where you would call `fatalError`:

```swift
guard let store = Store(url: url) else {
    FeedDesk.fatal("Store could not be opened")
}
```

It saves the message, file, line and call stack on the device and then stops the app like `fatalError`. On the next launch they are added to the MetricKit report of the same crash; in the Simulator they arrive on their own. Before `configure`, or with `captureCrashes: false`, it only stops the app.

**Caught errors.**

```swift
do {
    try await checkout()
} catch {
    FeedDesk.recordError(error)
    FeedDesk.show(.bug)
}
```

Swift errors carry no stack trace, so the call stack shows where `recordError` was called; call it in the `catch` block closest to the failure.

With the FeedDesk MCP server connected, an AI agent gets the matching `mdfind`, `dwarfdump` and `atos` commands from `get_feedback` and can symbolicate the crash on your Mac.

If crash data is attached to reports, declare "Crash Data" in your App Store privacy details.

### Network logging (optional)

```swift
let configuration = URLSessionConfiguration.default
FeedDesk.captureNetwork(in: configuration)
let session = URLSession(configuration: configuration)
```

Only the method, URL (query values masked), status code, duration and error are recorded. Request and response bodies are never read or sent.

## Privacy

- **PII masking is on by default** and runs on the device: email addresses, phone numbers, card-number-like patterns and `password` fields/keys are replaced with `[redacted]`. All rules apply to logs, events, screen names and network records; in messages and titles, only the card-number rule applies.
- In network records, query parameter values, the username/password inside the URL and the `#fragment` are always removed.
- A screenshot is taken only when the user taps "Add screenshot" and uploaded only if they submit it; the user can remove the image or blur sensitive fields.
- The anonymous identity (UUID) and session token are stored in the Keychain (`AfterFirstUnlockThisDeviceOnly`); if the Keychain is unavailable, it falls back to `UserDefaults`.
- Context attached to the report: device model identifier, iOS version, app version and build number, screen name, language, time zone, screen size, SDK name/version.

## Language support

Strings come from `i18n/<lang>.json` files (the source language is Turkish; kept in sync with `sdk/shared/i18n` in the main FeedDesk repository). After adding new language files, update the package resources:

```bash
./scripts/gen-strings.sh
```

Language selection: requested language → contract mapping (`no/nn → nb`, `iw → he`, `zh-TW/HK → zh-Hant`, other `zh → zh-Hans`) → `en` → `tr`. Missing keys are filled in the same order. The interface is shown right-to-left for Arabic, Urdu and Hebrew. To pin the language, use `FeedDeskOptions(language: "de")`.

## Development

```bash
swift build
swift test
xcodebuild -scheme FeedDesk -destination 'generic/platform=iOS Simulator' build
```

The example app is in the `Example/` folder (it can be regenerated with `xcodegen generate`, bundle id `com.demirdev.feeddesk.sdkexample.swift`). The key and API address are read from the `FEEDDESK_KEY` / `FEEDDESK_API` environment variables in the scheme or from Info.plist; the default address is `http://localhost:17430`. From the command line: `xcodebuild … FEEDDESK_KEY=pk_live_… build`.
