#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
checker="$repo_dir/scripts/check-delegation-contract.sh"
fixture_dir=$(mktemp -d "$repo_dir/test/.fixtures.XXXXXXXX")
trap 'rm -rf -- "$fixture_dir"' EXIT

cat > "$fixture_dir/conforme.md" <<'FIXTURE'
DIRECT-LOT
engine_submit
découpe
sous-agents natifs
runtime.stale
priorité Codex
FIXTURE

printf 'Fixture conforme (attendu : 0) :\n'
"$checker" "$fixture_dir/conforme.md"
printf 'Fixture non conforme (attendu : 1) :\n'
grep -Fv 'priorité Codex' "$fixture_dir/conforme.md" > "$fixture_dir/non-conforme.md"
if "$checker" "$fixture_dir/non-conforme.md"; then
  printf 'FAIL : la fixture non conforme a été acceptée\n' >&2
  exit 1
else
  result=$?
  if ((result != 1)); then
    printf 'FAIL : code inattendu : %s\n' "$result" >&2
    exit 1
  fi
  printf 'Code observé : %s\n' "$result"
fi

expect_failure() {
  local result
  if "$checker" "$@" > /dev/null 2>&1; then
    printf 'FAIL : entrée non conforme acceptée\n' >&2
    exit 1
  else
    result=$?
    if ((result != 1)); then
      printf 'FAIL : code inattendu : %s\n' "$result" >&2
      exit 1
    fi
  fi
}

while IFS= read -r marker; do
  grep -Fv -- "$marker" "$fixture_dir/conforme.md" > "$fixture_dir/manquant.md"
  expect_failure "$fixture_dir/manquant.md"
done < "$fixture_dir/conforme.md"
cp "$fixture_dir/conforme.md" "$fixture_dir/interdit.md"
printf '%s\n' 'Si `mode` vaut `direct`, fais-le toi-même' >> "$fixture_dir/interdit.md"
expect_failure "$fixture_dir/interdit.md"
expect_failure "$fixture_dir/conforme.md" "$fixture_dir/non-conforme.md"
expect_failure "$fixture_dir/absent.md"
expect_failure
printf 'PASS : six marqueurs, formule interdite, plusieurs fichiers, fichier absent et aucun argument\n'
