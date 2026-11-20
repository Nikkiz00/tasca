import Foundation
import LocalAuthentication

@MainActor
final class AppLock: ObservableObject {
    @Published var isLocked = false

    func lockIfNeeded() {
        if UserDefaults.standard.bool(forKey: SettingsKeys.faceID) {
            isLocked = true
        }
    }

    func unlock() {
        AppLock.authenticate(reason: "Sblocca Tasca") { [weak self] success in
            if success { self?.isLocked = false }
        }
    }

    /// Face ID / Touch ID con ripiego sul codice del telefono.
    static func authenticate(reason: String, completion: @escaping @MainActor (Bool) -> Void) {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            completion(true)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
            Task { @MainActor in completion(success) }
        }
    }
}
