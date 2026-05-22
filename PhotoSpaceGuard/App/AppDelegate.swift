import BackgroundTasks
import UIKit

public final class AppDelegate: NSObject, UIApplicationDelegate {
    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        AppEnvironment.shared.backgroundTaskScheduler.registerTasks()
        AppEnvironment.shared.backgroundTaskScheduler.scheduleNightlyScan()
        return true
    }

    public func applicationDidEnterBackground(_ application: UIApplication) {
        AppEnvironment.shared.backgroundTaskScheduler.scheduleNightlyScan()
    }
}

