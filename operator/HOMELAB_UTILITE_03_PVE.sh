#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
umask 077

stop() { printf 'STOP - %s\n' "$*" >&2; exit 1; }

(( EUID == 0 )) || stop 'Compte root requis.'
[[ $(hostname) == pve-homelab ]] || stop 'Hôte attendu : pve-homelab.'

case ${1:-} in
    etat)
        (( $# == 1 )) || stop 'Usage : etat'
        failed=0
        for vmid in 9510 9520 9403 9101; do
            printf 'VM %s - ' "$vmid"
            qm status "$vmid" || failed=1
        done
        exit "$failed"
        ;;
    empreintes)
        (( $# == 1 )) || stop 'Usage : empreintes'
        archive=/root/f02-archive-20261207T213501Z-8NsulA
        backup=/mnt/backup-ssd/dump/vzdump-qemu-202-2026_10_13-16_20_06.vma.zst
        [[ -d $archive && ! -L $archive && -f $backup && ! -L $backup ]] ||
            stop 'Archive ou sauvegarde régulière indisponible.'
        output=$(mktemp -d -- /root/homelab-empreintes-XXXXXXXX)
        printf 'Rapport : %s/SHA256SUMS\n' "$output"
        {
            find -P "$archive" -type f -print0 | sort -z | xargs -0 -r sha256sum --
            sha256sum -- "$backup"
        } > "$output/SHA256SUMS"
        zstd -t -- "$backup"
        exit
        ;;
    hiberner|reveiller|arreter|demarrer) action=$1 ;;
    *) stop 'Usage : etat | empreintes | {hiberner|reveiller|arreter|demarrer} <vmid> [--acces-distant-verifie]' ;;
esac

vmid=${2:-}
case $vmid in
    9101)
        [[ $# == 3 && $3 == --acces-distant-verifie ]] ||
            stop 'VM 9101 : option --acces-distant-verifie requise.'
        ;;
    9510|9520|9403) (( $# == 2 )) || stop 'Arguments inattendus.' ;;
    *) stop 'VM autorisées : 9510, 9520, 9403, 9101.' ;;
esac

printf 'Retapez le VMID %s pour %s : ' "$vmid" "$action" >/dev/tty ||
    stop 'Terminal interactif requis.'
IFS= read -r confirmation </dev/tty || stop 'Confirmation interactive requise.'
[[ $confirmation == "$vmid" ]] || stop 'Confirmation incorrecte.'

case $action in
    hiberner)
        state=$(qm status "$vmid") || stop 'État de la VM indisponible.'
        [[ $state == 'status: running' ]] || stop 'VM non active.'
        config=$(qm config "$vmid" --current 1) || stop 'Configuration de la VM indisponible.'
        if [[ $config =~ (^|$'\n')hostpci[0-9]+: ]]; then
            stop 'Périphérique hostpci présent.'
        fi
        storage=$(awk '$1 == "vmstatestorage:" {print $2}' <<< "$config")
        if [[ -n $storage ]]; then
            printf 'Espace disponible sur le stockage vmstate configuré\n'
            pvesm status --storage "$storage"
        else
            printf 'Espace disponible par stockage. Proxmox choisit le stockage vmstate.\n'
            pvesm status
        fi
        command=(qm suspend "$vmid" --todisk 1)
        ;;
    reveiller|demarrer) command=(qm start "$vmid") ;;
    arreter) command=(qm shutdown "$vmid" --timeout 180) ;;
esac

result=0
"${command[@]}" || result=$?
qm status "$vmid" || exit 1
exit "$result"
