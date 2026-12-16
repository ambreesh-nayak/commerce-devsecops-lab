#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .secrets
if [[ ! -s .secrets/db_password ]]; then
  (umask 077; openssl rand -hex 24 > .secrets/db_password)
fi
# Compose bind-mounted secret files must be readable by the non-root container.
# Restrict host-directory traversal to the initiating user.
chmod 700 .secrets
chmod 444 .secrets/db_password
if [[ "${1:-}" == "--prepare-only" ]]; then exit 0; fi
if [[ "${1:-}" == "--no-build" ]]; then
  shift
  docker compose up --no-build --wait "$@"
else
  docker compose up --build --wait "$@"
fi
