#!/usr/bin/env zsh
# Unified Multi-Level (A1 / A2 / B1 / B2) Digitization, Answer-Key, Audio-Chunk & QA Entrypoint.
#
# Usage:
#   ./scripts/digitize_level.sh <a1|a2|b1|b2> <command> [flags]
#
# Zero-token local commands (0 API calls):
#   ./scripts/digitize_level.sh a1 --inspect
#   ./scripts/digitize_level.sh a2 --answer-key
#   ./scripts/digitize_level.sh a2 --render-all
#   ./scripts/digitize_level.sh a1 --verify-offline --all-existing --transcripts
#   ./scripts/digitize_level.sh a1 --align-audio --align-heuristic --tracks 20-42 --verify-timings
#
# Gemini-powered commands (when API quota is available):
#   ./scripts/digitize_level.sh a2 --extract-toc
#   ./scripts/digitize_level.sh a2 --transcripts
#   ./scripts/digitize_level.sh a1 --module a1_m03 --register
#   ./scripts/digitize_level.sh a1 --verify --all-existing --auto-fix
#   ./scripts/digitize_level.sh a1 --align-audio --align-items --tracks 20-42 --inject-units

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [[ $# -lt 1 ]]; then
  echo "Usage: ./scripts/digitize_level.sh <a1|a2|b1|b2> [--inspect|--answer-key|--render-all|--extract-toc|--transcripts|--align-audio|--verify-offline|--verify|...]"
  exit 1
fi

LEVEL="${1:l}"
shift

case "$LEVEL" in
  a1|a2|b1|b2) ;;
  *)
    echo "ERROR: Invalid level '$LEVEL'. Must be one of: a1, a2, b1, b2" >&2
    exit 1
    ;;
esac

LEVEL_UPPER="${LEVEL:u}"
PDF_PATH="$ROOT/books/Grammaire active ${LEVEL_UPPER}.pdf"
RENDER_DIR="$ROOT/build/rendered/${LEVEL}"

run_py_env() {
  local script="$1"
  shift
  if command -v uv >/dev/null 2>&1; then
    uv run --project "$ROOT/scripts/pipeline" python "$script" "$@"
  else
    python3 "$script" "$@"
  fi
}

if [[ $# -eq 0 ]]; then
  python3 "$ROOT/scripts/digitize_unit.py" --level "$LEVEL" --inspect-book
  exit 0
fi

case "$1" in
  --inspect)
    shift
    python3 "$ROOT/scripts/digitize_unit.py" --level "$LEVEL" --inspect-book "$@"
    ;;
  --answer-key)
    shift
    python3 "$ROOT/scripts/extract_answer_key.py" --level "$LEVEL" "$@"
    ;;
  --render-all)
    shift
    swift -module-cache-path /tmp/swift-mod-cache "$ROOT/scripts/render_pdf_pages.swift" \
      --pdf "$PDF_PATH" \
      --out "$RENDER_DIR" \
      --pages all \
      --dpi 200 "$@"
    ;;
  --extract-toc)
    shift
    run_py_env "$ROOT/scripts/digitize_unit.py" --level "$LEVEL" --extract-toc "$@"
    ;;
  --transcripts)
    shift
    run_py_env "$ROOT/scripts/digitize_unit.py" --level "$LEVEL" --extract-transcripts "$@"
    ;;
  --align-audio)
    shift
    run_py_env "$ROOT/scripts/align_audio.py" --level "$LEVEL" "$@"
    ;;
  --verify-offline)
    shift
    python3 "$ROOT/scripts/verify_unit.py" --level "$LEVEL" --offline-only "$@"
    ;;
  --verify)
    shift
    run_py_env "$ROOT/scripts/verify_unit.py" --level "$LEVEL" "$@"
    ;;
  *)
    run_py_env "$ROOT/scripts/digitize_unit.py" --level "$LEVEL" "$@"
    ;;
esac
