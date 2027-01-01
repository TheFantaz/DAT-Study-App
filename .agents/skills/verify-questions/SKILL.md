---
name: verify-questions
description: >-
  Runs the end-to-end DAT Study App question verification loop: deterministic
  100-seed oracle and visibility checks, offscreen sample PNG rendering, blind
  subagent visual verification without answer leaks, diffing against the answer
  key, conflict triage, minimal regression tests, and re-verification. Use when
  asked to verify question generators, check rendered question accuracy, audit
  a new question type, or triage conflicting question answers.
---

# Verify Questions Workflow

Execute this five-phase loop whenever verifying generated questions, visual
renderers, or newly added question types. Bulk checks run in Dart (0 LLM tokens);
LLM tokens are spent only on blind visual review and conflict triage.

## Phase 1: Deterministic Checks (0 LLM Tokens)

1. Run the full verification suite from the project root:
   ```bash
   bash tool/verify_all.sh
   ```
   Use `bash tool/verify_all.sh --quick` while iterating on a fix (`flutter analyze`, `tool/check_visibility.dart`, and 100-seed oracle checks).
2. Confirm every step passes:
   - `flutter analyze`
   - `flutter test` (includes `test/question_validity_fuzz_test.dart`)
   - `dart run tool/check_visibility.dart`
   - `dart run tool/verify_questions.dart --seeds=100`
3. If any deterministic check fails, skip straight to **Phase 5 (Conflict Triage)** using the reported seed and JSON output.

## Phase 2: Render Blind Samples (or Live Web Check)

1. Render sample question PNGs separately from their answer key:
   ```bash
   bash tool/render_samples.sh --count=5 --seed=1 --type=all --out=build/verification
   ```
   Flags:
   - `--count=N` — samples per question type (default `5`; supports up to `100+`).
   - `--seed=S` — starting seed.
   - `--type=T` — `all`, `visual_match`, `angle_ranking`, or `cube_counting`.
   - `--out=DIR` — output directory (default `build/verification`).
2. Confirm the output split:
   - `build/verification/images/*.png` — rendered question images with **no** answer highlight/debug badges.
   - `build/verification/manifest.json` — **blind input only** (`id`, `type`, `seed`, `imagePath`, `promptText`, `choices`). Must **never** contain `correctIndex`, `isCorrect`, `algorithm`, `countsBySides`, `angles`, or `explanation`.
   - `build/verification/answers.json` — answer key kept separate for Phase 4.
3. Optional: spot-check the live UI with a Flutter web build in a browser subagent when changing layout, routing, or interactive controls (`flutter build web` or `flutter run -d chrome`).

## Phase 3: Blind Subagent Verification

Spawn a **fresh** subagent via `invoke_subagent` with strict information isolation:

- **DO pass**: ONLY the path `build/verification/manifest.json` and the PNG file paths listed in it (under `build/verification/images/`).
- **DO NOT pass**: `build/verification/answers.json`, any files under `lib/logic/generators/`, `lib/models/question.dart`, or test files.
- **Instruct the subagent to**:
  1. Open each PNG with `read_file` and solve the question purely from the image and `promptText`/`choices` in `manifest.json`.
  2. Flag any visual defect (blank canvas, Ahem boxes, clipped rays/cubes, overlapping labels, hidden/ambiguous cubes, or leaked answer highlights).
  3. Return a JSON array with one entry per question:
     ```json
     [
       {
         "id": "<id from manifest>",
         "selectedIndex": 0,
         "selectedChoice": "<choice label/value>",
         "confidence": "high|medium|low",
         "notes": "<brief reasoning or visual defect>"
       }
     ]
     ```
- Save the subagent's JSON output to `build/verification/blind_results.json`.

## Phase 4: Diff Blind Results Against Answer Key

Run a quick comparison (never feed `answers.json` back to the blind subagent):

```bash
python3 - <<'PY'
import json
blind = {r["id"]: r for r in json.load(open("build/verification/blind_results.json"))}
answers = json.load(open("build/verification/answers.json"))
if isinstance(answers, list):
    answers = {a["id"]: a for a in answers}

conflicts = []
for qid, key in answers.items():
    got = blind.get(qid)
    expected = key["correctIndex"]
    if got is None:
        conflicts.append((qid, expected, None, "MISSING"))
    elif got["selectedIndex"] != expected:
        conflicts.append((qid, expected, got["selectedIndex"], got.get("notes", "")))

print(f"Checked {len(answers)} sample(s), conflicts: {len(conflicts)}")
for qid, exp, act, note in conflicts:
    print(f"CONFLICT {qid}: expected={exp}, blind={act} | {note}")
PY
```

Also inspect every `confidence: "low"` entry and any visual defect noted by the subagent even when `selectedIndex` matched.

## Phase 5: Conflict Triage, Fix, and Re-Verify

Classify every failure/conflict into exactly one category:

| Category | Symptoms | Action |
| --- | --- | --- |
| **Generator bug** | Invalid geometry, disconnected figure, wrong distractor transform, duplicate choices, wrong `correctIndex` | Save exact seed + question JSON; add minimal unit test; fix generator under `lib/logic/generators/`. |
| **Answer oracle bug** | App question looks correct visually, but oracle/counter disagrees | Verify mathematical definition independently (e.g., 3D SO(3) rotation, angle sorting, painted sides); fix the buggy oracle or model helper. |
| **Renderer / occlusion / label bug** | Clipped wedge, unreadable/Ahem font, overlapping labels, hidden cube, spoiler/debug badge leaked | Inspect PNG directly; add widget/visibility test; fix painter/view under `lib/ui/widgets/`. |
| **Ambiguous question** | Two choices appear indistinguishable, angles too close to rank visually, occluded cube count ambiguous | Tighten generator invariants (e.g., minimum angle gap, visibility/ambiguity check) and add invariant to `tool/verify_questions.dart`. |
| **Verifier misread** | Question, oracle, and render are all correct; blind subagent miscounted or made an optical error | Record the note; confirm if rendering clarity (contrast, spacing, ray thickness) can be improved to reduce human misreads. |

For every real bug:
1. Save the exact failing `type`, `seed`, and serialized question JSON (or use `dart run tool/verify_questions.dart --out=build/verification/conflicts.json`).
2. Write a minimal regression test reproducing the exact seed/input before fixing.
3. Fix the root cause cleanly.
4. Re-run **Phases 1–4** until deterministic checks pass and blind review conflicts are resolved.

## Checklist for Future Question Types

When adding a new question type (e.g., Keyhole, Top-Front-End, Hole Punching, Pattern Folding, Math):

1. Add sealed `QuestionPayload` subclass and `fromJson`/`toJson` branch in `lib/models/question.dart`.
2. Add generator and wire it into `SessionQuestionGenerator` in `lib/logic/generators/session_question_generator.dart`.
3. Add an **independent** ground-truth oracle (do not reuse generator answer helpers circularly) plus geometric/ambiguity invariants to `tool/verify_questions.dart` and `test/question_validity_fuzz_test.dart`.
4. Add an offscreen rendering branch in `test/render_question_samples_test.dart` (no spoiler/debug overlays).
5. Ensure `manifest.json` omits all answer-leak keys for the new type while `answers.json` records `correctIndex`, `correctAnswer`, `explanation`, and diagnostic `metadata`.
6. Update `tool/verify_all.sh` and `tool/render_samples.sh` type lists if needed, run `bash tool/verify_all.sh`, and run one blind subagent pass (Phases 2–4).
