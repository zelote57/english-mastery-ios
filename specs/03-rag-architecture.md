# 03 — RAG Architecture on iOS

## Overview
Retrieval-Augmented Generation pipeline that runs **100% on-device** (iPhone 13 / A15 Bionic or newer, iOS 17.0+) to generate personalized Spanish explanations of English grammar and Cambridge Use of English errors. No cloud AI SDKs or runtime network calls are permitted during tests or RAG retrieval (network is limited exclusively to initial local model weight provisioning in `ModelGateView`).

## Implementation status
- Markdown/PDF parsing, chunking, native English word embeddings, and in-memory cosine retrieval
  are implemented and tested as components. The bundled manifest contains 32 entries covering
  29 unique indexed documents, including Spanish-interference documents. The four prompt
  templates are bundled but are not indexed or used by an LLM yet.
- The simulator benchmark covers 36 seeded zero-point responses across 29 skills using exact
  phase/topic filters and manually selected text evidence: 36/36 top-3 and 33/36 top-1. This is
  a limited substring-based sample, not proof of semantic relevance for all responses.
- Placement and skill assessments show an immediate deterministic Spanish explanation with
  question-specific rules for all 464 curriculum questions. If a compatible device (`Apple6+` GPU,
  `>= 6 GB` RAM) has the optional local model installed, the app also generates an experimental
  LLM explanation in a secondary `Tutor IA · En pruebas` card below it; failed, invalid, or
  cancelled generations leave the authoritative deterministic card intact. While AI feedback
  remains in active testing, `AnswerRecord.ragFeedback` preserves the deterministic explanation.
- Milestone 4 also targets reviewed equivalent answers and question-specific pedagogical fallback
  explanations. New scores remain binary and deterministic; a local LLM supplies explanations,
  not official grading. Answers outside the reviewed set are not automatically proven wrong.
- The isolated diagnostic benchmark and the separate diagnostic runner have both been validated
  offline on a physical iPhone 14 Pro (`iPhone15,2`). Commit `02fb9d32` completed the full
  `58/58` stratified curriculum suite using `Llama-3.2-3B-Instruct-4bit` (`100%` structural
  acceptance, `0` crashes/loops, `82.8%` pedagogically useful outputs). Subsequent
  `errorHint` and download retry improvements require further device validation.
- Milestone 6 in the [roadmap](06-roadmap-milestones.md)
  includes a three-skill pilot awaiting pedagogical review and paired device evaluation. The 29 externally
  supplied candidate cards and 87 proposed scenarios are not approved or proven by the existing
  benchmark. The current diagnostic format cannot represent every proposed scenario.

## Pipeline Components

```
┌─────────────┐    ┌──────────────┐    ┌─────────────┐    ┌──────────┐
│  PDFKit /    │───▸│  Chunking &  │───▸│  Vector     │───▸│  LLM     │
│  Markdown   │    │  Embedding   │    │  Store      │    │  Engine  │
│  Parser     │    │  (NLEmbedding│    │  (In-memory │    │  (MLX /  │
│             │    │   / CoreML)  │    │   / SQLite) │    │  MediaPipe│
└─────────────┘    └──────────────┘    └─────────────┘    └──────────┘
```

### 1. Document Ingestion (`PDFKit Parser`)
- Reads PDF and Markdown files from `/knowledge-base/` (`grammar-rules/`, `spanish-interference/`, `prompt-templates/`).
- Extracts plain text and splits it into chunks of ~300 tokens preserving sentence/example boundaries.
- Each chunk stores metadata: `level` (mapped to the 9 phase codes `A1`…`B2_ADV`), `topic`, `sourceFile`, and `chunkIndex`.
- For bundled documents, `sourceFile` is the path relative to `knowledge-base`, distinguishing files with the same basename.
- The app bundles `/knowledge-base/` as a folder. `manifest.json` lists each indexed Markdown/PDF file and its phase and topic; currently only the entries in the manifest are indexed.
- Chunking uses approximately 225 word tokens as a 300-token estimate. Paragraphs and sentences are kept together where possible; exceptionally long sentences are split at word boundaries.

### 2. Embedding (`NLEmbedding` / CoreML)
- **Option A:** `NLEmbedding` from Apple's `NaturalLanguage` framework (fast, built-in, offline).
- **Option B:** Custom CoreML embedding model for higher semantic precision.
- Generates 128–512 dimensional `[Float]` vectors per chunk.
- The initial implementation averages the available English `NLEmbedding` word vectors for the document or query. Missing models or texts with no recognized words produce errors; the embedding instance is actor-isolated.

### 3. Vector Store
- Storage in SQLite with vector search extension or an in-memory cosine similarity index.
- HNSW index for efficient search when exceeding 1,000 chunks.
- Supports metadata filtering/prioritization by `level` and `topic` (including `spanish-interference` chunks).
- The current index is in memory and uses exact cosine ranking with optional phase and topic filters. Exact topic names take precedence; partial topic matches are used only when no exact topic exists at the requested level. HNSW and index persistence are not yet implemented.
- These filters are restrictive, not a relevance boost: interference documents with another
  level or topic are excluded from a filtered query. Only the prepositions interference
  document shares its skill's exact metadata. Selecting appropriate interference context for
  other topics remains to be designed and verified during assessment integration.

### 4. On-Device LLM Generation (Milestone 4, device validation in progress)
- **MLX Swift:** Quantized small models running locally on Apple Silicon via an `actor`-isolated engine (`MLXSwiftLM` `2.29.3`).
- **MediaPipe LLM Inference:** Cross-platform alternative by Google.
- **Initial 0.9 GB baseline & physical-device findings (`Qwen2.5 1.5B Instruct 4-bit`):**
  - The first experiment tested [Qwen2.5 1.5B Instruct 4-bit](https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit) (~0.87 GB weights).
  - On `iPhone11,2` (iPhone XS, A12 Bionic, `apple6=false`, `3779 MB` RAM), generation failed with `[metal::Device] Unable to load kernel rmsfloat16: Encountered unlowered function call to air.simd_sum.f32`. Local MLX generation therefore requires Apple6+ GPU support (A13 Bionic / iPhone 11 or newer); unsupported devices retain the full offline app and deterministic Spanish explanations.
  - On `iPhone15,2` (iPhone 14 Pro, `5663 MB` RAM, Jetsam ceiling `availMB ~3045 MB` at launch), commit `45a9314` ran 33 diagnostic cases cleanly (`32/33` structurally accepted, `0/33` repetition loops, `nominal` thermal state throughout, `footprintMB ~911–986 MB`, `availMB ~2085–2160 MB`, `4.9–16.1 s` latency), proving runtime stability. Pedagogical audit still showed ~45% rule/token hallucinations when distractor examples from RAG chunks and generic diff hints appeared alongside the verified rule, plus 1 false rejection (`8FE5E9CD`) on `"- Respuesta escrita:"`.
- **Current candidate & 58-case physical-device validation (`Llama 3.2 3B Instruct 4-bit`):**
  - Pinned model: [mlx-community/Llama-3.2-3B-Instruct-4bit](https://huggingface.co/mlx-community/Llama-3.2-3B-Instruct-4bit) at revision `7f0dc925e0d0afb0322d96f9255cfddf2ba5636e` (~1.82 GB total download across `config.json`, LFS `tokenizer.json` (~17.2 MB), `tokenizer_config.json`, and `model.safetensors` (~1.81 GB), checked against Git blob SHA-1 and LFS SHA-256 digests before atomic install).
  - License & attribution: [meta-llama/Llama-3.2-3B-Instruct](https://huggingface.co/meta-llama/Llama-3.2-3B-Instruct) uses the **Llama 3.2 Community License** (commercial-friendly below 700M MAU; requires `"Built with Llama"` / license attribution before public distribution) and officially lists **Spanish (`es`)** support.
  - Compatibility guard: requires Apple6+ Metal (`A13+`) and `minimumPhysicalMemoryBytes = 5_000_000_000` (6 GB+ RAM devices such as iPhone 12 Pro / 13 Pro / 14+).
  - **Device run results (`02fb9d32`, `iPhone15,2`, 5.66 GB RAM, iOS 27.2.1):**
    - **Execution & structural pass:** `58/58` cases (`A1-01` → `B2_ADV-03`) completed across 9 batches of 6 + 1 batch of 4 (~27m09s including cooling intervals); `58/58 (100%)` passed structural validation, `0/58` hit `maxTokens = 140` (`genTokens` `57–130`), and `0/58` entered repetition loops.
    - **Memory & thermals:** `gpuActiveMB=1723`, `gpuPeakMB=1918–1937`, process `footprintMB=1822–1937`, maintaining **`1134–1249 MB` free Jetsam headroom** across all 58 cases without memory leaks. Thermal state rose from `.nominal` to `.fair` toward case 5–6 in all `9/9` full 6-case batches (never `.serious` or `.critical`), recovering cleanly across ~2m–2m30s cooling pauses; batch 10 (4 cases) remained `.nominal`.
    - **Latency & prompts:** `promptTokens` measured `377–480` (vs `497–716` with Qwen2.5 1.5B); Case 1 took `11.38 s` (including ~3.0 s model load + prefill), and Cases 2–58 took `5.25–8.95 s` (average ~`6.4 s`, ~2.1–2.4 s TTFT).
    - **Download behavior:** two transient `NSURLErrorDomain -1005` (`"The network connection was lost"`) failures occurred on `us.aws.cdn.hf.co` (with `NSURLSessionDownloadTaskResumeData` present) before completing on the 3rd attempt in ~82 s, confirming the need for resume/retry handling.
    - **Pedagogical audit (`58` cases):** **35/58 (60.3%)** clear and accurate, **13/58 (22.4%)** centrally useful with minor wording/terminology flaws (**48/58 = 82.8%** usable), and **10/58 (17.2%)** serious errors/hallucinations (`0` `"identical answer"` claims): 3 `.reorder` positional inversions (`CFCB58ED`, `4512CA80`, `A8CA3EDC`) tied to `"posición 1"` wording, 4 omitted-token / synthetic `'x'`-prefix typo confusions (`7CF8657F`, `D424BF19`, `A7AA537C`, `16BDA85A`), and 3 grammar confusions (`CAC326DE` `at` as surface, `135F730E` `were` as present continuous, `6CCEA60D` inverted `wish + past simple`).
- **Prompt & Non-blocking Execution:**
  - Shows generation progress without displaying partial, unvalidated text, while keeping `GPU.set(cacheLimit: 4 MB)`, `maxKVSize: 1024`, `maxTokens: 140`, `repetitionPenalty: 1.15`, `repetitionContextSize: 32`, and `prefillStepSize: 128`.
  - When a curated `QuestionFeedback.rule(for:)` exists, `LocalTutor.focusedContext` strips unrelated `- ❌` / `- ✅` example lines and headings (keeping concise explanatory prose up to ~120 words), while `LocalTutor.errorHint` supplies token or positional word-order diffs.

### Planned Next Improvements
1. **Surgical `LocalTutor.errorHint` refinement (implemented; pending live app device validation):**
   - Replaced abstract `"en la posición 1..."` `.reorder` hints with direct sequence comparisons (e.g., `"primero debe ir 'Pablo' (secuencia 'Pablo lost'), no 'lost' ('lost Pablo')."`).
   - Added in-order omitted/extra token detection when word counts differ (`"Faltó 'is'"`, `"Faltó 'have'"`, `"Sobra 'last'"`).
   - Added explicit 1-character prefix/spelling typo framing (guarding short prepositions/words `< 4` chars against false typo labels).
2. **Download resilience (`TutorModelStore`, implemented with `resumeData` + HTTP `206` recovery; background URLSession remains pending):**
   - Transient network failures (`-1005`, `-1001`, `-1004`, `-1006`, `-1008`) automatically retry up to 3 attempts per file using `NSURLSessionDownloadTaskResumeData` (and accept HTTP `206` partial content verified against exact byte sizes + SHA-1/SHA-256), resetting cleanly to the origin URL if a signed CDN redirect inside `resumeData` expires.
   - `TutorModelSetupView` disables `"Descargar tutor de IA"` when `LocalTutor.deviceSupportError()` reports missing `Apple6+` Metal or `< 6 GB` RAM.
3. **Interactive UI & persistence validation (active next):** verify the `AssessmentFeedbackSheet` dual-card experience (`Tutor IA · En pruebas`) live during real onboarding placement and skill tests on device (`EnglishMastery.ipa`), and decide final persistence rules for `AnswerRecord.ragFeedback`.

## Query Flow (Immediate Interruption on Wrong Answer)
1. User submits an incorrect (`0.0` pt) answer in `TestView` → test progression pauses immediately.
2. Query is built: `"Grammar rule for {skill.topic} and error: {userAnswer} instead of {correctAnswer}"`.
3. **Top-2 most relevant chunks** are retrieved from the `VectorStore` via cosine similarity, then filtered by `focusedContext` when a verified rule is already present.
4. Prompt is assembled with `verifiedRule`, deterministic `errorHint`, focused `context`, `question.prompt`, `answer`, and `question.correctAnswer`.
5. On-device LLM generates a brief plain-Spanish explanation (target 2–3 sentences, max 80 words) without mandatory Markdown headings. The instructions request the specific difference, a pattern-recognition tip, preservation of meaning and time, and caution about unverified alternatives. Structural validation trims cleanly to sentence boundaries if needed and rejects prompt-scaffolding echoes, excessive length, or unrecoverable repetition loops; it allows up to 150 words and does not establish pedagogical correctness.
6. The deterministic card appears immediately at `0 ms` and remains permanently anchored on top. While the experimental AI tutor is under active device evaluation, only structurally accepted output renders in a secondary **"Tutor IA · En pruebas"** card below it, while `AnswerRecord.ragFeedback` stays anchored to the verified deterministic explanation. **"Continue"** cancels pending work; late results cannot affect prior answers or scores.

The fallback should explain the question's rule with a relevant contrast and example when
reviewed material is available. If an answer is not in the accepted set, do not claim it is
linguistically incorrect without sufficient evidence; distinguish an unrecognized alternative
from a verified error. Keep grading and historical records independent of generated feedback.

### Hybrid Feedback Strategy (Active Testing)
> **Status: Active testing (`En pruebas`).** The diagnostic run at `02fb9d32` completed `58/58` cases on iPhone 14 Pro; `82.8%` were judged useful, including responses with minor issues. Subsequent `errorHint` and download retry changes, and the live dual-card UI, require device validation before closing M4.

1. **Preserve Deterministic Feedback as the Primary Anchor:**
   - The deterministic Spanish card (`Tu respuesta` vs. `Una respuesta aceptada` + curated question-specific rule for all 464 questions) remains permanently visible at the top of `AssessmentFeedbackSheet` at `0 ms` and is never replaced or overwritten by experimental LLM output.
2. **Complementary LLM Role with Simpler Rules:**
   - SwiftUI renders fixed card headers while the LLM outputs only a short plain-Spanish explanation bridging the learner's specific `answer` to `correctAnswer`, backed by focused RAG prose and deterministic token/reorder hints.
3. **Visible "In Testing" Presentation During Active Development:**
   - AI feedback appears inside a clearly badged secondary card (`Tutor IA · En pruebas`) with an explicit Spanish user notice; `AnswerRecord.ragFeedback` preserves the verified deterministic explanation until AI accuracy is validated across the curriculum.
