import SwiftUI

/// Builds (or rebuilds) the personalized training plan from the Plan tab.
/// These questions used to be part of first-run onboarding; they now come after the
/// user has done a ruck. Non-subscribers see the Pro offer once the plan is ready.
struct PlanBuilderView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var userSettings = UserSettings.shared
    @ObservedObject private var programService = LocalProgramService.shared
    @ObservedObject private var premiumManager = PremiumManager.shared

    @State private var step = 0
    @State private var generatedPlan: MarchPlanGenerator.GeneratedPlan?
    @State private var baselinePaceInput = "16"
    @State private var baselineDistanceInput = "4"
    @State private var eventDate = Date().addingTimeInterval(60 * 60 * 24 * 30)
    @State private var hillAccess = true
    @State private var stairsAccess = false
    @State private var showingPaywall = false

    private let stepCount = 7

    var body: some View {
        NavigationStack {
            ZStack {
                AppColors.backgroundGradient.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        ForEach(0..<stepCount, id: \.self) { index in
                            Capsule()
                                .fill(index <= step ? AppColors.primary : AppColors.overlayWhiteMedium)
                                .frame(height: 4)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    currentStep
                        .animation(.easeInOut, value: step)
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if step > 0 {
                        Button {
                            step -= 1
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .accessibilityLabel("Back")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
            .tint(AppColors.primary)
        }
        .preferredColorScheme(.dark)
        .onAppear {
            baselinePaceInput = String(format: "%.0f", userSettings.baselinePaceMinutesPerMile)
            baselineDistanceInput = String(format: "%.0f", userSettings.baselineLongestDistanceMiles)
            eventDate = userSettings.targetEventDate ?? eventDate
            hillAccess = userSettings.hasHillAccess
            stairsAccess = userSettings.hasStairsAccess
        }
        .sheet(isPresented: $showingPaywall, onDismiss: { dismiss() }) {
            SubscriptionPaywallView(context: .planGeneration)
        }
    }

    @ViewBuilder
    private var currentStep: some View {
        switch step {
        case 0:
            GoalSelectionStep(selectedGoal: $userSettings.ruckingGoal, nextAction: next)
        case 1:
            ExperienceSelectionStep(selectedExperience: $userSettings.experienceLevel, nextAction: next)
        case 2:
            BaselineMetricsStep(
                baselinePace: $baselinePaceInput,
                baselineDistance: $baselineDistanceInput,
                nextAction: { applyBaselines(); next() }
            )
        case 3:
            TerrainStep(
                hasHills: $hillAccess,
                hasStairs: $stairsAccess,
                nextAction: { applyTerrain(); next() }
            )
        case 4:
            EventStep(
                eventDate: $eventDate,
                nextAction: { userSettings.targetEventDate = eventDate; next() }
            )
        case 5:
            TrainingDaysSelectionStep(
                selectedDays: $userSettings.preferredTrainingDays,
                nextAction: { generatePlan(); next() }
            )
        default:
            ProgramRecommendationStep(
                plan: generatedPlan,
                preferredDays: userSettings.preferredTrainingDays,
                userSettings: userSettings,
                nextAction: finish
            )
        }
    }

    private func next() {
        step = min(step + 1, stepCount - 1)
    }

    private func applyBaselines() {
        if let pace = Double(baselinePaceInput) {
            userSettings.baselinePaceMinutesPerMile = pace
        }
        if let distance = Double(baselineDistanceInput) {
            userSettings.baselineLongestDistanceMiles = distance
        }
    }

    private func applyTerrain() {
        userSettings.hasHillAccess = hillAccess
        userSettings.hasStairsAccess = stairsAccess
    }

    /// Generate after every answer is in, so baselines, terrain, event date and days shape the plan.
    private func generatePlan() {
        let generated = MarchPlanGenerator.generatePlan(for: userSettings)
        programService.upsertMarchProgram(generated)
        generatedPlan = generated
        userSettings.activeProgramID = generated.program.id.uuidString
    }

    private func finish() {
        if premiumManager.isPremiumUser {
            dismiss()
        } else {
            showingPaywall = true
        }
    }
}
