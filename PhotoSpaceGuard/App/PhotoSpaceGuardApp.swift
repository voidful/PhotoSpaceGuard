import SwiftUI

@main
public struct PhotoSpaceGuardApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var environment = AppEnvironment.shared

    public init() {}

    public var body: some Scene {
        WindowGroup {
            OnboardingView()
                .environmentObject(environment)
        }
    }
}

