import Foundation
import Combine

/// What the user told us they came to MARCH for (first onboarding screen).
/// Only used to tailor copy after the first ruck; plan building asks its own questions.
enum ActivationGoal: String, CaseIterable {
    case trackRucks = "Track my rucks"
    case buildRoutine = "Build a consistent routine"
    case trainForEvent = "Train for an event"

    var icon: String {
        switch self {
        case .trackRucks: return "backpack.fill"
        case .buildRoutine: return "calendar"
        case .trainForEvent: return "figure.run"
        }
    }

    /// Subtitle for the paywall shown after the free first ruck.
    var nextStepPitch: String {
        switch self {
        case .trackRucks:
            return "Keep tracking every ruck and see your progress add up."
        case .buildRoutine:
            return "A weekly plan that tells you when to ruck, how far and how heavy."
        case .trainForEvent:
            return "A plan that builds toward your event, week by week."
        }
    }
}

/// Coordinates the new-user activation path: onboarding → free first ruck → Pro offer.
///
/// The free ruck is tracked per device in `UserDefaults.standard` (not the per-user
/// `UserSettings` keys) so signing out or switching accounts doesn't grant another one.
@MainActor
final class ActivationCoordinator: ObservableObject {
    static let shared = ActivationCoordinator()

    /// Pack weight in pounds. Set when onboarding ends with "Start my ruck";
    /// the Ruck tab starts the workout as soon as it appears.
    @Published var pendingFirstRuckWeightLbs: Double?

    /// Set when the free ruck has just been used; the Ruck tab shows the Pro offer
    /// once the post-workout summary closes.
    @Published var offerProAfterSummary = false

    /// A ruck shorter than this doesn't use up the free ruck (accidental start/stop).
    static let minimumCountedDuration: TimeInterval = 120

    private let defaults = UserDefaults.standard
    private let freeRuckUsedKey = "march.activation.freeRuckUsed"
    private let goalKey = "march.activation.goal"
    private let migratedKey = "march.activation.migrated"

    private init() {
        // One-time snapshot for installs that predate the free first ruck: anyone who
        // already has rucks saved has had their first ruck, so they don't get a free one.
        if !defaults.bool(forKey: migratedKey) {
            if WorkoutDataManager.shared.totalWorkouts > 0 {
                defaults.set(true, forKey: freeRuckUsedKey)
            }
            defaults.set(true, forKey: migratedKey)
        }
    }

    var goal: ActivationGoal? {
        get { defaults.string(forKey: goalKey).flatMap(ActivationGoal.init(rawValue:)) }
        set { defaults.set(newValue?.rawValue, forKey: goalKey) }
    }

    /// True once this device has used its free ruck.
    var hasUsedFreeRuck: Bool {
        defaults.bool(forKey: freeRuckUsedKey)
    }

    /// Called when a ruck ends. Returns true if this ruck was the free one.
    @discardableResult
    func recordRuckEnded(duration: TimeInterval, isPremium: Bool) -> Bool {
        guard !isPremium,
              !defaults.bool(forKey: freeRuckUsedKey),
              duration >= Self.minimumCountedDuration else { return false }
        defaults.set(true, forKey: freeRuckUsedKey)
        offerProAfterSummary = true
        print("🎟️ Free first ruck used")
        return true
    }
}
