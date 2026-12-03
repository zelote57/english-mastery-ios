# 05 — UI Flows (SwiftUI)

## Current status versus target
The navigation below includes the Milestone 4 local tutor integration, which still requires
physical-device verification. `ModelGateView` offers an optional model download or continuation
without AI. The same setup can be opened from Home. Skill and placement assessments show
deterministic feedback immediately and attempt an asynchronous local explanation when the model
is installed; the learner can continue without waiting. A separate diagnostic-only build presents the device benchmark
screen described in `06-roadmap-milestones.md`, without changing learner progress.
The diagnostic screen also offers model download and resumable foreground batches for synthetic
tutor cases; it has separate storage and does not access the learner's SwiftData container.
Milestone 4 also targets question-specific educational fallback explanations and reviewed
equivalent answers. An answer not in the accepted set must not be labelled linguistically
wrong without evidence.

The standard flows use a shared warm light/dark palette, native text styles, cards and buttons.
Assessment inputs remain shared with placement and missed-question practice; feedback keeps the
deterministic explanation above the experimental tutor. The visual update still requires CI and
physical-device checks, including Dynamic Type, VoiceOver, Reduce Motion and keyboard layouts.

### Feedback strategy and planned improvements
`AssessmentFeedbackSheet` keeps the deterministic card visible while the experimental AI
explanation appears after structural validation in a separate `Tutor IA · En pruebas` card. Live behavior still requires
device validation. Milestone 6 in the [roadmap](06-roadmap-milestones.md)
plans evidence-driven improvements to feedback, model setup and learning UX while retaining the
offline fallback and the existing language policy.

## Strict Language Separation Rule
- **App UI & Assessments (English):** SwiftUI navigation titles, labels, status badges, buttons (`"Start from Scratch"`, `"Take Placement Test"`, `"Start Test"`, `"Continue"`, `"Practice Missed Questions"`, `"Retry Test"`, `"Back to Home"`, `"Next Skill"`), and test prompts are in **English**, except tutor setup and tutor status/error messages, which are in Spanish.
- **Pedagogical Error Feedback (Spanish):** All RAG-generated and deterministic fallback explanations shown in the `TestView` error sheet and expanded inside `FeedbackView` MUST be in **Spanish** (with English example sentences).

## Navigation Map

```
App Launch
    │
    ▼
┌───────────────────┐
│  ModelGateView    │──── Downloading LLM weights ─────────▸ ProgressView
│                   │──── Ready & !hasCompletedOnboarding ─▸ OnboardingView
│                   │──── Ready & hasCompletedOnboarding  ─▸ HomeView
└───────────────────┘
    │
    ▼ (if !user.hasCompletedOnboarding)
┌───────────────────┐
│  OnboardingView   │──── "Start from Scratch" ───▸ Phase 1 (A1) ────▸ HomeView
│                   │──── "Take Placement Test" ──▸ PlacementTestView
└───────────────────┘                               (18 diagnostic Qs; immediate feedback)
                                                         │
                                                         ▼ (Phase K active; 1..K-1 = skippedPassed)
┌───────────────────┐                                    │
│     HomeView      │◂───────────────────────────────────┘
│                   │──── Dashboard: active phase (1..9), streakDays, progress
│                   │──── Skills & phases (✅ passed / ⏭️ skippedPassed / 🔵 available / 🔒 locked)
└───────────────────┘
    │
    ├──▸ SkillDetailView ──▸ bestScore, attempts count, 5-attempt trend, "Start Test"
    │
    ▼
┌───────────────────┐
│     TestView      │──── 15 shuffled questions + shuffled distractors
│                   │──── On 0.0 pt error: pauses & shows Spanish RAG feedback sheet
│                   │──── Requires active tap on "Continue" to advance
└───────────────────┘
    │
    ▼ (after Question 15)
┌───────────────────┐
│     FeedbackView    │──── Official Attempt.score (celebration if >= 0.80)
│                   │──── Expandable Spanish cards from AnswerRecord.ragFeedback
│                   │──── If failedQuestions non-empty: "Practice Missed Questions"
│                   │──── "Retry Test" / "Back to Home" / "Next Skill"
└───────────────────┘
    │
    ▼ (optional isolated reinforcement)
┌───────────────────┐
│ MistakeDrillView  │──── "Practice Missed Questions" loop until answered correctly
└───────────────────┘     (Strict Drill Score Isolation: never creates Attempt or mutates score)
```

## Main Views

### 1. `ModelGateView`
- Checks for a previously installed model and offers an optional, explicitly initiated download
  of approximately 1.8 GB (`Llama 3.2 3B`, 6 GB+ RAM & A13+ required; button disabled when unsupported), with percentage progress, an indeterminate verification state, and
  cancellation. Transient foreground connection drops retry automatically up to 3 attempts using `resumeData`, though suspension across backgrounding still requires restarting the download manually.
- The learner can continue without it or retry later from Home; loading the curriculum remains
  independent of model availability.

### 2. `OnboardingView` & `PlacementTestView`
- Initial database seeding automatically provisions a default local `User` (`name: "Learner"`, `hasCompletedOnboarding: false`), allowing onboarding without a separate registration screen.
- `OnboardingView` presents two English choices:
  - **"Start from Scratch"**: Sets Phase 1 (`A1`) `status = "available"`, Phases 2–9 `status = "locked"`, assigns `user.currentPhaseId` to Phase 1, sets `user.placementPhaseCode = nil`, and marks `user.hasCompletedOnboarding = true`.
  - **"Take Placement Test"**: Launches `PlacementTestView` with **18 diagnostic questions** (`attemptType: "placementTest"`, `skillId: nil`, `totalQuestions: 18` — 2 `isPlacementEligible` questions per phase from `A1` to `B2_ADV`). A zero-point answer immediately shows deterministic feedback and requires `"Continue"`; it may teach the learner before later questions. Target Phase $K$ is the first phase scoring below `2.0 / 2.0` points sequentially from `A1` (or Phase 9 `B2_ADV` if all 9 phases score `2.0`).
- On Placement Test completion at Phase $K$:
  - Phases $1 \dots K-1$ are set to `status = "skippedPassed"` (`SKIPPED_PASSED` — unlocked for optional practice).
  - Phase $K$ is set to `status = "available"`, `user.currentPhaseId` is set to Phase $K$'s `id`, and `user.placementPhaseCode` records Phase $K$'s `level`.
  - Phases $K+1 \dots 9$ remain `status = "locked"`, and `user.hasCompletedOnboarding = true`.

### 3. `HomeView`
- Header: `user.name`, `user.streakDays`, active phase (`1`–`9`, e.g., `"Phase B1 Initial — B1 Preliminary (Part 1)"`), and overall phase progress bar.
- Phase and skill list displaying all 4 states:
  - `passed` (`✅`): `skill.isPassed == true` (`bestScore >= 0.80`)
  - `skippedPassed` (`⏭️`): Phase marked `skippedPassed` (`1...K-1`) unlocked for optional practice
  - `available` (`🔵`): Active phase (`user.currentPhaseId`) or `completed` phase skill
  - `locked` (`🔒`): Phase ahead of `user.currentPhaseId`

### 4. `SkillDetailView`
- Skill title (`skillCode` + `topic`).
- `skill.bestScore` + total official `Attempt` count (`attemptType == "skillAssessment"`).
- Improvement trend chart across the **last 5 official attempts** sorted chronologically.
- Primary button: `"Start Test"` (launches 15-question assessment).

### 5. `TestView`
- Serves 15 questions one at a time with randomized question order and randomized `Question.distractors`.
- Progress bar: `Question X of 15`.
- **Immediate Wrong-Answer Interruption:** On a `0.0` pt error (`pointsEarned == 0.0`), test progression pauses immediately and presents `AssessmentFeedbackSheet`: an authoritative deterministic Spanish card renders immediately at the top (sourced from `QuestionFeedback` and saved to `AnswerRecord.ragFeedback`), while a secondary experimental `"Tutor IA · En pruebas"` card shows progress and then the structurally accepted on-device RAG + LLM explanation when a compatible local model is installed. Partial output is not shown. Progression remains paused until the user taps the English **"Continue"** button (cancelling any in-flight generation).
- Spelling errors score `0.0` and follow the same feedback and missed-question drill flow as other errors.

### 6. `FeedbackView` & `MistakeDrillView`
- Displays official `Attempt.score` immediately after question 15 (e.g., `"80%"`), with a celebration animation if `>= 0.80`.
- Expandable list of missed questions with Spanish explanations from `AnswerRecord.ragFeedback`.
- If `failedQuestions` (`pointsEarned == 0.0`) is non-empty, displays **"Practice Missed Questions"** button launching `MistakeDrillView` (loops only missed questions until answered correctly; strictly ephemeral with zero impact on `Attempt`, `Attempt.score`, `Skill.bestScore`, `Skill.isPassed`, or `user.currentPhaseId`).
- Secondary actions: `"Retry Test"`, `"Back to Home"`, `"Next Skill"`.

## App States
```swift
enum AppState {
    case gatingModel       // Verifying/provisioning local LLM weights in ModelGateView
    case onboarding        // OnboardingView ("Start from Scratch" vs "Take Placement Test")
    case placementTest     // PlacementTestView (18 diagnostic questions, immediate feedback)
    case home              // HomeView (9-phase dashboard with ✅ / ⏭️ / 🔵 / 🔒)
    case skillDetail       // SkillDetailView (skill progress and assessment entry)
    case testInProgress    // TestView (15-question skill assessment + error sheet)
    case reviewingFeedback // FeedbackView (official score + expandable RAG cards)
    case mistakeDrill      // MistakeDrillView ("Practice Missed Questions" isolated loop)
}
```
