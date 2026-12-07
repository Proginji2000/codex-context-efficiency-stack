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
# Seule l'absence de crontab vaut liste vide. Toute autre erreur de lecture arrête sans écrire.
table=''
read_crontab() {
  local err rc=0 message
  err=$(mktemp)
  table=$(LC_ALL=C crontab -l 2>"$err") || rc=$?
  message=$(<"$err")
  rm -f -- "$err"
  (( rc )) || return 0
  if [[ -z $table && $message == "no crontab for $(id -un)" ]]; then return 0; fi
  echo 'STOP : lecture de crontab impossible. Aucune modification.' >&2
  exit 1
}
# Réécrit la table sans la ligne P21, puis ajoute la ligne fournie. Copie préalable conservée.
write_crontab() {
  install -d -m 0700 -- "$data"
  ( umask 077; printf '%s\n' "$table" > "$data/crontab.avant" )
  {
    [[ -z $table ]] || printf '%s\n' "$table" | awk -v m="$mark" 'index($0, m) == 0'
    [[ -z ${1:-} ]] || printf '%s\n' "$1"
  } | crontab -
}
case $1 in
  install)
    read_crontab
    src=$(cd -- "$(dirname -- "$0")" && pwd)
    install -d -m 0700 -- "$data"
    for f in "${files[@]}"; do install -m 0644 -- "$src/$f" "$data/$f"; done
    write_crontab "17 7 * * * /bin/bash $data/p21-storage-install.sh run $mark"
    ;;
  uninstall)
    read_crontab
    write_crontab
    ;;
  status)
    read_crontab
    grep -F "$mark" <<< "$table" || echo 'Aucune tâche installée.'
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
