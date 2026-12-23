#!/usr/bin/env zsh
# Convenience wrapper for Grammaire active A1 (delegates to unified scripts/digitize_level.sh).
#
# Examples:
#   ./scripts/digitize_a1.sh --inspect
#   ./scripts/digitize_a1.sh --answer-key                                # 0 tokens
#   ./scripts/digitize_a1.sh --verify-offline --all-existing --transcripts # 0 tokens
#   ./scripts/digitize_a1.sh --module a1_m03 --register
#   ./scripts/digitize_a1.sh --align-audio --align-heuristic --tracks 20-42 --verify-timings
#   ./scripts/digitize_a1.sh --verify --all-existing --auto-fix

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$ROOT/scripts/digitize_level.sh" a1 "$@"
