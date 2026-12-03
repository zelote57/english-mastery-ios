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
- [ ] Verify assessment retrieval and appropriate Spanish-interference context for each relevant error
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
remaining curriculum still needs review. Both assessments now attempt retrieval and local
generation while retaining the deterministic card for unavailable, failed or cancelled
generation. The live assessment experience and post-tuning quality still need device validation.
Exact metadata filtering excludes some Spanish-interference documents, and structural output
checks do not prove generated claims are correct.
An earlier iPhone 14 Pro test reported a progress indicator remaining at 0%, an interrupted
download, and AI output rejected by structural validation. The output was repetitive, exceeded
the word limit, was cut off during an example, and overgeneralized "it" versus "its". Subsequent
prompt, progress and foreground retry changes require device validation; they do not guarantee
factual correctness or persistent background downloads.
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
does not establish linguistic or pedagogical quality. Foreground transient-error retries use
resume data when available, but downloads do not persist across app suspension. Download
progress and the updated safety and measurement workflow require physical-device testing.
No generated explanation should be accepted as pedagogically correct solely because its
structure passes validation.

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

### 📚 Milestone 6 — Pedagogical Quality, Curriculum & Learning Experience

**Status: in progress.** This improvement milestone builds on the unfinished Milestone 4 work and
precedes the Milestone 5 release. It does not mark either milestone as complete. Its objective
is more accurate, useful, varied offline learning, supported by reviewed content and evidence,
not merely structurally valid AI responses.

#### Starting evidence and constraints
- The `02fb9d32` iPhone 14 Pro diagnostic completed 58 synthetic, stratified cases: 35 were
  assessed as accurate, 13 as useful with minor issues, and 10 as serious errors. This is a
  nonrandom sample, not a population-wide accuracy estimate. Later prompt changes require
  a new paired evaluation; structural acceptance alone is not a quality measure.
- The current bank has 464 questions, 16 per skill. A 15-question assessment drawn from a
  16-question skill bank necessarily overlaps another such assessment by at least 14 questions.
  Knowledge documents do not add assessment questions.
- The separately supplied candidate package contains 29 Markdown cards matching the curriculum
  skill codes and 87 proposed scenarios. Matching names do not establish pedagogical accuracy,
  licensing or successful execution. The detailed licensing and executed-test reports were not
  among the supplied files; obtain them if they exist. The package is not yet approved or
  incorporated into the app.
- The bundled corpus is selected by `knowledge-base/manifest.json` path, phase and topic, not
  by YAML or skill code. The current English word embedding, restrictive filters, chunking and
  focused context must be evaluated with any new Spanish-language material rather than assumed
  to retrieve or preserve it correctly.

#### Pilot implementation and device procedure
- Three existing English corpus documents now include targeted clarifications inspired by the
  proposed pilot topics: weekend variants, verb-pattern meaning, and a negative past conditional
  requiring `have`. These are independently worded additions, not imports of the supplied
  cards. Consulted on 2026-12-03: [time prepositions](https://dictionary.cambridge.org/grammar/british-grammar/at-on-and-in-time),
  [verb patterns](https://dictionary.cambridge.org/grammar/british-grammar/verb-patterns-verb-infinitive-or-verb-ing)
  and [conditionals](https://dictionary.cambridge.org/grammar/british-grammar/conditionals-if).
  They are references, not content redistributed from those pages. Teacher review and the
  supplied package's reuse rights remain open.
- The diagnostic offers the original 58-case suite and a six-case subset covering the three
  pilot skills (two existing cases per skill). Both use the same question IDs and answers as
  before; neither is a random or representative sample. The six cases do not cover the
  proposed equivalent-answer or ambiguous scenarios, which remain unsupported by suite v1.
  Each successful or structurally rejected generation records the retrieved chunks and
  `effectiveContext` reconstructed with the same filtering as the tutor. Older reports
  without that field remain readable; a failure before output leaves it absent.
- A push whose head commit includes `[diagnostic-ipa]` builds and uploads the unsigned
  diagnostic IPA in addition to the normal tests and standard IPA. The separate bundle ID
  and model storage remain unchanged. After installation and a separate model download,
  disconnect the network, select the six-case pilot, confirm offline mode and start a new
  report. Keep the app in the foreground; export JSON before replacing an existing report.
  Cooling resumes automatically while the app stays active, but does not guarantee safe
  temperatures; pause and unplug the device if it becomes hot.
- Compare the same IDs and answers against the prior report, recording per-case accuracy,
  specific error, temporal meaning, actionable advice, latency, memory and thermal state.
  An accepted format is not proof of pedagogical correctness. The earlier baseline used a
  different build and corpus; document differences and obtain an agreed human-review rubric
  and numerical thresholds before claiming improvement or expanding the pilot.

#### Work plan
- [ ] Establish a reproducible baseline from the current build: record commit, corpus and suite
  hashes, model revision, device and iOS version, relevant settings and reviewed case outcomes.
  Separate retrieval, structural acceptance and human pedagogical judgments.
- [ ] Review provenance and reuse rights for candidate material, including licensing, attribution
  and commercial or share-alike restrictions where applicable. Record source URLs, dates,
  reviewer and disposition; free access and an AI claim of originality do not establish
  redistribution rights. Do not ship unapproved text.
- [ ] Pilot reviewed content for `A2_ADV-01` prepositions, `B2_INIT-01` third/mixed conditionals
  and `B1_INT-03` gerunds/infinitives. Review claims and examples in context, including missing
  `have`, changed meaning in mixed conditionals and valid alternatives; avoid categorical
  grammar claims unsupported by the context.
- [ ] Adapt approved pilot content to the existing Markdown corpus and manifest without replacing
  unrelated material. Test actual device tokenization, chunk boundaries, top-2 retrieval and
  the context that reaches the model; assess whether relevant Spanish-interference material is
  included. Change retrieval only when the evidence warrants it.
- [ ] Convert reviewed scenarios into structured, executable synthetic fixtures including
  question ID and text, type, context, response, accepted answers, expected grading and
  pedagogical judgment. Cover spelling, missing/extra tokens, word order, equivalent answers,
  ambiguous answers and incorrect rules. Review the 87 proposals rather than assuming they pass.
  Extend the diagnostic format if needed: the current format permits only one zero-point
  response per unique question, so it cannot represent all these scenarios.
- [ ] Add deterministic unit tests for grading, fixture validation, retrieval, prompt/context
  construction and failure handling. Keep LLM explanation evaluation separate from official
  scoring; unit tests with mocks do not establish real model quality.
- [ ] Compare baseline and pilot on the same reviewed pilot cases and, for broader regression,
  the existing 58-case suite where still applicable. Record retrieved chunks, generated outputs,
  format results, per-case human judgments, errors, latency, memory and thermal state. Define
  numerical thresholds and the review rubric before running the comparison; report incomplete
  cases and differences, not just averages. Escalate only if the agreed thresholds are met
  and no reviewed pilot case has a serious pedagogical error.
- [ ] Verify the restored opt-in diagnostic IPA workflow and device installation. Keep
  diagnostics separate from the standard app, use synthetic data, export reports
  locally without automatic upload, and retain foreground checkpoint/cooling behavior. Verify
  installation, model download and resumption on the actual device; iOS background execution
  is not guaranteed.
- [ ] Improve the tutor prompt and feedback presentation based on observed failures: identify
  the actual mistake, give a relevant rule and contextual example, and avoid unsupported
  claims or repetitive filler. Preserve the immediate deterministic card, experimental AI
  labeling, offline operation and cancellation/fallback while quality remains unverified.
- [ ] Audit the bank and reviewed equivalent answers across all skills; plan and add varied,
  unambiguous questions in reviewed batches. Measure repeat overlap and coverage before and
  after expansion. Preserve binary deterministic grading, strict spelling, placement behavior,
  stable IDs, historical scores and drill isolation; do not generate or grade official questions
  with the LLM at runtime.
- [ ] Improve the learning UI/UX incrementally using device feedback: clarity of progress,
  model setup and download states, actionable feedback, accessibility and visual consistency.
  Preserve the existing language policy and offline paths; evaluate changes rather than
  claiming parity with another product.
- [ ] Expand approved content and tests from the pilot to all 29 skills in reviewed batches,
  rerunning regression checks. Record outstanding risks and evidence for each batch.

#### Completion gates
- [ ] All distributed new content has traceable, compatible reuse rights and documented
  pedagogical review; all 29 skills have reviewed coverage.
- [ ] Reviewed automated cases cover the agreed scenarios, CI builds and tests pass, and
  baseline-versus-improved device reports meet the thresholds fixed before execution.
  Human review confirms the intended pedagogical outcome; format validation alone is insufficient.
- [ ] The expanded bank and UX changes have documented before/after evidence and no loss of
  existing learner progress or scores. Offline, unsupported-device and inference-failure paths
  remain usable. Unmet gates stay open with their evidence and limitations.

## Priorities
> **P0:** Milestones 0-2 (functional app without AI)
> **P1:** Milestones 3-4 (RAG + on-device LLM)
> **P2:** Milestone 6 (pedagogical quality, curriculum and learning experience; alongside remaining Milestone 4 work)
> **P3:** Milestone 5 (final polish and launch after improvement and release gates)

Curriculum version 7 adds reviewed alternatives for selected translations. Existing installations reconcile bundled
content transactionally on launch; attempts and their original scores remain unchanged.
Historical answers reference question IDs rather than question-text snapshots, so later
content edits can change the wording displayed with an older attempt.
