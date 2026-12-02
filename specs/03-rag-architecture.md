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
  question-specific rules for all 464 curriculum questions. If the optional local model is
  installed, the app also attempts retrieval and local LLM generation; a failed, invalid or
  cancelled generation leaves the deterministic explanation available. The explanation shown
  when the learner continues is saved with the attempt. Device behavior and generated quality
  still require verification.
- Milestone 4 also targets reviewed equivalent answers and question-specific pedagogical fallback
  explanations. New scores remain binary and deterministic; a local LLM supplies explanations,
  not official grading. Answers outside the reviewed set are not automatically proven wrong.
- The isolated diagnostic benchmark has been run offline on a physical device, with usable
  timing and sampled memory evidence. No performance threshold has been defined; the procedure,
  results, and limitations are described in `06-roadmap-milestones.md`.
- A separate diagnostic build additionally runs the real local tutor on provisional synthetic
  cases sampled across the curriculum, saving individual results for later review. The suite,
  corpus identity and raw outputs are exportable; format checks do not prove educational quality.
  An iPhone run saved 83 results, all rejected by the format validator, including false claims
  and repeated context. The updated prompt, automated cooling and memory sampling require
  physical-device validation, as does linguistic review.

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

### 4. On-Device LLM Generation (Milestone 4, device validation pending)
- **MLX Swift:** Quantized small models (`Gemma` / `Phi-3-mini`) running locally on Apple Silicon via an `actor`-isolated engine.
- **MediaPipe LLM Inference:** Cross-platform alternative by Google.
- For the first experiment, the owner chose the smaller download budget (about 0.9 GB).
  One candidate is [Qwen2.5 1.5B Instruct 4-bit](https://huggingface.co/mlx-community/Qwen2.5-1.5B-Instruct-4bit):
  its weights are approximately 869 MB, plus auxiliary files and runtime memory. The
  [base model](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct) lists Apache 2.0 and
  Spanish support. The candidate's pedagogical quality, distribution terms, physical-device
  performance, and complete Swift dependency compatibility still require validation.
  The project pins MLX Swift LM 2.29.3. The model revision is pinned and its downloaded files
  are checked against expected sizes and digests before installation in app-private storage.
  Download is optional and requires the learner's explicit action; it can also be started
  later from Home. It is not bundled in the IPA. A percentage indicator is present but its
  progress updates require device verification; the reported test stayed at 0%. The transfer
  is not a persistent background session and cannot resume after interruption.
- Prompt instructs the model to rely **strictly** on retrieved chunks (`grounded context only`) and respond in **Spanish** using the 3-section Duolingo-style template (max 150 words).
- **Non-blocking Execution:** Streams tokens or shows a thinking indicator on the `TestView` feedback sheet while inference executes asynchronously; never blocks the main UI thread.
- A physical-device test on `iPhone11,2` (iPhone XS, A12 Bionic, `applegpu_g11p`, `apple5=true`, `apple6=false`, `3779 MB` RAM) loaded Qwen2.5 1.5B (`831 MB` active GPU, `890 MB` footprint, `1207 MB` available) but failed during generation with `[metal::Device] Unable to load kernel rmsfloat16: Encountered unlowered function call to air.simd_sum.f32`. Local MLX generation therefore requires Apple6+ GPU support (A13 Bionic / iPhone 11 or newer) and at least ~4 GB RAM; unsupported devices retain the full offline app and deterministic Spanish explanations.
- A physical-device test produced a repetitive explanation of more than 150 words, cut off in
  its eighth example, and overgeneralized the distinction between "it" and "its". The prompt
  now requests concise, contextual explanations and at most two examples; output reaching
  the token limit is rejected. These changes still require device and pedagogical validation.
  A local, opt-in diagnostic disclosure shows rejected text; it is not saved or uploaded and
  may contain the learner's answer.

## Query Flow (Immediate Interruption on Wrong Answer)
1. User submits an incorrect (`0.0` pt) answer in `TestView` → test progression pauses immediately.
2. Query is built: `"Grammar rule for {skill.topic} and error: {userAnswer} instead of {correctAnswer}"`.
3. **Top-3 most relevant chunks** are retrieved from the `VectorStore` via cosine similarity.
4. Prompt is assembled with the error template variant, `{level}`, `{user_answer}`, `{correct_answer}`, `{question}`, and `{rag_chunks}`.
5. On-device LLM attempts a **Spanish** explanation with three headings. Structural validation
   rejects missing, empty, extra or out-of-order sections, more than two example lines,
   output reaching the token limit, and output of 150 words or more; it cannot establish factual or
   pedagogical correctness. The sheet warns that AI explanations may contain mistakes.
6. The deterministic card appears immediately; an accepted model result replaces it while the
   sheet remains open. **"Continue"** cancels pending work, and the explanation shown is saved
   in `AnswerRecord.ragFeedback`. Late results cannot change a previous answer.

The fallback should explain the question's rule with a relevant contrast and example when
reviewed material is available. If an answer is not in the accepted set, do not claim it is
linguistically incorrect without sufficient evidence; distinguish an unrecognized alternative
from a verified error. Keep grading and historical records independent of generated feedback.

### Target Hybrid Feedback Strategy (Pending Implementation)
> **Status: Pending.** The current code in `LocalTutor.swift` and `AssessmentFeedbackSheet.swift` still uses the strict 3-heading validator and replaces the deterministic card on acceptance. The strategy below defines the planned transition and is **not yet implemented**.

1. **Preserve Deterministic Feedback as the Primary Anchor:**
   - The deterministic Spanish card (`Tu respuesta` vs. `Una respuesta aceptada` + curated question-specific rule for all 464 questions) remains permanently visible at the top of `AssessmentFeedbackSheet` at `0 ms` and is never replaced or overwritten by experimental LLM output.
2. **Complementary LLM Role with Simpler Rules:**
   - Instead of requiring a 1.5B 4-bit model to reproduce three exact emoji headings and strict bullet counts, SwiftUI renders fixed card headers while the LLM outputs only a short plain-Spanish explanation (target 2–4 sentences, ~80–120 words) bridging the learner's specific `answer` to `correctAnswer`.
   - Use **1–2 targeted RAG chunks** plus lightweight deterministic pre-analysis hints in the prompt (e.g., edit-distance typo suspicion, swapped word order in `reorder`, or selected distractor) to reduce prefill cost and improve relevance.
   - Configure `repetitionPenalty` (e.g., `1.15`) and `repetitionContextSize` in `GenerateParameters` to curb repetitive loops on 4-bit quantized small models.
   - Replace cosmetic heading/emoji rejection with safety & readability checks (non-empty Spanish text, repetition loop detection, and clean truncation at sentence boundaries instead of discarding useful explanations).
3. **Visible "In Testing" Presentation During Active Development:**
   - While the AI tutor is being built and tuned, show the streamed LLM output directly inside a clearly labeled secondary card below the deterministic card with an explicit Spanish user notice indicating it is **experimental / in testing (`En pruebas`)** and that the deterministic rule above remains the authoritative reference.
   - Keep `AnswerRecord.ragFeedback` anchored to the verified deterministic explanation during the testing phase (or track experimental AI output separately) so study history is never degraded by truncated or experimental generations.
