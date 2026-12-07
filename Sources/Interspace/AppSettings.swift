import Foundation

/// The transitions the user can choose.
enum TransitionStyle: String, CaseIterable, Identifiable {
    /// The transition of macOS. The app does nothing.
    case system = "default"
    /// No animation. The app only switches the space, at once.
    case instant

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "macOS Default"
        case .instant: return "Instant"
        }
    }

    var detail: String {
        switch self {
        case .system: return "The standard macOS transition."
        case .instant: return "The next space is there at once."
        }
    }

    /// False when macOS does the transition and the app has no effect on it.
    var isCustom: Bool { self == .instant }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    static let sensitivityRange: ClosedRange<Double> = 0.5...4

    private static let transitionKey = "transition"
    private static let sensitivityKey = "sensitivity"
    private let defaults = UserDefaults.standard

    @Published var transition: TransitionStyle {
        didSet { defaults.set(transition.rawValue, forKey: Self.transitionKey) }
    }

    /// How far a swipe goes for a given finger travel on the trackpad.
    @Published var sensitivity: Double {
        didSet { defaults.set(sensitivity, forKey: Self.sensitivityKey) }
    }

    private init() {
        if let stored = defaults.string(forKey: Self.transitionKey), let style = TransitionStyle(rawValue: stored) {
            transition = style
        } else if defaults.object(forKey: "enabled") as? Bool == false {
            // The on/off switch of earlier versions.
            transition = .system
        } else {
            transition = .instant
        }

        let storedSensitivity = defaults.double(forKey: Self.sensitivityKey)
        sensitivity = storedSensitivity > 0
            ? min(max(storedSensitivity, Self.sensitivityRange.lowerBound), Self.sensitivityRange.upperBound) : 1
    }
}
