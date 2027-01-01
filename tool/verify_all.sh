#!/usr/bin/env bash
# Unified deterministic verification runner for DAT Study App.
# Usage:
#   bash tool/verify_all.sh [--full | --quick]
#
# Modes:
#   --full   (default) flutter analyze, flutter test, check_visibility.dart,
#            and verify_questions.dart --seeds=100
#   --quick  flutter analyze, check_visibility.dart, and targeted oracle fuzz
#            check (verify_questions.dart --seeds=100, or
#            test/question_validity_fuzz_test.dart if available)
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR" || exit 1

MODE="full"
for arg in "$@"; do
  case "$arg" in
    --full)
      MODE="full"
      ;;
    --quick)
      MODE="quick"
      ;;
    -h|--help)
      sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (expected --full or --quick)" >&2
      exit 2
      ;;
  esac
done

STEP_NAMES=()
STEP_STATUSES=()
STEP_DURATIONS=()
HAS_FAILURE=0
TOTAL_START=$(date +%s)

record_step() {
  local name="$1"
  local status="$2"
  local duration="$3"
  STEP_NAMES+=("$name")
  STEP_STATUSES+=("$status")
  STEP_DURATIONS+=("$duration")
  if [ "$status" = "FAIL" ]; then
    HAS_FAILURE=1
  fi
}

run_step() {
  local name="$1"
  shift
  local start end elapsed rc
  echo ""
  echo "=== $name ==="
  start=$(date +%s)
  "$@"
  rc=$?
  end=$(date +%s)
  elapsed=$((end - start))
  if [ "$rc" -eq 0 ]; then
    record_step "$name" "PASS" "${elapsed}s"
    echo "--- PASS: $name (${elapsed}s) ---"
  else
    record_step "$name" "FAIL" "${elapsed}s"
    echo "--- FAIL: $name (exit $rc, ${elapsed}s) ---" >&2
  fi
}

skip_step() {
  local name="$1"
  local reason="$2"
  echo ""
  echo "=== $name ==="
  echo "WARNING: SKIPPING $name — $reason" >&2
  record_step "$name" "SKIP" "0s"
}

echo "Running DAT Study App verification (mode: $MODE) in $ROOT_DIR"

# 1. Static analysis
run_step "flutter analyze" flutter analyze

# 2. Full unit & widget test suite (full mode only)
if [ "$MODE" = "full" ]; then
  run_step "flutter test" flutter test
fi

# 3. Visual-match cube occlusion check
if [ -f "tool/check_visibility.dart" ]; then
  run_step "check_visibility.dart" dart run tool/check_visibility.dart
else
  skip_step "check_visibility.dart" "tool/check_visibility.dart not found"
fi

# 4. 100-seed independent oracle verification
if [ -f "tool/verify_questions.dart" ]; then
  run_step "verify_questions.dart (--seeds=100)" dart run tool/verify_questions.dart --seeds=100
elif [ "$MODE" = "quick" ] && [ -f "test/question_validity_fuzz_test.dart" ]; then
  run_step "question_validity_fuzz_test.dart" flutter test test/question_validity_fuzz_test.dart
else
  skip_step "verify_questions.dart (--seeds=100)" "tool/verify_questions.dart not found yet"
fi

TOTAL_END=$(date +%s)
TOTAL_ELAPSED=$((TOTAL_END - TOTAL_START))

echo ""
echo "================ VERIFICATION SUMMARY ($MODE) ================"
printf "%-36s %-8s %s\n" "STEP" "STATUS" "TIME"
printf "%-36s %-8s %s\n" "----" "------" "----"
i=0
while [ "$i" -lt "${#STEP_NAMES[@]}" ]; do
  printf "%-36s %-8s %s\n" "${STEP_NAMES[$i]}" "${STEP_STATUSES[$i]}" "${STEP_DURATIONS[$i]}"
  i=$((i + 1))
done
echo "------------------------------------------------------------"
echo "Total elapsed: ${TOTAL_ELAPSED}s"

if [ "$HAS_FAILURE" -ne 0 ]; then
  echo "RESULT: FAILED"
  exit 1
fi

echo "RESULT: PASSED"
exit 0
