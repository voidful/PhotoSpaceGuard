import BackgroundTasks
import Foundation
import UIKit

public protocol BackgroundTaskScheduling {
    func registerTasks()
    func scheduleNightlyScan()
    func handleProcessingTask(_ task: BGProcessingTask)
}

/// Nightly metadata/feature suggestion refresh.
/// Background rule: this scheduler never calls deletion APIs.
public final class BackgroundTaskScheduler: BackgroundTaskScheduling {
    public static let nightlyScanIdentifier = "com.photospaceguard.nightly-scan"

    private let scanner: ScannerEngineType

    public init(scanner: ScannerEngineType) {
        self.scanner = scanner
    }

    public func registerTasks() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.nightlyScanIdentifier, using: nil) { [weak self] task in
            guard let task = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self?.handleProcessingTask(task)
        }
    }

    public func scheduleNightlyScan() {
        let request = BGProcessingTaskRequest(identifier: Self.nightlyScanIdentifier)
        request.requiresExternalPower = true
        request.requiresNetworkConnectivity = false
        request.earliestBeginDate = Calendar.current.date(bySettingHour: 2, minute: 0, second: 0, of: Date().addingTimeInterval(24 * 60 * 60))
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            AppLogger.background.warning("Failed to schedule nightly scan: \(error.localizedDescription)")
        }
    }

    public func handleProcessingTask(_ task: BGProcessingTask) {
        scheduleNightlyScan()
        var work: Task<Void, Never>?
        task.expirationHandler = {
            work?.cancel()
        }
        work = Task {
            do {
                // Background task only analyzes and updates suggestions. It must never delete.
                let assets = try await scanner.metadataFirstScan(limit: nil)
                await scanner.preloadThumbnails(for: Array(assets.prefix(300)), targetSize: CGSize(width: 180, height: 180))
                task.setTaskCompleted(success: !Task.isCancelled)
            } catch {
                AppLogger.background.error("Nightly scan failed: \(error.localizedDescription)")
                task.setTaskCompleted(success: false)
            }
        }
    }
}

