#!/usr/bin/env bash
set -euo pipefail

COUNT=5
SEED=1
TYPE="all"
OUT="build/verification"

usage() {
  cat <<'EOF'
Usage: bash tool/render_samples.sh [--count=N] [--seed=S] [--type=T] [--out=DIR]

Renders blind question sample PNGs using the real Flutter painter/view widgets
and writes the blind manifest separately from the answer key:
  <out>/images/<type>_seed<S>.png
  <out>/manifest.json   (blind input only: zero answer-leak keys)
  <out>/answers.json    (answer key + metadata for post-hoc diffing)

Options:
  --count=N   Number of samples per question type (default: 5)
  --seed=S    Starting integer seed (default: 1)
  --type=T    Question type: all | visual_match | angle_ranking | cube_counting | hole_punching | keyhole (default: all)
  --out=DIR   Output directory (default: build/verification)
  -h, --help  Show this help message
EOF
}

for arg in "$@"; do
  case "$arg" in
    --count=*)
      COUNT="${arg#*=}"
      ;;
    --seed=*)
      SEED="${arg#*=}"
      ;;
    --type=*)
      TYPE="${arg#*=}"
      ;;
    --out=*)
      OUT="${arg#*=}"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "$TYPE" in
  all|visual_match|angle_ranking|cube_counting|hole_punching|keyhole)
    ;;
  *)
    echo "Invalid --type='$TYPE' (expected: all, visual_match, angle_ranking, cube_counting, hole_punching, keyhole)" >&2
    exit 2
    ;;
esac

if ! [[ "$COUNT" =~ ^[0-9]+$ ]] || [ "$COUNT" -lt 1 ]; then
  echo "Invalid --count='$COUNT' (expected integer >= 1)" >&2
  exit 2
fi

if ! [[ "$SEED" =~ ^[0-9]+$ ]]; then
  echo "Invalid --seed='$SEED' (expected integer >= 0)" >&2
  exit 2
fi

# Resolve repo root so the script works from any current working directory.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

# Resolve FLUTTER_ROOT without invoking `flutter --version` (fast & sandbox-safe).
if [ -z "${FLUTTER_ROOT:-}" ] && command -v flutter >/dev/null 2>&1; then
  FLUTTER_BIN="$(command -v flutter)"
  FLUTTER_REAL="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$FLUTTER_BIN" 2>/dev/null || echo "$FLUTTER_BIN")"
  FLUTTER_ROOT="$(cd "$(dirname "$FLUTTER_REAL")/.." && pwd)"
fi

mkdir -p "$OUT/images"

DART_DEFINES=(
  "--dart-define=SAMPLE_COUNT=$COUNT"
  "--dart-define=SAMPLE_SEED=$SEED"
  "--dart-define=SAMPLE_TYPE=$TYPE"
  "--dart-define=SAMPLE_OUT=$OUT"
)
if [ -n "${FLUTTER_ROOT:-}" ]; then
  DART_DEFINES+=("--dart-define=FLUTTER_ROOT=$FLUTTER_ROOT")
fi

echo "Rendering samples: type=$TYPE count=$COUNT seed=$SEED out=$OUT"
flutter test --no-pub --reporter=expanded test/render_question_samples_test.dart "${DART_DEFINES[@]}"
