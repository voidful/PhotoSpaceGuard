import Foundation
import Photos
import PhotosUI

public enum LibraryAccessState: Equatable, Sendable {
    case notDetermined
    case limited
    case full
    case denied
    case restricted
}

/// Handles PhotosPicker experience mode and full-library PhotoKit authorization.
public protocol PhotoAccessManaging {
    func currentAccessState() -> LibraryAccessState
    func requestLibraryAccess() async -> LibraryAccessState
    func requestAddOnlyAccessIfNeeded() async -> LibraryAccessState
}

/// PhotoKit authorization service.
/// PhotosPicker can be used without asking full-library read access first.
public final class PhotoAccessManager: PhotoAccessManaging {
    public init() {}

    public func currentAccessState() -> LibraryAccessState {
        map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    public func requestLibraryAccess() async -> LibraryAccessState {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return map(status)
    }

    public func requestAddOnlyAccessIfNeeded() async -> LibraryAccessState {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if current == .notDetermined {
            return map(await PHPhotoLibrary.requestAuthorization(for: .addOnly))
        }
        return map(current)
    }

    private func map(_ status: PHAuthorizationStatus) -> LibraryAccessState {
        switch status {
        case .authorized: return .full
        case .limited: return .limited
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .restricted
        }
    }
}

