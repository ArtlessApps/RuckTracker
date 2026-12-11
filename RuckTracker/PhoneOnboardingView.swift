import SwiftUI

/// New-user activation: pick a goal, set pack weight, start the first (free) ruck.
/// Plan-building questions live in `PlanBuilderView` (Plan tab). The Pro offer
/// comes after the first ruck (see `ActivationCoordinator`).
struct PhoneOnboardingView: View {
    @ObservedObject var userSettings = UserSettings.shared
    @Binding var hasCompletedOnboarding: Bool
    
    @State private var currentStep = 0
    @State private var selectedGoal: ActivationGoal?
    @State private var showingAuth = false
    
    private let stepCount = 2
    
    var body: some View {
        ZStack {
            AppColors.backgroundGradient.ignoresSafeArea()
            
            VStack(spacing: 0) {
                header
                
                Group {
                    if currentStep == 0 {
                        ActivationGoalStep(
                            selectedGoal: $selectedGoal,
                            isAuthenticated: CommunityService.shared.isAuthenticated,
                            onContinue: {
                                ActivationCoordinator.shared.goal = selectedGoal
                                currentStep = 1
                            },
                            onLogin: { showingAuth = true },
                            onSkip: { hasCompletedOnboarding = true }
                        )
                        .transition(.asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .leading)))
                    } else {
                        FirstRuckStep(
                            userSettings: userSettings,
                            onStart: startFirstRuck,
                            onNotNow: { hasCompletedOnboarding = true }
                        )
                        .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .trailing)))
                    }
                }
                .animation(.easeInOut, value: currentStep)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showingAuth) {
            AuthenticationView(onLoginSuccess: {
                // When user successfully logs in, skip onboarding and go to main app
                hasCompletedOnboarding = true
            })
        }
    }
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                if currentStep > 0 {
                    Button {
                        currentStep -= 1
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .foregroundColor(AppColors.textSecondary)
                    }
                    .accessibilityLabel("Back")
                }
                MARCHLogo(size: .small)
                Spacer()
            }
            
            HStack(spacing: 6) {
                ForEach(0..<stepCount, id: \.self) { index in
                    Capsule()
                        .fill(index <= currentStep ? AppColors.primary : AppColors.overlayWhiteMedium)
                        .frame(height: 4)
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 12)
    }
    
    /// Hand the ruck to the Ruck tab, which starts it as soon as it appears.
    private func startFirstRuck() {
        ActivationCoordinator.shared.pendingFirstRuckWeightLbs = userSettings.defaultRuckWeightInPounds()
        hasCompletedOnboarding = true
    }
}

// MARK: - Step 1: Goal

struct ActivationGoalStep: View {
    @Binding var selectedGoal: ActivationGoal?
    let isAuthenticated: Bool
    var onContinue: () -> Void
    var onLogin: () -> Void
    var onSkip: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("What brings you to MARCH?")
                    .font(.largeTitle).bold()
                    .foregroundColor(AppColors.textPrimary)
                Text("We'll help you get started.")
                    .font(.subheadline)
                    .foregroundColor(AppColors.textSecondary)
            }
            .padding(.top, 24)
            
            VStack(spacing: 12) {
                ForEach(ActivationGoal.allCases, id: \.self) { goal in
                    let selected = selectedGoal == goal
                    Button {
                        selectedGoal = goal
                    } label: {
                        HStack(spacing: 16) {
                            Image(systemName: goal.icon)
                                .font(.title3)
                                .frame(width: 28)
                            Text(goal.rawValue)
                                .font(.headline)
                                .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                        }
                        .foregroundColor(selected ? AppColors.primary : AppColors.textPrimary)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(AppColors.overlayWhite)
                        .cornerRadius(14)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(selected ? AppColors.primary : Color.clear, lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            
            Spacer()
            
            OnboardingPrimaryButton(title: "Continue", isEnabled: selectedGoal != nil, action: onContinue)
            
            // Returning users: sign in (or skip if a session was restored)
            Group {
                if isAuthenticated {
                    Button(action: onSkip) {
                        Text("Skip")
                            .foregroundColor(AppColors.textSecondary)
                            .fontWeight(.semibold)
                    }
                } else {
                    Button(action: onLogin) {
                        Text("Already have an account? \(Text("Sign in").foregroundStyle(AppColors.primary).fontWeight(.semibold))")
                            .foregroundStyle(AppColors.textSecondary)
                    }
                }
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
        .padding()
    }
}

// MARK: - Step 2: First Ruck

struct FirstRuckStep: View {
    @ObservedObject var userSettings: UserSettings
    var onStart: () -> Void
    var onNotNow: () -> Void
    
    @State private var packWeightInput = ""
    @State private var bodyWeightInput = ""
    // Unrounded values, so switching lb ↔ kg and back doesn't drift (180 → 82 → 181)
    @State private var packWeightExact: Double?
    @State private var bodyWeightExact: Double?
    @FocusState private var focusedField: Field?
    
    private enum Field { case pack, body }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ready for your first ruck?")
                        .font(.largeTitle).bold()
                        .foregroundColor(AppColors.textPrimary)
                    Text("Set your pack weight and step off. Your first ruck is free.")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textSecondary)
                }
                .padding(.top, 24)
                
                // Pack weight
                VStack(alignment: .leading, spacing: 8) {
                    Text("PACK WEIGHT")
                        .font(.caption).fontWeight(.semibold)
                        .foregroundColor(AppColors.textSecondary)
                    HStack {
                        TextField("20", text: $packWeightInput)
                            .keyboardType(.decimalPad)
                            .focused($focusedField, equals: .pack)
                            .font(.system(size: 48, weight: .bold))
                            .foregroundColor(AppColors.textPrimary)
                            .tint(AppColors.primary)
                            .accessibilityLabel("Pack weight")
                        Spacer()
                        OnboardingUnitSegmentControl(
                            selection: $userSettings.preferredWeightUnit,
                            options: Array(UserSettings.WeightUnit.allCases),
                            label: { $0.rawValue }
                        )
                    }
                }
                .padding()
                .background(AppColors.overlayWhite)
                .cornerRadius(16)
                
                // Body weight (needed for calorie estimates)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your weight")
                            .font(.subheadline).fontWeight(.semibold)
                            .foregroundColor(AppColors.textPrimary)
                        Text("Used for calorie estimates")
                            .font(.caption)
                            .foregroundColor(AppColors.textSecondary)
                    }
                    Spacer()
                    TextField("180", text: $bodyWeightInput)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .body)
                        .font(.title3).fontWeight(.semibold)
                        .foregroundColor(AppColors.textPrimary)
                        .tint(AppColors.primary)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        .accessibilityLabel("Your body weight")
                    Text(userSettings.preferredWeightUnit.rawValue)
                        .foregroundColor(AppColors.textSecondary)
                }
                .padding()
                .background(AppColors.overlayWhite)
                .cornerRadius(16)
                
                VStack(spacing: 10) {
                    FirstRuckFeatureRow(icon: "location.fill", text: "GPS distance & pace")
                    FirstRuckFeatureRow(icon: "flame.fill", text: "Calorie estimates that include your pack weight")
                    FirstRuckFeatureRow(icon: "applewatch", text: "Heart rate from Apple Watch, if you wear one")
                }
                
                if !isFormValid {
                    Text(validationMessage)
                        .font(.caption)
                        .foregroundColor(AppColors.accentWarm)
                }
                
                OnboardingPrimaryButton(title: "Start my ruck", isEnabled: isFormValid) {
                    focusedField = nil
                    saveWeights()
                    onStart()
                }
                .padding(.top, 8)
                
                Button {
                    focusedField = nil
                    if isFormValid { saveWeights() }
                    onNotNow()
                } label: {
                    Text("Not now — take me to the app")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textSecondary)
                        .frame(maxWidth: .infinity)
                }
                .padding(.bottom, 12)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            // The number pad has no return key; without this it covers "Start my ruck"
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
                    .fontWeight(.semibold)
            }
        }
        .onAppear {
            packWeightInput = String(format: "%.0f", userSettings.defaultRuckWeight)
            bodyWeightInput = String(format: "%.0f", userSettings.bodyWeight)
        }
        .onChange(of: userSettings.preferredWeightUnit) { _, newUnit in
            // Convert from the unrounded values so the numbers stay meaningful in the new unit
            let factor = newUnit == .kilograms ? 0.453592 : 1 / 0.453592
            if let pack = exactValue(packWeightExact, typed: packWeightInput) {
                packWeightExact = pack * factor
                packWeightInput = Self.display(pack * factor)
            }
            if let body = exactValue(bodyWeightExact, typed: bodyWeightInput) {
                bodyWeightExact = body * factor
                bodyWeightInput = Self.display(body * factor)
            }
        }
    }
    
    private static func display(_ value: Double) -> String {
        String(format: "%.0f", value)
    }
    
    /// The unrounded value if the field still shows it; otherwise what the user typed.
    private func exactValue(_ exact: Double?, typed: String) -> Double? {
        if let exact, Self.display(exact) == typed { return exact }
        return Double(typed)
    }
    
    private var isFormValid: Bool {
        guard let pack = Double(packWeightInput), let body = Double(bodyWeightInput) else { return false }
        return userSettings.isValidRuckWeight(pack) && userSettings.isValidBodyWeight(body)
    }
    
    private var validationMessage: String {
        let unit = userSettings.preferredWeightUnit
        let maxPack = unit == .pounds ? "100 lb" : "45 kg"
        let bodyRange = unit == .pounds ? "80–400 lb" : "36–180 kg"
        return "Pack weight can be up to \(maxPack); your weight should be \(bodyRange)."
    }
    
    private func saveWeights() {
        if let pack = exactValue(packWeightExact, typed: packWeightInput) { userSettings.defaultRuckWeight = pack }
        if let body = exactValue(bodyWeightExact, typed: bodyWeightInput) { userSettings.bodyWeight = body }
    }
}

private struct FirstRuckFeatureRow: View {
    let icon: String
    let text: String
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(AppColors.primary)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .foregroundColor(AppColors.textPrimary)
            Spacer()
        }
    }
}

struct OnboardingPrimaryButton: View {
    let title: String
    var isEnabled: Bool = true
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(isEnabled ? AppColors.primaryGradient : LinearGradient(colors: [Color.gray], startPoint: .leading, endPoint: .trailing))
                .foregroundColor(AppColors.textPrimary)
                .cornerRadius(14)
        }
        .disabled(!isEnabled)
    }
}

// MARK: - Shared controls

/// Two-option control with readable inactive labels on dark onboarding cards (replaces `SegmentedPickerStyle`).
private struct OnboardingUnitSegmentControl<Option: Hashable>: View {
    @Binding var selection: Option
    let options: [Option]
    let label: (Option) -> String
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button {
                    selection = option
                } label: {
                    Text(label(option))
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundColor(selected ? AppColors.textOnLight : AppColors.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(selected ? Color.white : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(width: 128)
        .background(AppColors.overlayWhiteMedium)
        .cornerRadius(10)
    }
}

// MARK: - Plan Builder Steps (used by PlanBuilderView)

struct GoalSelectionStep: View {
    @Binding var selectedGoal: RuckingGoal
    var nextAction: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("What are we training for?")
                .font(.title).bold().foregroundColor(AppColors.textPrimary)
            
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(RuckingGoal.allCases, id: \.self) { goal in
                        Button(action: {
                            selectedGoal = goal
                            nextAction()
                        }) {
                            HStack {
                                Image(systemName: goal.icon)
                                    .frame(width: 30)
                                Text(goal.rawValue)
                                    .font(.headline)
                                Spacer()
                                if selectedGoal == goal {
                                    Image(systemName: "checkmark.circle.fill")
                                }
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(AppColors.overlayWhite)
                            .cornerRadius(12)
                    .foregroundColor(selectedGoal == goal ? AppColors.primary : AppColors.textPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                        .stroke(selectedGoal == goal ? AppColors.primary : Color.clear, lineWidth: 2)
                            )
                        }
                    }
                }
            }
        }
        .padding()
    }
}

struct ExperienceSelectionStep: View {
    @Binding var selectedExperience: ExperienceLevel
    var nextAction: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("What is your baseline?")
                .font(.title).bold().foregroundColor(AppColors.textPrimary)
            
            ForEach(ExperienceLevel.allCases, id: \.self) { level in
                Button(action: {
                    selectedExperience = level
                    nextAction()
                }) {
                    HStack {
                        Text(level.rawValue)
                            .font(.headline)
                        Spacer()
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(AppColors.overlayWhite)
                    .cornerRadius(12)
                    .foregroundColor(AppColors.textPrimary)
                }
            }
            Spacer()
        }
        .padding()
    }
}

struct TrainingDaysSelectionStep: View {
    @Binding var selectedDays: [Int]
    var nextAction: () -> Void
    
    private let orderedWeekdays = [2, 3, 4, 5, 6, 7, 1] // Mon-Sun display order
    private let calendar = Calendar.current
    
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("When do you want to train?")
                .font(.title).bold().foregroundColor(AppColors.textPrimary)
            
            Text("Pick the days you can consistently ruck. We'll schedule workouts around your life.")
                .font(.subheadline)
                .foregroundColor(AppColors.textSecondary)
            
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(orderedWeekdays, id: \.self) { day in
                    Button(action: { toggle(day) }) {
                        VStack(spacing: 8) {
                            Text(shortLabel(for: day))
                                .font(.headline)
                            Text(longLabel(for: day))
                                .font(.caption2)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(isSelected(day) ? AppColors.primary : AppColors.textPrimary.opacity(0.1))
                        .foregroundColor(AppColors.textPrimary)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                            .stroke(isSelected(day) ? AppColors.primary : Color.clear, lineWidth: 2)
                        )
                    }
                }
            }
            
            Spacer()
            
            Button(action: nextAction) {
                Text("Lock Schedule")
                    .bold()
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(selectedDays.isEmpty ? AppColors.accentWarm.opacity(0.3) : AppColors.primary)
                    .foregroundColor(AppColors.textPrimary)
                    .cornerRadius(12)
            }
            .disabled(selectedDays.isEmpty)
        }
        .padding()
    }
    
    private func toggle(_ day: Int) {
        if let index = selectedDays.firstIndex(of: day) {
            selectedDays.remove(at: index)
        } else {
            selectedDays.append(day)
        }
    }
    
    private func isSelected(_ day: Int) -> Bool {
        selectedDays.contains(day)
    }
    
    private func shortLabel(for day: Int) -> String {
        let index = (day - 1 + 7) % 7
        return calendar.shortWeekdaySymbols[index]
    }
    
    private func longLabel(for day: Int) -> String {
        let index = (day - 1 + 7) % 7
        return calendar.weekdaySymbols[index]
    }
}

struct BaselineMetricsStep: View {
    @Binding var baselinePace: String
    @Binding var baselineDistance: String
    var nextAction: () -> Void
    
    // These will be the user's selections (we'll convert to strings later)
    @State private var selectedPaceLevel: PaceLevel = .moderate
    @State private var selectedDistanceLevel: DistanceLevel = .moderate
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Calibrate your plan")
                        .font(.title).bold().foregroundColor(AppColors.textPrimary)
                    
                    Text("Tell us your current comfortable rucking pace so we can scale your training.")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textSecondary)
                }
                
                // PACE SELECTION (multiple choice)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your comfortable rucking pace:")
                        .font(.headline)
                        .foregroundColor(AppColors.textPrimary)
                    
                    ForEach(PaceLevel.allCases, id: \.self) { level in
                        Button(action: {
                            selectedPaceLevel = level
                        }) {
                            HStack {
                                // Icon based on pace
                                Text(level.emoji)
                                    .font(.title2)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(level.label)
                                        .font(.headline)
                                        .foregroundColor(AppColors.textPrimary)
                                    
                                    Text(level.description)
                                        .font(.caption)
                                        .foregroundColor(AppColors.textSecondary)
                                }
                                
                                Spacer()
                                
                                if selectedPaceLevel == level {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(AppColors.primary)
                                }
                            }
                            .padding()
                            .background(AppColors.overlayWhite)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(selectedPaceLevel == level ? AppColors.primary : Color.clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                
                // DISTANCE SELECTION (multiple choice)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Longest recent ruck:")
                        .font(.headline)
                        .foregroundColor(AppColors.textPrimary)
                    
                    ForEach(DistanceLevel.allCases, id: \.self) { level in
                        Button(action: {
                            selectedDistanceLevel = level
                        }) {
                            HStack {
                                // Icon
                                Image(systemName: level.icon)
                                    .font(.title3)
                                    .foregroundColor(AppColors.primary)
                                    .frame(width: 30)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(level.label)
                                        .font(.headline)
                                        .foregroundColor(AppColors.textPrimary)
                                    
                                    Text(level.description)
                                        .font(.caption)
                                        .foregroundColor(AppColors.textSecondary)
                                }
                                
                                Spacer()
                                
                                if selectedDistanceLevel == level {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(AppColors.primary)
                                }
                            }
                            .padding()
                            .background(AppColors.overlayWhite)
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(selectedDistanceLevel == level ? AppColors.primary : Color.clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                
                // Reassurance text
                Text("Don't worry - we'll adjust after your first workout")
                    .font(.caption)
                    .foregroundColor(AppColors.textSecondary.opacity(0.7))
                    .italic()
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                
                // Continue button
                Button(action: {
                    // Convert selections to strings before continuing
                    baselinePace = String(selectedPaceLevel.paceValue)
                    baselineDistance = String(selectedDistanceLevel.distanceValue)
                    nextAction()
                }) {
                    Text("Continue")
                        .bold()
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(AppColors.primaryGradient)
                        .foregroundColor(AppColors.textPrimary)
                        .cornerRadius(12)
                }
                .padding(.top, 8)
            }
            .padding()
        }
    }
}

// MARK: - Supporting Enums

// This defines the pace options users can choose from
enum PaceLevel: CaseIterable {
    case slow
    case moderate
    case fast
    case veryFast
    
    var emoji: String {
        switch self {
        case .slow: return "🐌"
        case .moderate: return "🚶"
        case .fast: return "⚡"
        case .veryFast: return "🏃"
        }
    }
    
    var label: String {
        switch self {
        case .slow: return "Slow"
        case .moderate: return "Moderate"
        case .fast: return "Fast"
        case .veryFast: return "Very Fast"
        }
    }
    
    var description: String {
        switch self {
        case .slow: return "20+ min/mile - Taking it easy"
        case .moderate: return "16-20 min/mile - Steady pace"
        case .fast: return "12-16 min/mile - Pushing myself"
        case .veryFast: return "<12 min/mile - Near running"
        }
    }
    
    var paceValue: Int {
        switch self {
        case .slow: return 22
        case .moderate: return 18
        case .fast: return 14
        case .veryFast: return 11
        }
    }
}

// This defines the distance options users can choose from
enum DistanceLevel: CaseIterable {
    case beginner
    case moderate
    case advanced
    case elite
    
    var icon: String {
        switch self {
        case .beginner: return "figure.walk"
        case .moderate: return "figure.walk.motion"
        case .advanced: return "figure.hiking"
        case .elite: return "figure.run"
        }
    }
    
    var label: String {
        switch self {
        case .beginner: return "1-2 miles"
        case .moderate: return "3-5 miles"
        case .advanced: return "6-10 miles"
        case .elite: return "10+ miles"
        }
    }
    
    var description: String {
        switch self {
        case .beginner: return "Just getting started"
        case .moderate: return "Building endurance"
        case .advanced: return "Strong base fitness"
        case .elite: return "Experienced rucker"
        }
    }
    
    var distanceValue: Int {
        switch self {
        case .beginner: return 2
        case .moderate: return 4
        case .advanced: return 8
        case .elite: return 12
        }
    }
}

struct TerrainStep: View {
    @Binding var hasHills: Bool
    @Binding var hasStairs: Bool
    var nextAction: () -> Void
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Training environment")
                        .font(.title).bold().foregroundColor(AppColors.textPrimary)
                    
                    Text("We'll adapt your program to match your terrain.")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textSecondary)
                }
                
                // TERRAIN SELECTION (checkbox style - all valid)
                VStack(alignment: .leading, spacing: 12) {
                    Text("What terrain do you have access to?")
                        .font(.headline)
                        .foregroundColor(AppColors.textPrimary)
                    
                    Text("Select all that apply")
                        .font(.caption)
                        .foregroundColor(AppColors.textSecondary.opacity(0.7))
                    
                    // Hills checkbox
                    Button(action: { hasHills.toggle() }) {
                        HStack {
                            Image(systemName: hasHills ? "checkmark.square.fill" : "square")
                                .foregroundColor(hasHills ? AppColors.primary : AppColors.textSecondary)
                                .font(.title2)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Hills nearby")
                                    .font(.headline)
                                    .foregroundColor(AppColors.textPrimary)
                                
                                Text("Adds elevation workouts")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                            
                            Spacer()
                        }
                        .padding()
                        .background(AppColors.overlayWhite)
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    // Stairs checkbox
                    Button(action: { hasStairs.toggle() }) {
                        HStack {
                            Image(systemName: hasStairs ? "checkmark.square.fill" : "square")
                                .foregroundColor(hasStairs ? AppColors.primary : AppColors.textSecondary)
                                .font(.title2)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Stairs or buildings")
                                    .font(.headline)
                                    .foregroundColor(AppColors.textPrimary)
                                
                                Text("Enables stair workouts")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                            
                            Spacer()
                        }
                        .padding()
                        .background(AppColors.overlayWhite)
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    // Flat terrain (always available, just informational)
                    HStack {
                        Image(systemName: "checkmark.square.fill")
                            .foregroundColor(AppColors.accentGreen)
                            .font(.title2)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Flat terrain")
                                .font(.headline)
                                .foregroundColor(AppColors.textPrimary)
                            
                            Text("Core rucking workouts")
                                .font(.caption)
                                .foregroundColor(AppColors.textSecondary)
                        }
                        
                        Spacer()
                    }
                    .padding()
                    .background(AppColors.overlayWhiteLight)
                    .cornerRadius(12)
                }
                
                // Continue button
                Button(action: nextAction) {
                    Text("Continue")
                        .bold()
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(AppColors.primaryGradient)
                        .foregroundColor(AppColors.textPrimary)
                        .cornerRadius(12)
                }
                .padding(.top, 8)
            }
            .padding()
        }
    }
}

struct EventStep: View {
    @Binding var eventDate: Date
    var nextAction: () -> Void
    
    @State private var hasEvent: Bool = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Header
                VStack(alignment: .leading, spacing: 8) {
                    Text("Training for something specific?")
                        .font(.title).bold().foregroundColor(AppColors.textPrimary)
                    
                    Text("We'll build your timeline around your goal.")
                        .font(.subheadline)
                        .foregroundColor(AppColors.textSecondary)
                }
                
                // Yes/No selection
                VStack(alignment: .leading, spacing: 12) {
                    Button(action: { hasEvent = false }) {
                        HStack {
                            Image(systemName: !hasEvent ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(AppColors.primary)
                                .font(.title2)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("No specific event")
                                    .font(.headline)
                                    .foregroundColor(AppColors.textPrimary)
                                
                                Text("Just getting stronger")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                            
                            Spacer()
                        }
                        .padding()
                        .background(!hasEvent ? AppColors.primary.opacity(0.2) : AppColors.overlayWhite)
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    Button(action: { hasEvent = true }) {
                        HStack {
                            Image(systemName: hasEvent ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(AppColors.primary)
                                .font(.title2)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Yes, I have an event")
                                    .font(.headline)
                                    .foregroundColor(AppColors.textPrimary)
                                
                                Text("Race, challenge, or goal date")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                            
                            Spacer()
                        }
                        .padding()
                        .background(hasEvent ? AppColors.primary.opacity(0.2) : AppColors.overlayWhite)
                        .cornerRadius(12)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                
                // Event date picker (only show if they have an event)
                if hasEvent {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("When is your event?")
                            .font(.headline)
                            .foregroundColor(AppColors.textPrimary)
                        
                        DatePicker("", selection: $eventDate, in: Date()..., displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .padding()
                            .background(AppColors.overlayWhite)
                            .cornerRadius(12)
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                
                // Continue button
                Button(action: nextAction) {
                    Text("Continue")
                        .bold()
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(AppColors.primaryGradient)
                        .foregroundColor(AppColors.textPrimary)
                        .cornerRadius(12)
                }
                .padding(.top, 8)
            }
            .padding()
        }
        .animation(.easeInOut, value: hasEvent)
    }
}

/// Plan reveal. Everything shown comes from the generated plan, scheduled the same way
/// the Plan tab schedules it, so the preview matches what the user will actually get.
struct ProgramRecommendationStep: View {
    let plan: MarchPlanGenerator.GeneratedPlan?
    let preferredDays: [Int]
    @ObservedObject var userSettings: UserSettings
    var nextAction: () -> Void
    
    private var programTitle: String { plan?.program.title ?? MarchPlanGenerator.programTitle }
    
    @State private var showContent = false // For animation
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer()
                    .frame(height: 20)
                
                // Build-up text
                if showContent {
                    VStack(spacing: 8) {
                        Text("Your Personalized Program")
                            .font(.subheadline)
                            .foregroundColor(AppColors.textSecondary)
                            .tracking(2)
                        
                        // Program title - BIG and bold
                        Text(programTitle)
                            .font(.system(size: 32, weight: .black))
                            .foregroundColor(AppColors.primary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                    .transition(.scale.combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7), value: showContent)
                }
                
                if showContent {
                    // Program details card
                    VStack(spacing: 16) {
                        HStack(spacing: 30) {
                            // Duration
                            VStack(spacing: 4) {
                                Text(programDuration)
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundColor(AppColors.textPrimary)
                                Text(programDuration == "1" ? "week" : "weeks")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                            
                            Divider()
                                .frame(height: 40)
                                .background(AppColors.overlayWhiteStrong)
                            
                            // Frequency
                            VStack(spacing: 4) {
                                Text(programFrequency)
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .foregroundColor(AppColors.textPrimary)
                                Text("days/week")
                                    .font(.caption)
                                    .foregroundColor(AppColors.textSecondary)
                            }
                        }
                        .padding()
                        .background(AppColors.overlayWhiteLight)
                        .cornerRadius(16)
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.2), value: showContent)
                }
                
                if showContent {
                    // Week 1 Preview
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Week 1 Preview")
                            .font(.headline)
                            .foregroundColor(AppColors.textPrimary)
                        
                        // The real first week, on the user's chosen days
                        VStack(spacing: 12) {
                            ForEach(firstWeek) { workout in
                                WorkoutPreviewRow(
                                    day: Self.weekdayFormatter.string(from: workout.date),
                                    workout: previewText(for: workout)
                                )
                            }
                        }
                    }
                    .padding()
                    .background(AppColors.overlayWhiteLight)
                    .cornerRadius(16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.4), value: showContent)
                }
                
                if showContent {
                    // Value prop reminder
                    VStack(spacing: 8) {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(AppColors.accentGreen)
                            Text("Scheduled on YOUR training days")
                                .font(.subheadline)
                                .foregroundColor(AppColors.textSecondary)
                            Spacer()
                        }
                        
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(AppColors.accentGreen)
                            Text("Pack weight builds week by week")
                                .font(.subheadline)
                                .foregroundColor(AppColors.textSecondary)
                            Spacer()
                        }
                        
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(AppColors.accentGreen)
                            Text("Paced from YOUR current fitness")
                                .font(.subheadline)
                                .foregroundColor(AppColors.textSecondary)
                            Spacer()
                        }
                    }
                    .padding()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.6), value: showContent)
                }
                
                Spacer()
                
                if showContent {
                    // CTA button
                    Button(action: nextAction) {
                        Text("Start Training")
                            .bold()
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(AppColors.primaryGradient)
                            .foregroundColor(AppColors.textPrimary)
                            .cornerRadius(12)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.8), value: showContent)
                }
            }
        }
        .onAppear {
            // Trigger the reveal animation after a short delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                showContent = true
            }
        }
    }
    
    // MARK: - Derived from the generated plan
    
    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter
    }()
    
    /// Same scheduling the Plan tab uses, starting today.
    private var schedule: [ScheduledWorkout] {
        guard let plan else { return [] }
        return ProgramScheduler.generateSchedule(for: plan.weeks, startDate: Date(), preferredDays: preferredDays)
    }
    
    private var firstWeek: [ScheduledWorkout] {
        schedule.filter { $0.weekNumber == 1 }
    }
    
    /// Calendar weeks the plan spans on the chosen days (fewer days → more weeks).
    private var programDuration: String {
        "\(schedule.last?.weekNumber ?? plan?.program.durationWeeks ?? 0)"
    }
    
    private var programFrequency: String {
        "\(preferredDays.count)"
    }
    
    private func previewText(for workout: ScheduledWorkout) -> String {
        var parts: [String] = [workout.workoutType.capitalized]
        
        if let miles = plan?.weeks
            .flatMap(\.workouts)
            .first(where: { $0.id.uuidString == workout.workoutID })?
            .distanceMiles {
            let unit = userSettings.preferredDistanceUnit
            let value = unit == .miles ? miles : miles / unit.conversionToMiles
            // Up to 2 decimals, like the Plan tab ("3.25", "2.0")
            let formatted = value.formatted(.number.precision(.fractionLength(1...2)))
            parts.append("\(formatted) \(unit.rawValue)")
        }
        
        // Generator weights are in the user's weight unit (it reads defaultRuckWeight)
        if let weight = plan?.weeks.first(where: { $0.weekNumber == 1 })?.baseWeightLbs {
            parts.append(String(format: "%.0f %@", weight, userSettings.preferredWeightUnit.rawValue))
        }
        
        return parts.joined(separator: " • ")
    }
}

// MARK: - Supporting Views

struct WorkoutPreviewRow: View {
    let day: String
    let workout: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Day indicator
            Circle()
                .fill(AppColors.primary.opacity(0.3))
                .frame(width: 8, height: 8)
                .padding(.top, 6)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(day)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundColor(AppColors.primary)
                    .textCase(.uppercase)
                
                Text(workout)
                    .font(.subheadline)
                    .foregroundColor(AppColors.textPrimary)
            }
            
            Spacer()
        }
    }
}

