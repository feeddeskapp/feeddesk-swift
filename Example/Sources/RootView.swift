import FeedDesk
import SwiftUI

struct RootView: View {
    var body: some View {
        NavigationView {
            HomeScreen()
        }
        .navigationViewStyle(.stack)
        .overlay(alignment: .bottomTrailing) {
            FeedDeskLauncherButton()
                .padding(20)
        }
    }
}

struct HomeScreen: View {
    @ObservedObject private var unread = FeedDesk.unreadCounter
    @State private var identified = false
    @State private var shakeToOpen = FeedDesk.shakeToOpen
    @State private var logCount = 0
    @State private var pushStatus: String?

    var body: some View {
        List {
            Section("Feedback") {
                Button("Show widget") { FeedDesk.show() }
                Button("Report a bug") { FeedDesk.show(.bug) }
                Button("Request a feature") { FeedDesk.show(.feature) }
                Button("Leave a rating") { FeedDesk.show(.general) }
            }

            Section("Community") {
                Button("Feature requests") { FeedDesk.show(tab: .board) }
                Button("Roadmap") { FeedDesk.show(tab: .roadmap) }
                Button("What's new") { FeedDesk.show(tab: .changelog) }
                Button("Roadmap only") { FeedDesk.show(tab: .roadmap, exclusive: true) }
                Button("Chat and feedback only") { FeedDesk.show(tabs: [.chat, .feedback]) }
                Button {
                    FeedDesk.openChat()
                } label: {
                    HStack {
                        Text("Chat with us")
                        Spacer()
                        if unread.unreadCount > 0 {
                            Text("\(unread.unreadCount)")
                                .font(.caption.weight(.bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.red))
                                .accessibilityLabel("\(unread.unreadCount) unread")
                        }
                    }
                }
            }

            Section("Identity") {
                Button(identified ? "Identified as demo-user-42" : "Identify demo user") {
                    FeedDesk.identify(
                        userId: "demo-user-42",
                        email: "demo@example.com",
                        name: "Demo User",
                        traits: ["plan": "pro", "seats": 3]
                    )
                    identified = true
                }
                Button("Reset", role: .destructive) {
                    FeedDesk.reset()
                    identified = false
                }
            }

            Section("Notifications") {
                FeedDeskMarketingOptInToggle()
                Button("Enable push notifications") {
                    Task {
                        let granted = await FeedDesk.requestPushAuthorization()
                        pushStatus = granted ? "Push permission granted" : "Push permission denied"
                    }
                }
                if let pushStatus {
                    Text(pushStatus)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }

            Section("Context") {
                Button("Log message (\(logCount))") {
                    logCount += 1
                    FeedDesk.log("Example log #\(logCount)", level: logCount.isMultiple(of: 3) ? .warn : .info)
                }
                Button("Record handled error") {
                    do {
                        _ = try JSONDecoder().decode([String].self, from: Data("{}".utf8))
                    } catch {
                        FeedDesk.recordError(error)
                    }
                }
                Button("Crash the app", role: .destructive) {
                    FeedDesk.fatal("Example crash")
                }
                Button("Track event") {
                    FeedDesk.track("checkout_started", data: ["items": 2, "total": 49.9])
                }
                Toggle("Shake to open", isOn: $shakeToOpen)
                    .onChange(of: shakeToOpen) { FeedDesk.shakeToOpen = $0 }
                NavigationLink("Open payment screen") {
                    PaymentScreen()
                }
                NavigationLink("Open settings screen") {
                    SettingsScreen()
                }
            }
        }
        .navigationTitle("FeedDesk Example")
        .feedDeskScreen("HomeScreen")
    }
}

struct PaymentScreen: View {
    @State private var amount = 49.9

    var body: some View {
        Form {
            Section("Payment") {
                Stepper(value: $amount, in: 0...500, step: 5) {
                    Text(String(format: "Amount: %.2f", amount))
                }
                Button("Simulate failure") {
                    FeedDesk.log("Payment failed for amount \(amount)", level: .error)
                    FeedDesk.track("payment_failed", data: ["amount": .double(amount)])
                    FeedDesk.show(.bug)
                }
                Button("Ask support") {
                    FeedDesk.openChat()
                }
            }
        }
        .navigationTitle("Payment")
        .feedDeskScreen("PaymentScreen")
    }
}

struct SettingsScreen: View {
    @State private var notifications = true

    var body: some View {
        Form {
            Section("General") {
                Toggle("Notifications", isOn: $notifications)
            }
            FeedDeskSupportSection()
            FeedDeskSupportSection(tabs: [.chat, .feedback], title: "Contact", showsDescriptions: false)
        }
        .navigationTitle("Settings")
        .feedDeskScreen("SettingsScreen")
    }
}
