import SwiftUI

@main
struct PillCaseApp: App {
    @StateObject private var store = PillCaseStore()

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
