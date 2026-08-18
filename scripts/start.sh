#!/usr/bin/env bash
set -e

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

if [[ ! -f .env ]]; then
  echo "Falta .env. Ejecutá: cp .env.example .env" >&2
  exit 1
fi

docker compose up -d --build
docker compose ps
