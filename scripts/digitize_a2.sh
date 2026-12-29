#!/usr/bin/env zsh
# Convenience wrapper for Grammaire active A2 (delegates to unified scripts/digitize_level.sh).
#
# Examples:
#   ./scripts/digitize_a2.sh --inspect
#   ./scripts/digitize_a2.sh --answer-key                                # 0 tokens
#   ./scripts/digitize_a2.sh --render-all                                # 0 tokens
#   ./scripts/digitize_a2.sh --transcripts
#   ./scripts/digitize_a2.sh --verify-offline --all-existing --transcripts # 0 tokens
#   ./scripts/digitize_a2.sh --module a2_m01 --register
#   ./scripts/digitize_a2.sh --align-audio --map-tracks --align-heuristic --verify-timings
#   ./scripts/digitize_a2.sh --verify --all-existing --auto-fix

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
exec "$ROOT/scripts/digitize_level.sh" a2 "$@"
