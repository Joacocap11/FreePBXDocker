#!/usr/bin/env bash
set -e

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"
docker compose logs --follow --tail=200 "$@"
