#!/usr/bin/env bash
set -euo pipefail

if (($# == 0)); then
  printf 'Usage : %s FICHIER [FICHIER ...]\n' "$0" >&2
  exit 1
fi

markers=(
  'DIRECT-LOT'
  'engine_submit'
  'découpe'
  'sous-agents natifs'
  'runtime.stale'
  'priorité Codex'
)
forbidden='Si `mode` vaut `direct`, fais-le toi-même'
status=0

for file in "$@"; do
  if [[ ! -f "$file" || ! -r "$file" ]]; then
    printf 'FAIL %s : fichier illisible ou absent\n' "$file" >&2
    status=1
    continue
  fi
  file_status=0
  for marker in "${markers[@]}"; do
    if ! LC_ALL=C grep -Fiq -- "$marker" "$file"; then
      printf 'FAIL %s : marqueur absent : %s\n' "$file" "$marker"
      file_status=1
    fi
  done
  if LC_ALL=C grep -Fiq -- "$forbidden" "$file"; then
    printf 'FAIL %s : formule interdite présente\n' "$file"
    file_status=1
  fi
  if ((file_status == 0)); then
    printf 'PASS %s : marqueurs présents, formule interdite absente\n' "$file"
  else
    status=1
  fi
done
exit "$status"
