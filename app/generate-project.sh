#!/bin/sh
# Generates app/Stacks.xcodeproj, injecting machine-specific values from ../.env (see .env.example).
set -e
app="$(cd "$(dirname "$0")" && pwd)"
if [ -f "$app/../.env" ]; then set -a; . "$app/../.env"; set +a; fi
export STACKS_SERVER_URL="${STACKS_SERVER_URL:-}"
export DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
[ -n "$DEVELOPMENT_TEAM" ] || echo "note: DEVELOPMENT_TEAM is empty (set it in .env to sign for a device)" >&2
cd "$app"
xcodegen generate "$@"
# Generates Stacks.xcodeproj: `cd app && ./generate-project.sh` (the .xcodeproj isn't committed; it carries values from .env).
