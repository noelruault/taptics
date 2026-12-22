import Foundation
import Observation
import TapticsCore

@MainActor
@Observable
final class PreferencesStore {
    private static let key = "preferences"
    private static let damagedKey = "preferences-unreadable"

    var preferences: Preferences {
        didSet {
            guard preferences != oldValue else { return }
            save()
            onChange?()
        }
    }

    let recorder = KeyRecorder()

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard let data = defaults.data(forKey: Self.key) else {
            preferences = .standard
            return
        }
        do {
            preferences = try JSONDecoder().decode(Preferences.self, from: data)
        } catch {
            // The next change overwrites the stored settings, so the unreadable ones are set aside first.
            defaults.set(data, forKey: Self.damagedKey)
            NSLog("Settings could not be read, using the defaults: \(error)")
            preferences = .standard
        }
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(preferences), forKey: Self.key)
        } catch {
            NSLog("Settings could not be saved: \(error)")
        }
    }
}
