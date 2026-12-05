# FeedDesk iOS SDK (SwiftUI)

FeedDesk lets you collect bug reports, feature requests and general reviews/ratings from inside your app. Users can draw, add arrows, text and blur on the screenshot; device info, recent logs and events are automatically attached to the report.

- iOS 15+, Swift 5.9+ (compatible with Swift 6 strict concurrency)
- The `FeedDesk` product has no third-party dependencies (only the optional `FeedDeskRevenueCat` add-on uses RevenueCat)
- Startup cost: `configure` only stores the settings and makes no network call

## Installation (Swift Package Manager)

In Xcode → **File › Add Package Dependencies…** → enter the repository URL and add the `FeedDesk` product to your target. For the RevenueCat paywall, you can also add the optional `FeedDeskRevenueCat` product.

With `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/feeddeskapp/feeddesk-swift.git", from: "0.3.0")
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

When `.feedDesk()` is added to the root view, shake-to-open, screenshot capture and the presentation infrastructure are set up. If you use your own server: `FeedDesk.configure(key: "pk_...", apiURL: URL(string: "https://api.example.com")!)`.

## API

| API | Description |
|---|---|
| `FeedDesk.configure(key:apiURL:options:)` | Initializes the SDK. Makes no network call; `identify` runs in the background on first use. `options`: `language`, `theme` (`.light/.dark/.auto`), `brandColorHex`. |
| `.feedDesk()` | Added to the root view. Shake detection, screenshot hook and background preloading of the configuration. |
| `FeedDesk.show(_ type: FeedbackType? = nil)` | Opens the widget. If no type is given, the home screen (Report a bug / Request a feature / Leave a comment) is shown. A screenshot is taken right before opening. |
| `FeedDesk.dismiss()` | Closes the open widget. |
| `FeedDesk.identify(userId:email:name:traits:revenueCatAppUserId:)` | Identifies the user. `traits` allows up to 50 keys; e.g. `["plan": "pro", "seats": 3]`. |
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

In the Feedback tab, the "My feedback" list shows the records the user has submitted, their statuses and team replies (`feeddesk://feedback/<id>` opens the detail directly). In chat, besides photos and screenshots, a PDF can also be attached (up to 10 MB).

### Subscription recovery (cancellation survey and offer)

If `features.retention` is enabled on the server, for identified users (`identify(userId:)`) a pending survey is checked in the background at startup and when the app returns to the foreground; `feeddesk://survey/<id>`, a `survey`-type push or an in-app message also opens the survey. The options are: too expensive, not using it enough, couldn't find what I was looking for, technical issue, other (there is no discount option). Depending on the answer, it shows an offer card, a bug report/chat, a "What was missing?" feature form, or a thank-you screen. Offers that arrive in chat appear with the same card; the shown/tapped/dismissed/purchased events are sent to the server.

When an offer is tapped, you can open the paywall yourself:

```swift
FeedDesk.configure(key: "pk_live_...", options: FeedDeskOptions(onOfferTapped: { offeringId in
    // open your own paywall with offeringId
}))
```

or you can use the RevenueCat add-on (the core `FeedDesk` product does not depend on RevenueCat):

```swift
import FeedDeskRevenueCat
import RevenueCat

Purchases.configure(withAPIKey: "appl_...")
FeedDesk.configure(key: "pk_live_...")
FeedDeskRevenueCat.install()
```

The add-on finds the offering with `Purchases.shared.offerings()`, shows `PaywallView(offering:)`, reports the purchase as `purchased`, and during `identify` fills the `revenueCatAppUserId` field with `Purchases.shared.appUserID`. In tests, or for a different paywall, you can provide your own adapters with `FeedDeskRevenueCat.install(fetcher:presenter:identity:)`, or `install(fetcher:presenter:purchaser:identity:)` with a `PackagePurchasing` adapter for direct purchases.

Every `FeedDeskOffer` has `purchaseMode` (`.paywall` or `.direct`; older servers always give `.paywall`) and `packageId` (the RevenueCat package identifier, or `nil`). For a `.direct` offer the add-on skips the paywall: it takes the package with `packageId` from the offering (or the first package when it is missing), opens the App Store purchase sheet right away with `Purchases.shared.purchase(package:)`, and the card button shows the store's localized price. A custom `FeedDeskOfferHandling` can read these fields in `handle(_:)` and may implement `price(for:) async -> String?` to show a price on the button; the default returns `nil` and the button says "Buy". `onOfferTapped` still receives only the `offeringId`.

`FeedDesk.onOfferResult` is called on the main actor once per offer tap (chat card, survey offer, or the offer sheet opened from a push or the inbox) with the offer and its outcome: `.purchased`, `.cancelled`, or `.unavailable` (also when no offer handler is installed). Because the add-on runs the purchase itself, your own paywall callbacks do not run for these purchases, so grant anything the purchase unlocks here:

```swift
FeedDesk.onOfferResult = { offer, outcome in
    guard outcome == .purchased, offer.packageId == "song_credit" else { return }
    CreditStore.shared.add(10)
}
```

This callback is a fast path for the UI. The RevenueCat `CustomerInfo` listener (`Purchases.shared.customerInfoStream` or `PurchasesDelegate`) or a RevenueCat webhook to your backend is still the reliable source for entitlements and consumables, for example when the app is killed during the purchase.

### Appearance

Colors, corner radius and font come from the panel (Project settings → Widget appearance) or the MCP tool `update_widget_appearance`; the widget picks them up with the next configuration refresh, no app update needed. Light and dark palettes follow the system when the theme is `auto`. `brandColorHex` and `theme` set in code always win over the panel. The font is used only if it is registered in your app (bundle it and list it under `UIAppFonts`); otherwise the system font is used. Text keeps Dynamic Type scaling.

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
- A screenshot is uploaded only if the user submits it; the user can remove the image or blur sensitive fields.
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
