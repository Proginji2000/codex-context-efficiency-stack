#!/usr/bin/env bash
# Supervision stockage P21 : tâche cron utilisateur, lecture seule, sans modèle.
# Sans argument : aucune action.
set -euo pipefail
usage() { printf 'Usage : %s {install|uninstall|status|run}\n' "${0##*/}"; }
(( $# )) || { usage; exit 0; }
(( EUID != 0 )) || { echo 'Compte utilisateur requis.' >&2; exit 1; }
data=$HOME/.local/share/p21-storage
mark='# p21-storage'
files=(p21-storage-collect.py p21-storage-check.py p21-storage-thresholds.json p21-storage-install.sh)
current() { crontab -l 2>/dev/null || true; }
case $1 in
  install)
    src=$(cd -- "$(dirname -- "$0")" && pwd)
    install -d -m 0700 -- "$data"
    for f in "${files[@]}"; do install -m 0644 -- "$src/$f" "$data/$f"; done
    { current | grep -vF "$mark" || true; echo "17 7 * * * /bin/bash $data/p21-storage-install.sh run $mark"; } | crontab -
    ;;
  uninstall)
    { current | grep -vF "$mark" || true; } | crontab -
    ;;
  status)
    current | grep -F "$mark" || echo 'Aucune tâche installée.'
    if [[ -f $data/dernier.json ]]; then cat "$data/dernier.json"; else echo 'Aucun contrôle exécuté.'; fi
    ;;
  run)
    umask 077
    /usr/bin/python3 -B "$data/p21-storage-collect.py" --output "$data/mesures.json"
    rc=0
    /usr/bin/python3 -B "$data/p21-storage-check.py" --input "$data/mesures.json" --state "$data/etat.json" > "$data/dernier.json" || rc=$?
    (( rc <= 3 )) || exit "$rc"
    if grep -q '"changed": *true' "$data/dernier.json"; then
      { date -Is; cat "$data/dernier.json"; } >> "$data/changements.log"
    fi
    ;;
  *) usage >&2; exit 2 ;;
esac
