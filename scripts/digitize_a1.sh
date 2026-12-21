#!/usr/bin/env zsh
# Convenience entrypoint for Phase 1 digitization of books/Grammaire active A1.pdf.
#
# Examples:
#   ./scripts/digitize_a1.sh --inspect
#   ./scripts/digitize_a1.sh --render-all
#   ./scripts/digitize_a1.sh --transcripts
#   ./scripts/digitize_a1.sh --units a1_u03,a1_u04 --dry-run
#   ./scripts/digitize_a1.sh --units a1_u03,a1_u04 --register
#   ./scripts/digitize_a1.sh --module a1_m03 --verify --register
#   ./scripts/digitize_a1.sh --verify --module a1_m02 --auto-fix
#   ./scripts/digitize_a1.sh --all-missing --verify --register

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

run_py() {
  if command -v uv >/dev/null 2>&1; then
    uv run --project "$ROOT/scripts/pipeline" python "$ROOT/scripts/digitize_unit.py" "$@"
  else
    python3 "$ROOT/scripts/digitize_unit.py" "$@"
  fi
}

run_verify_py() {
  if command -v uv >/dev/null 2>&1; then
    uv run --project "$ROOT/scripts/pipeline" python "$ROOT/scripts/verify_unit.py" "$@"
  else
    python3 "$ROOT/scripts/verify_unit.py" "$@"
  fi
}

if [[ $# -eq 0 ]]; then
  run_py --level a1 --inspect-book
  exit 0
fi

case "$1" in
  --inspect)
    shift
    python3 "$ROOT/scripts/digitize_unit.py" --level a1 --inspect-book "$@"
    ;;
  --render-all)
    shift
    swift "$ROOT/scripts/render_pdf_pages.swift" \
      --pdf "$ROOT/books/Grammaire active A1.pdf" \
      --out "$ROOT/build/rendered/a1" \
      --pages all \
      --dpi 200 "$@"
    ;;
  --transcripts)
    shift
    run_py --level a1 --extract-transcripts "$@"
    ;;
  --verify)
    shift
    run_verify_py --level a1 "$@"
    ;;
  *)
    run_py --level a1 "$@"
    ;;
esac
