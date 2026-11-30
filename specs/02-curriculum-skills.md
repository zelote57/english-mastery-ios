# 02 — Curriculum & Skills (9-Phase Matrix)

## Topic Matrix by Phase

### Phase 1 (`A1`) — A1 Foundation (Pre-A2 Key)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `A1-01` | Personal pronouns | I, you, he, she, it, we, they |
| `A1-02` | Verb "to be" | I am, you are, he is |
| `A1-03` | Articles (`a/an/the`) | a cat, an apple, the house |
| `A1-04` | Regular plurals | cats, dogs, boxes |
| `A1-05` | Simple present | I work, she studies |

### Phase 2 (`A2_INIT`) — A2 Initial (A2 Key Part 1)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `A2_INIT-01` | Regular past simple | worked, played, studied |
| `A2_INIT-02` | Irregular past simple | went, saw, had |
| `A2_INIT-03` | Basic time expressions | yesterday, last week, two days ago |

### Phase 3 (`A2_INT`) — A2 Intermediate (A2 Key Part 2)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `A2_INT-01` | Future with "going to" | I'm going to travel |
| `A2_INT-02` | Future with "will" | I will call you tomorrow |
| `A2_INT-03` | Comparatives and superlatives | bigger, the biggest, more interesting |

### Phase 4 (`A2_ADV`) — A2 Advanced (A2 Key Exam Ready)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `A2_ADV-01` | Prepositions of place/time | in, on, at |
| `A2_ADV-02` | Quantifiers | much, many, a lot of, some, any |
| `A2_ADV-03` | Basic modals | can, could, have to |

### Phase 5 (`B1_INIT`) — B1 Initial (B1 Preliminary Part 1)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `B1_INIT-01` | Present perfect (`ever/never/already/yet`) | Have you ever visited London? |
| `B1_INIT-02` | `for` vs `since` | I have lived here for 5 years / since 2021 |
| `B1_INIT-03` | Past continuous | I was reading when you called |

### Phase 6 (`B1_INT`) — B1 Intermediate (B1 Preliminary Part 2)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `B1_INT-01` | Conditionals (1st & 2nd) | If I had money, I would travel |
| `B1_INT-02` | Passive voice (present & past simple) | The book was written by... |
| `B1_INT-03` | Gerunds vs infinitives | enjoy reading, decide to go |

### Phase 7 (`B1_ADV`) — B1 Advanced (B1 Preliminary Exam Ready)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `B1_ADV-01` | Reported speech | She said she was tired |
| `B1_ADV-02` | Modals of deduction & advice | must, might, can't, should |
| `B1_ADV-03` | Core phrasal verbs | give up, look forward to, turn on |

### Phase 8 (`B2_INIT`) — B2 Initial (B2 First Part 1)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `B2_INIT-01` | 3rd & mixed conditionals | If I had studied, I would have passed |
| `B2_INIT-02` | Defining & non-defining relative clauses | The man who lives next door |
| `B2_INIT-03` | `wish` / `if only` | I wish I had known earlier |

### Phase 9 (`B2_ADV`) — B2 Advanced (B2 First Exam Ready)
| Skill ID | Topic | Example |
|----------|-------|---------|
| `B2_ADV-01` | Key word transformations | Cambridge Use of English Part 4 rewrites |
| `B2_ADV-02` | Advanced collocations | make a decision, do homework, take responsibility |
| `B2_ADV-03` | Discourse markers & linking words | however, nevertheless, furthermore |

## Assessment Structure & Rubrics
- **Skill Assessment Length:** 15 questions per `Attempt` (`attemptType: "skillAssessment"`, `totalQuestions: 15`), drawn from a `>15` question bank per skill. The current sampler shuffles and prioritizes unanswered or previously missed questions, then fills from the remaining questions; multiple-choice options are shuffled. RAG-assisted contextual variation is not implemented.
- **Placement Test Length:** 18 diagnostic questions (`attemptType: "placementTest"`, `skillId: nil`, `totalQuestions: 18`), using 2 `isPlacementEligible == true` questions per phase from `A1` to `B2_ADV`, evaluated sequentially (both must be correct to advance; first phase below `2.0 / 2.0` sets target $K$, capped at Phase 9 `B2_ADV`).
- Placement also pauses for immediate feedback on a zero-point answer. Learning from that
  feedback may influence subsequent placement answers; the recorded answers are not changed.
- **Question Types (`04-data-models.json`):**
  - All four types use binary grading (`+1.0` or `0.0`) against `correctAnswer` and `acceptedSynonyms`.
- **Deterministic Offline Grading Rule:**
  - All test grading runs deterministically in pure Swift `Domain` logic with **zero AI inference**.
  - Normalize user input and target strings before comparison (trim leading/trailing whitespace, collapse repeated spaces, normalize case/typographic apostrophes, and strip trailing terminal punctuation `.`, `?`, `!`). Contractions (`I'm` vs `I am`) are controlled per question via explicit `acceptedSynonyms` rather than global expansion.
  - Answers must match a normalized accepted answer exactly. Spelling errors and empty normalized inputs score `0.0`; there is no partial credit in new attempts.
- **Rubric Points & `AnswerRecord` Mapping:**
  - **Correct (`pointsEarned = 1.0`):** Exact normalized match to `correctAnswer` or `acceptedSynonyms` (`isCorrect = true`; increments `Attempt.correctAnswers` and adds `1.0` to `Attempt.earnedPoints`).
  - **Incorrect (`pointsEarned = 0.0`):** Any mismatch, including a spelling error (`isCorrect = false`) → triggers immediate Spanish feedback sheet in `TestView` (stored in `AnswerRecord.ragFeedback`) and queues the question for `"Practice Missed Questions"` (`MistakeDrillView`).

Historical partial-credit answers, scores, and progress are retained without recalculation.

Milestone 4 will review and expand question-specific equivalent answers, beginning with
prepositions. An answer must preserve the intended full meaning and grammar, not merely
contain the target preposition. An unlisted response is currently scored `0.0` by the
deterministic grader, but is not necessarily linguistically incorrect. Spelling remains strict.
