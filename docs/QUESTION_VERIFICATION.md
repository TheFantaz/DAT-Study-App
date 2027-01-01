# Question Verification Guide

Practical reference for verifying DAT Study App question correctness, visual
clarity, and regressions — while keeping LLM token usage low.

## 1. Verify Existing Questions Right Now

Run all commands from the project root.

### Full deterministic suite (recommended before wrapping up)

```bash
bash tool/verify_all.sh
```

Runs and summarizes (with pass/fail status and timing):
1. `flutter analyze`
2. `flutter test` (includes `test/question_validity_fuzz_test.dart`)
3. `dart run tool/check_visibility.dart` (visual-match cube occlusion check)
4. `dart run tool/verify_questions.dart --seeds=100` (100 seeds each of `visual_match`, `angle_ranking`, and `cube_counting` against independent oracles)

For a fast inner loop while editing:

```bash
bash tool/verify_all.sh --quick
```

Runs `flutter analyze`, `dart run tool/check_visibility.dart`, and the 100-seed
oracle check (`tool/verify_questions.dart --seeds=100`, falling back to
`flutter test test/question_validity_fuzz_test.dart` if needed).

### Individual deterministic checks

```bash
# 100-seed independent oracle check (save conflicts JSON if any fail)
dart run tool/verify_questions.dart --seeds=100
dart run tool/verify_questions.dart --seeds=100 --type=cube_counting --out=build/verification/conflicts.json

# Same oracle checks inside Flutter's test runner
flutter test test/question_validity_fuzz_test.dart

# Visual-match seed asset occlusion check
dart run tool/check_visibility.dart assets/questions/visual_match_v1.json
```

### Visual PNG blind check

Render clean PNGs using the real Flutter widgets, keeping the blind manifest
separate from the answer key:

```bash
bash tool/render_samples.sh --count=5 --seed=1 --type=all --out=build/verification
```

Outputs:
- `build/verification/images/<type>_seed<S>.png` — rendered question images with **no** answer highlights or debug badges.
- `build/verification/manifest.json` — blind input only (`id`, `type`, `seed`, `imagePath`, `promptText`, `choices`); contains **no** answer-leak keys.
- `build/verification/answers.json` — separate answer key for post-review diffing.

To run the full blind review loop (Phase 3–5), activate the
[verify-questions](../.agents/skills/verify-questions/SKILL.md) skill or ask
the agent to spawn a fresh subagent given **only** `manifest.json` and the PNG
paths, then diff its JSON answers against `answers.json`.

### Live web UI check

When changing layout, responsive sizing, navigation, or interactive answer
controls, also verify in a real browser:

```bash
flutter build web
# or run interactively:
flutter run -d chrome
```

## 2. Staying Efficient on Gemini Plan Quota

| Check type | Where it runs | LLM token cost |
| --- | --- | --- |
| 100–1,000+ seeds per question type | Dart (`verify_questions.dart`, `flutter test`, `check_visibility.dart`) | **0 tokens** |
| Static analysis & widget tests | `flutter analyze` / `flutter test` | **0 tokens** |
| Offscreen sample PNG rendering | `bash tool/render_samples.sh` | **0 tokens** |
| Visual blind review | Fresh subagent reading 3–5 PNGs per type + `manifest.json` | Low (targeted) |
| Conflict triage & root-cause fix | Main agent on only the failing seed + JSON | Minimal |

Tips:
- Run bulk fuzzing in Dart first; never ask an LLM to solve 100 seeds when an independent oracle can verify them deterministically in seconds.
- Sample small batches (e.g. `--count=3` or `--count=5`) for blind visual review after renderer or generator changes.
- When using `/goal`, point the goal at `bash tool/verify_all.sh` plus a small blind render batch so iterations stay cheap and deterministic.
- The `.agents/hooks.json` `Stop` hook runs `--quick` automatically only when Dart, asset, test, or verification files changed — pure Q&A or docs-only turns cost 0 seconds and 0 extra turns.

## 3. Extending Verification for Future Question Types

When adding a new type (e.g., Keyhole, Top-Front-End, Hole Punching, Pattern
Folding, or Math), wire it into these exact contracts:

1. **Model payload**: Add a sealed `QuestionPayload` subclass and `fromJson` /
   `toJson` case in `lib/models/question.dart`.
2. **Generator wiring**: Add the generator under `lib/logic/generators/` and
   dispatch it from `SessionQuestionGenerator.generateSession` in
   `lib/logic/generators/session_question_generator.dart`.
3. **Independent oracle**: Add verification logic to `tool/verify_questions.dart`
   and `test/question_validity_fuzz_test.dart` without circularly calling the
   generator's answer helper. Include:
   - JSON round-trip check
   - Choice count, uniqueness, and valid `correctIndex`
   - Independent ground-truth recomputation of the correct answer
   - Unambiguity / visibility / occlusion invariants
4. **Offscreen sample renderer**: Add a rendering branch in
   `test/render_question_samples_test.dart` (with debug/answer overlays off) and
   support the new `--type` name in `tool/render_samples.sh`.
5. **Leak-free blind manifest**: Verify `manifest.json` emits only
   `{id, type, seed, imagePath, promptText, choices}` and keeps `correctIndex`,
   `correctAnswer`, `explanation`, and internal `metadata` strictly in
   `answers.json`.
6. **Regression tests**: Every conflict discovered by fuzzing or blind review
   gets a minimal regression test pinning the exact seed and failing payload.

## 4. How the `Stop` Hook Works (and How to Disable It)

Configuration lives in `.agents/hooks.json` and calls
`.agents/scripts/verify_stop_hook.sh` (timeout: `120` seconds).

Guardrails built into the hook:
- Runs **only** when `terminationReason == "NO_TOOL_CALL"` (skips `USER_CANCELED`, `ERROR`, `MAX_INVOCATIONS`, etc.).
- Checks `git status --porcelain` and runs **only** when `.dart`, `lib/`, `test/`, `assets/`, `pubspec.*`, `analysis_options.yaml`, or verification harness scripts are modified.
- Runs `bash tool/verify_all.sh --quick` from the workspace root (`cwd` from hook stdin, since Antigravity invokes command hooks with cwd = `.agents/`).
- Caps automatic retry continuations at **2** per turn/conversation (tracked in `<artifactDirectoryPath>/scratch/.verify_stop_state.json`) and clears state on pass or cap hit so it can never loop infinitely.
- Emits strict protojson camelCase JSON (`{"decision": "allow"}` or `{"decision": "continue", "reason": "..."}`) on stdout with all diagnostics sent to stderr.

To temporarily disable the hook, set `"enabled": false` in `.agents/hooks.json`:

```json
{
  "verify-questions-gate": {
    "enabled": false,
    "Stop": [
      {
        "type": "command",
        "command": "./scripts/verify_stop_hook.sh",
        "timeout": 120
      }
    ]
  }
}
```
