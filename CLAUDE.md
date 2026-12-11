# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**MARCH** (bundle: `Artless.RuckTracker`; Watch: `Artless.RuckTracker.watchkitapp`) is an iOS fitness app for rucking clubs. It has two targets: the main iPhone app (`RuckTracker`) and an Apple Watch companion app (`RuckTracker Watch App`). The repo also holds:

- `march-website/` — Next.js marketing website
- `RuckTrackerAndroid/` — native Android port (Kotlin, Jetpack Compose, Hilt, Room, Play Billing) that shares the same Supabase backend; see its own `README.md`. Backend or schema changes affect both apps.
- `docs/` — Supabase SQL (`DATABASE_SCHEMA.sql`, migrations/functions to run by hand in the Supabase SQL editor), role/permission references, and per-release kits (`RELEASE_x.y.md`: pre-submit checklist, App Store notes, customer replies)

`RuckTracker 2/` and `docs 2/` are untracked, empty Finder duplicates; ignore them.

## Building the iOS App

Build and run through Xcode — open `RuckTracker.xcodeproj`. There is no build script, but the `RuckTracker` and `RuckTracker Watch App` schemes are shared, so a compile check from the CLI works:

```bash
xcodebuild -project RuckTracker.xcodeproj -scheme RuckTracker -destination 'generic/platform=iOS Simulator' build
```

Dependencies (e.g. the Supabase Swift SDK) are added as packages in Xcode; there is no CocoaPods or `Package.swift`.

- **File membership**: The targets use Xcode file-system-synchronized groups, so a new `.swift` file placed under `RuckTracker/` or `RuckTracker Watch App/` joins that target automatically; no `project.pbxproj` edit is needed.
- **Versioning**: `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` are set in four build configurations in `project.pbxproj` (iPhone and Watch, Debug and Release). Bump all four together; commits name the version as `3.9.1 (2)`.
- **StoreKit Testing**: Use `MARCHSubscriptions.storekit` (project root) as the StoreKit configuration file in the scheme to test subscriptions without real purchases.
- **Deployment targets**: iOS 26.0, watchOS 11.5 (set in `project.pbxproj`), so iOS 17+ SwiftUI APIs are fine to use
- **No automated tests** exist; testing is manual on-device or in the simulator.

## Website (march-website/)

Next.js 15 + React 19 + TypeScript + Tailwind CSS project.

```bash
cd march-website
npm run dev      # local dev server
npm run build    # production build
npm run lint     # ESLint
```

## Architecture

### App Entry & Navigation

- `RuckTrackerApp.swift` — App entry point, initializes singletons on launch
- `ContentView.swift` — Root: drives Splash → Onboarding → Main flow based on auth state
- `MainTabView.swift` — 5-tab bottom navigation (Home, Plan, Community, Leaderboard, Settings)

### Singleton Managers

Core business logic lives in singleton classes accessed via `.shared`:

| Manager | Responsibility |
|---|---|
| `CommunityService` | All Supabase operations (profiles, clubs, events, feed, leaderboards) |
| `WorkoutManager` | Active workout session via `HKWorkoutSession` |
| `WorkoutDataManager` | Persistent local workout storage (Core Data) |
| `HealthManager` | HealthKit permissions and data queries |
| `StoreKitManager` | StoreKit 2 in-app purchase flow |
| `PremiumManager` | Subscription status; ambassador logic (5+ club members = free Premium) |
| `WatchConnectivityManager` | iPhone ↔ Watch sync via `WCSession` |
| `ChallengeManager` | Challenge enrollment and completion tracking |

### Data Persistence

- **Core Data**: Two separate models — `RuckTracker.xcdatamodel` (iPhone) and `RuckTracker Watch App.xcdatamodel` (Watch) — for workouts, challenges, and program progress.
- **Supabase (PostgreSQL)**: All cloud data — user profiles, clubs, events, RSVPs, posts, leaderboards, subscriptions. The Supabase URL and anon key are hardcoded in `CommunityService.swift`.
- **UserDefaults/AppStorage**: Per-user preferences via `UserSettings.shared`.

### Auth Flow

Supabase auth with email/password (`CommunityService.swift`) and Sign in with Apple (`CommunityService+Apple.swift`). On cold launch, `CommunityService.restoreSessionIfNeeded()` reloads the persisted session from Keychain. The deep link scheme `rucktracker://` is registered for OAuth callbacks.

### Key Supabase Tables

`profiles`, `clubs`, `club_members` (roles: founder/leader/member), `club_events`, `event_rsvps`, `club_posts`, `club_post_comments`, `user_subscriptions`, `leaderboards`, `user_badges`

### Premium / Subscriptions

- Products: `com.artless.rucktracker.premium.monthly` ($4.99/mo), `com.artless.rucktracker.premium.yearly` ($39.99/yr)
- `StoreKitManager` handles purchases; `PremiumManager` gates features
- Ambassador path: club founders with 5+ active members get Premium for free

### Watch App

Separate target sharing data via `WatchConnectivityManager` (`sendMessage` for live updates, `transferUserInfo` for workouts queued while the phone app is backgrounded). The Watch app has its own Core Data model and workout session management.

Several files exist under the same name in both targets but are separate, diverged copies, not shared sources: `WorkoutTransferModel.swift`, `WorkoutManager.swift`, `WorkoutDataManager.swift`, `HealthManager.swift`, `UserSettings.swift`, `CalorieCalculator.swift`, `WatchConnectivityManager.swift`, and others. A change to one does not reach the other. `WorkoutTransferModel` is the wire format between the devices, so changes to it must be mirrored on both sides.

### Models & Services

- `RuckTracker/Models/` — `EventModels.swift` (events, RSVPs, waivers, emergency contacts), `BadgeModel.swift`, `ChallengeModels.swift`, `Program.swift`
- `RuckTracker/Services/` — `CommunityService.swift` (largest file, ~2,200 lines, all Supabase ops), `ShareCardRenderer.swift` (generates shareable workout summary images), `DeepLinkManager.swift`, `EventNotificationService.swift`
- Training programs, challenges and playlists are bundled JSON files in `RuckTracker/` (`Programs.json`, `ProgramWeeks.json`, `Challenges.json`, `*Workouts.json`, `*Playlists.json`), loaded by the `Local*Loader` / `Local*Service` classes in `Services/`. Personalized plans come from `MarchPlanGenerator` and `MarchAdaptationEngine`.

### UI Patterns

- SwiftUI throughout with `@StateObject`, `@ObservedObject`, and `@EnvironmentObject` for dependency injection
- Combine `@Published` properties drive reactive UI updates
- Several views are very large (e.g., `PhoneOnboardingView.swift`, `CommunityTribeView.swift` are ~1,600 lines each)
- Debug logging uses emoji-prefixed tags (🏥 HealthKit, 🔑 auth, 🛒 StoreKit, etc.)
