# 06 — Roadmap & Milestones

## Build Milestones

### 🏗️ Milestone 0 — Scaffolding
- [x] Create project folder structure
- [x] Configure `Project.yml` for XcodeGen
- [x] Generate clean `.xcodeproj`
- [x] Configure GitHub Actions CI/CD
- [x] Verify that the project builds empty on simulator

### 🧱 Milestone 1 — Data Models + SwiftData
- [x] Implement entities aligned with `04-data-models.json`: `User`, `Phase`, `Skill`, `Question`, `Attempt`, `AnswerRecord`
- [x] Configure `ModelContainer` and `ModelConfiguration`
- [x] Seed initial data (`Resources/seed-curriculum.json`): 9 phases (`A1` to `B2_ADV`), 29 skills, `>15` questions per skill, and 18 `isPlacementEligible` diagnostic questions (2 per phase)
- [x] Persistence, deterministic binary grading, placement routing, and drill-isolation unit tests
- [x] Reconcile versioned bundled curriculum by stable IDs without resetting learner progress or historical scores

### 🎨 Milestone 2 — Main UI (without RAG)
- [x] `ModelGateView` (placeholder without real download)
- [x] `OnboardingView` (`"Start from Scratch"` vs `"Take Placement Test"`) & `PlacementTestView` (18 diagnostic questions, marking `1...K-1` as `skippedPassed`; immediate deterministic feedback was added in Milestone 4)
- [x] `HomeView` with 9-phase skills list supporting all 4 states (`passed` `✅`, `skippedPassed` `⏭️`, `available` `🔵`, `locked` `🔒`)
- [x] `SkillDetailView` with 5-attempt history
- [x] `TestView` with 15-question shuffled flow and immediate wrong-answer sheet (`"Continue"` button) rendering the deterministic 3-heading Spanish fallback card (`### 💡 ¿Qué ocurrió?`, `### 📘 Regla clave`, `### 🔍 Ejemplos prácticos`)
- [x] `FeedbackView` with official score summary, expandable 3-heading Spanish fallback cards, and `MistakeDrillView` (`"Practice Missed Questions"` isolated loop)

#### Standard app physical-device verification
- [ ] Install the unsigned standard IPA with Sideloadly and verify the normal app on an iPhone.
- [ ] Verify offline onboarding, an assessment with an incorrect or misspelled answer, the
  explanation and missed-question drill, then restart the app and confirm the saved score.

Actions publishes the standard IPA separately from the diagnostic IPA, with its commit and
SHA-256 checksum. The diagnostic device build uses `com.englishmastery.diagnostic`, distinct
from the standard app, and therefore has separate app-private storage. Installation and signing
must still be checked on the actual device; do not uninstall the existing standard app to
resolve a signing failure without considering the loss of its local data. Pushes whose commit
message contains `[diagnostic-only]` skip the standard IPA, while retaining simulator build and
test checks. The standard app does not export a diagnostic report.

The owner reported that the standard app opened and assessments worked without internet,
including incorrect answers, and that results were retained in history. The owner also reported
that feedback was too generic and that valid alternative translations could be rejected; these
are addressed in Milestone 4. The report did not separately establish every item in the
checklist above.

### 🔍 Milestone 3 — RAG Pipeline
- [x] Markdown/PDF parser with PDFKit
- [x] Document chunking (~225 words as an approximate 300-token target) with 9-phase `level` metadata (`A1` to `B2_ADV`)
- [x] Embeddings with `NLEmbedding`
- [x] In-memory VectorStore with cosine similarity search
- [x] Pipeline unit tests
- [x] Add grammar, Spanish-interference, and prompt-template knowledge assets for all 29 skills and 9 phases
- [x] Evaluate retrieval relevance against representative seeded mistakes across all 29 skills
- [x] Produce a device-compatible unsigned diagnostic IPA in GitHub Actions for personal installation with Sideloadly
- [x] Add a diagnostic-only screen to run the benchmark on a device and export the results
- [x] Install the IPA, execute the diagnostic offline on a physical iPhone, and review the resulting evidence

The simulator retrieval benchmark uses 36 zero-point answers from 29 skills. The explicitly
selected rule appeared in the filtered top three for 36/36 queries and ranked first for 33/36.
This representative sample does not establish relevance for every question or unfiltered
search. The diagnostic and standard builds and 44 tests passed in
[GitHub Actions run 46074217849](https://github.com/zelote57/english-mastery-ios/actions/runs/46074217849)
for commit `c119781`. The exported physical-device report for that commit recorded 36/36
top-3, 33/36 top-1, no errors, and usable timing and sampled memory measurements. The owner
confirmed a fresh launch with the device offline. This validates the diagnostic path, not every
possible app path or a performance target.

The report's app version is `unavailable`: `Project.yml` does not explicitly configure a
marketing version, and the precise cause of the missing runtime value has not been verified.
The commit SHA identifies this build; configure and verify a release version before distribution.

#### Physical-device validation procedure
1. After simulator tests pass, Actions builds for a generic iOS **device**, packages the unsigned
   `.app` under `Payload/` in an IPA, and publishes it as a downloadable artifact with its commit
   SHA and build identity. Verify the artifact and Sideloadly compatibility on a real device
   rather than assuming an unsigned package is installable.
2. The owner downloads the IPA and signs and installs it locally with Sideloadly and their own
   Apple account. Keep credentials, private keys, provisioning profiles, and device identifiers
   out of the repository, GitHub artifacts, and the diagnostic report. Sideloading can be subject
   to device, account, signing, and OS restrictions; installation is a separate acceptance check.
3. Use the English-language diagnostic screen available **only in the diagnostic build**. It uses
   the real bundled corpus, native embedding, index, and the same 36 seeded cases and relevance
   judgments shared with the simulator benchmark. It does not modify learner progress or
   invoke the LLM; missing embeddings and indexing or retrieval failures are reported.
4. After installation, enable airplane mode and verify Wi-Fi and cellular connectivity are off.
   Run the diagnostic from a fresh app launch and record indexing time, per-query retrieval
   timings and their average, sampled resident memory and its method, top-1/top-3 results, and errors.
   Record unavailable measurements explicitly. Airplane mode is a manual test condition, not
   proof that every possible execution path is network-free.
5. Export a shareable local JSON report containing the app build and commit SHA, benchmark and
   curriculum version and manifest hash, device model identifier and iOS version, manual offline-condition confirmation,
   result counts, per-case IDs and ranks, timing units and memory measurement, and failures.
   Exclude user answers, learner data, account information, UDID, and credentials. The owner
   reviews and shares it after the offline run; the app must not upload it automatically.
6. Close Milestone 3 only after successful installation, completion of all 36 cases with the
   expected rule in top-3 for each, no hidden errors, and a reviewed report with usable timing
   and memory evidence. Investigate discrepancies or unavailable measurements rather than
   marking the milestone complete. No latency or memory pass threshold is currently specified;
   define one before claiming that a particular performance target has been met. Instruments
   profiling and release distribution remain Milestone 5 work.

### 🤖 Milestone 4 — LLM Integration
- [x] Validate the automated 58-case tutor diagnostic on iPhone 14 Pro (`02fb9d32`: 58/58 completed & audited)
- [ ] Audit the assessment bank and add reviewed equivalent answers where appropriate, starting
  with prepositions, while retaining binary grading and strict spelling for new attempts
- [x] Provide reviewed question-specific Spanish explanations (`QuestionFeedback`) for all 464 questions
  as an immediate `0 ms` deterministic card; never describe an unverified equivalent as linguistically wrong
- [x] Integrate MLX Swift for on-device inference (`Llama-3.2-3B-Instruct-4bit` runtime/memory/thermal stability verified on iPhone 14 Pro)
- [x] Validate optional app-private ~1.8 GB model download progress indicator and cancellation on device
- [ ] Implement persistent background downloads across app suspension (automatic foreground `resumeData` + HTTP `206` retry on transient `-1005` drops now implemented and unit-tested)
- [x] Refine `LocalTutor.errorHint` for `.reorder` phrasing, omitted/extra token diffs (`is`/`have`), and explicit 1-character typo hints
- [ ] Validate live `AssessmentFeedbackSheet` dual-card UX (`Tutor IA · En pruebas`) in real skill and placement tests on device (`EnglishMastery.ipa`)
- [x] Switch `AssessmentFeedbackSheet` to a complementary dual-card layout: keep the deterministic Spanish card permanently on top, stream the LLM output into a secondary card below (`Tutor IA · En pruebas`)
- [x] Simplify `LocalTutor` prompt & validation rules: drop mandatory 3-emoji Markdown headings, pass deterministic error hints + focused RAG context, enable `repetitionPenalty` (`1.15`), and trim gracefully at sentence boundaries
- [x] Keep `AnswerRecord.ragFeedback` anchored to verified deterministic feedback while LLM feedback remains in testing
- [ ] Validate persistence & review UX of `ragFeedback` in `FeedbackView` on device (CI XCTest runs and standard `EnglishMastery.ipa` builds are re-enabled; diagnostic IPA build disabled)
- [ ] Integrate retrieval into the assessment flow and verify appropriate Spanish-interference context for each relevant error
- [ ] Evaluate post-tuning pedagogical accuracy, equivalent and incorrect responses, persistence, offline behavior,
  failure recovery, latency, and memory on simulator and a physical iPhone before closing

The local model is intended to explain, not determine official scores. Grading accepts only
reviewed equivalent answers after the existing formatting normalization; correct use of an
isolated preposition alone does not establish that the full translation is equivalent. Unknown
alternatives remain outside the reviewed answer set and must not be presented as proven
linguistic errors. Existing attempts, scores, and progress must not be recalculated.

Milestone 4 increments add curated alternatives to preposition and other translations and
question-specific offline rules for all 464 curriculum questions, including the 18 placement
questions. Placement now gives immediate feedback, which can influence
subsequent answers. These explanations do not diagnose every possible response, and the
remaining curriculum still needs review. The next increment connects retrieval and local
generation to both assessments, retaining the deterministic card for unavailable, failed or
cancelled generation. Its runtime behavior, pedagogical quality, and physical-device resource
use are not yet established. Exact metadata filtering still excludes some Spanish-interference
documents, and structural output checks do not prove generated claims are correct.
An iPhone 14 Pro test reported a progress indicator remaining at 0%, an interrupted download,
and AI output rejected by structural validation. The foreground download is not resumable.
The output was repetitive, exceeded the word limit, was cut off during an example, and
overgeneralized "it" versus "its". Prompt and validation changes require a new device test;
they do not guarantee factual correctness. Progress updates also require further investigation.
The A1 pronouns source was updated after the earlier retrieval benchmark; its previous result
does not validate the updated corpus, which requires re-running the benchmark.

On the subsequent iPhone 14 Pro diagnostic run for commit `d9963a`, the retrieval benchmark
again reported 36/36 top-3 and 33/36 top-1. The separate tutor report contained 22 completed
cases, all structurally rejected; the owner reported that the app closed around case 20 and
the phone became hot. Generated outputs included incorrect grammar explanations and repeated
or truncated-looking text. The report did not record token counts, thermal state, LLM memory,
or a crash reason, so it cannot establish why the app closed. The 22 cases span only two A1
skills and cannot establish quality across the curriculum. The retrieval benchmark's sampled
memory is not a measurement of LLM inference.

The diagnostic build offers model installation in its separate sandbox before inference; the
standard app's installation is not shared. Its default suite is a deterministic stratified
sample of 58 provisional cases, two per skill across all 29 skills and all four question types.
It is not a random sample and cannot establish statistical accuracy across the entire bank.
Imported suites may include any nonempty set of unique curriculum questions up to the full bank.
It runs synthetic cases in foreground batches of up to 6, saving after each case. Between batches
it automatically waits for 30 seconds continuously at nominal thermal state before resuming.
If thermal state becomes serious or critical during inference, cancellation is requested and the
interrupted case is retried after cooling. Backgrounding or manual pause stops the run and requires
manual continuation; iOS cannot guarantee background execution. It samples
resident memory and iOS thermal state while a case is running, records the in-progress case
before inference, and requests cancellation if thermal state becomes serious or critical.
Sampling and cancellation are not instantaneous and cannot guarantee avoidance of heat or
crashes. A new build cannot continue an old build's checkpoint; export the old report before
starting a new one. Installation with compatible signing must also be verified on device. It includes
one zero-point case per curriculum question; existing benchmark cases and distractors are used
where available, and other cases are automatically generated spelling or word-order variants.
All generated cases remain provisional and need linguistic review; grading zero does not prove
an answer is wrong. A version 1 JSON suite may be exported, edited and imported without
recompiling, with unique valid zero-point cases from the curriculum. Imported
scenarios apply to a new report. Export the old report before replacing it. The report includes
the actual retrieved chunks, raw generated text or failure, format validation, timing, build,
device, model revision, and hashes of the curriculum, actual indexed corpus files, and suite.
The bundled cases are synthetic; imported cases also appear in reports and must not contain
real learner responses or sensitive data. Reports are never uploaded automatically. Structural acceptance
does not establish linguistic or pedagogical quality. The foreground download is not resumable,
and both download progress and the new safety and measurement workflow require physical-device
testing. No generated explanation should be accepted as pedagogically correct solely because
its structure passes validation.

The tutor now supplies separate system and user chat messages and records the reason for format
rejection. The physical-device run still needs to establish whether this improves output; a
valid structure does not verify the model's claims. Deterministic suite selection, grading,
format validation and thermal cooldown policy have unit tests; those tests do not run the LLM
or establish its linguistic accuracy.

The implementation must retain a usable offline experience when a model is unavailable or
inference fails, and must not send learner answers or retrieval queries to a remote service.
Model choice, download source, device compatibility, download size, performance criteria and
licensing must be verified before selecting a runtime or shipping weights. User approval is
required for any first-time model download.
On the diagnostic run for commit `45a9314` (`Qwen2.5-1.5B-Instruct-4bit`), `33` cases ran stably (`32/33` structurally accepted) with ~45% pedagogical errors. Switching to `mlx-community/Llama-3.2-3B-Instruct-4bit` with `focusedContext`, sharper `errorHint`, and 6-case batches completed all **58/58 cases (`100%`)** on iPhone 14 Pro (`02fb9d32`, OS 27.2.1) across ~27m09s: `58/58` structurally accepted, `0/58` token-limit cutoffs (`57–130` `genTokens`), `0/58` repetition loops, `377–480` `promptTokens`, latency `11.38 s` first case / `5.25–8.95 s` (avg ~`6.4 s`) subsequent, `footprintMB` steady at `1822–1937 MB` (`1134–1249 MB` free Jetsam headroom), and thermal state `.fair` in `9/9` full 6-case batches without reaching `.serious`/`.critical`. Two transient `-1005` network drops occurred before the ~1.82 GB transfer completed in ~82 s. Pedagogical audit yielded **35/58 (60.3%)** accurate, **13/58 (22.4%)** centrally useful with minor wording issues (**82.8%** usable), and **10/58 (17.2%)** serious errors (3 `.reorder` `"posición 1"` inversions, 4 omitted-token / synthetic `'x'`-typo hallucinations, 3 pure grammar confusions). The following updates are now integrated for live app testing: (1) `LocalTutor.errorHint` replaces numeric `"posición"` `.reorder` wording, adds omitted/extra token diffs (`is`/`have`), and labels 1-character typos explicitly; (2) `TutorModelStore` performs bounded automatic retries with `NSURLSessionDownloadTaskResumeData` and HTTP `206` handling on transient network drops, and `TutorModelSetupView` disables downloads on unsupported hardware (`< apple6` or `< 6 GB` RAM); and (3) `.github/workflows/ios-build.yml` re-enables unit tests (`Build for Testing` / `Run Tests`), `Build standard app without diagnostics`, and the standard `EnglishMastery.ipa` artifact while disabling `Build unsigned diagnostic IPA` / `Upload unsigned diagnostic IPA`.

### 🎯 Milestone 5 — Polish & Release
- [ ] Animations and micro-interactions
- [ ] Full dark mode
- [ ] Accessibility (VoiceOver, Dynamic Type)
- [ ] Performance profiling on iPhone 13+ (Instruments)
- [ ] TestFlight beta
- [ ] App Store submission

## Priorities
> **P0:** Milestones 0-2 (functional app without AI)
> **P1:** Milestones 3-4 (RAG + on-device LLM)
> **P2:** Milestone 5 (polish and launch)

Curriculum version 7 adds reviewed alternatives for selected translations. Existing installations reconcile bundled
content transactionally on launch; attempts and their original scores remain unchanged.
Historical answers reference question IDs rather than question-text snapshots, so later
content edits can change the wording displayed with an older attempt.
