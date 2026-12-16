import Foundation
import Observation
import TaskbarCore

/// 설정을 UserDefaults의 `settings` 키에 JSON으로 저장하고 불러온다.
@MainActor @Observable
final class SettingsStore {
    private static let key = "settings"
    private let defaults: UserDefaults

    var settings: TaskbarSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        settings = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(TaskbarSettings.self, from: $0) }
            ?? TaskbarSettings()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
