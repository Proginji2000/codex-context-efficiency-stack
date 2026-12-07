#!/usr/bin/env bash
(
set -euo pipefail
umask 077
export LC_ALL=C
shopt -s nullglob

if (( EUID != 0 )); then
    printf '%s\n' 'STOP - Exécuter avec le compte root.' >&2
    exit 1
fi
if [[ $(hostname) != pve-homelab ]]; then
    printf '%s\n' 'STOP - Hôte attendu : pve-homelab.' >&2
    exit 1
fi

source_dir=/var/tmp
expected_sha=b2e55259465bd8eab4ae2db5c4ada971029b08c5417c01d33bafaa03c5b487f9
backup_name=vzdump-qemu-202-2026_10_13-16_20_06.vma.zst
backups=("/var/lib/vz/dump/$backup_name" "/mnt/backup-ssd/dump/$backup_name")
date_utc=$(date -u +%Y%m%dT%H%M%SZ)
archive_dir=$(mktemp -d -- "/root/f02-archive-${date_utc}-XXXXXX")
report=$archive_dir/rapport.txt
: > "$report"

list_evidence_dirs() {
    dirs=()
    local path
    for path in ./f02*; do
        if [[ -L $path ]]; then
            printf 'Lien hors des répertoires copiés : %q -> ' "$path"
            readlink -- "$path" || return 1
        elif [[ -d $path ]]; then
            dirs+=("$path")
        else
            printf 'Entrée hors des répertoires copiés (%s) : %q\n' \
                "$(stat -c '%F' -- "$path")" "$path"
        fi
    done
    if (( ${#dirs[@]} == 0 )); then
        printf '%s\n' 'Aucun répertoire F02 trouvé.'
        return 1
    fi
}

inventory() {
    local kind path target
    find -P "$@" -printf '%y\0%p\0%l\0' |
        while IFS= read -r -d '' kind &&
              IFS= read -r -d '' path &&
              IFS= read -r -d '' target; do
            printf '%s %q %q\n' "$kind" "$path" "$target" || return 1
        done | sort
}

manifest() {
    find -P "$@" -type f -print0 | sort -z | xargs -0 -r sha256sum --
}

check_evidence_tar() {
    local path actual found=0 failed=0
    find -P "$@" -name evidence-r32.tar -print0 > "$archive_dir/evidence-r32.liste" || return 1
    while IFS= read -r -d '' path; do
        found=1
        if [[ ! -f $path || -L $path ]]; then
            printf 'evidence-r32.tar doit être un fichier régulier : %q\n' "$path"
            failed=1
            continue
        fi
        actual=$(sha256sum < "$path") || return 1
        actual=${actual%% *}
        printf 'evidence-r32.tar %q SHA-256 %s\n' "$path" "$actual"
        if [[ $actual != "$expected_sha" ]]; then
            printf 'Empreinte attendue : %s\n' "$expected_sha"
            failed=1
        fi
    done < "$archive_dir/evidence-r32.liste"
    if (( ! found )); then
        printf '%s\n' 'Aucun evidence-r32.tar trouvé.'
        return 1
    fi
    return "$failed"
}

archive_evidence() {
    local -a dirs
    local expected usage free block_size entries inventory_size needed kind path target
    local failed=0
    cd -- "$source_dir" || return 1
    list_evidence_dirs || return 1
    for expected in f02-v6-r2 f02-v6-r31 f02-v6-r32 f02-r32-check.kWsrAi; do
        if [[ ! -d ./$expected || -L ./$expected ]]; then
            printf 'Répertoire attendu absent ou symbolique : %s\n' "$expected"
            failed=1
        fi
    done

    inventory "${dirs[@]}" > "$archive_dir/source.inventaire" || return 1
    printf '%s\n' 'Liens symboliques et fichiers spéciaux (type, chemin, cible éventuelle) :'
    while read -r kind path target; do
        case $kind in
            d|f) ;;
            *) printf '  %s %s %s\n' "$kind" "$path" "$target" ;;
        esac
    done < "$archive_dir/source.inventaire"

    usage=$(du --apparent-size --block-size=1 --count-links --summarize --total -- "${dirs[@]}") || return 1
    usage=${usage##*$'\n'}
    usage=${usage%%$'\t'*}
    free=$(df --block-size=1 --output=avail -- "$archive_dir") || return 1
    free=${free##*$'\n'}
    block_size=$(stat -f -c '%S' -- "$archive_dir") || return 1
    entries=$(wc -l < "$archive_dir/source.inventaire") || return 1
    inventory_size=$(stat -c '%s' -- "$archive_dir/source.inventaire") || return 1
    if [[ ! $usage =~ ^[0-9]+$ || ! $free =~ ^[[:blank:]]*[0-9]+$ ||
          ! $block_size =~ ^[0-9]+$ || ! $entries =~ ^[[:blank:]]*[0-9]+$ ]]; then
        printf '%s\n' 'Espace nécessaire ou disponible non mesurable.'
        return 1
    fi
    # Prévoir les blocs partiels et les fichiers de contrôle, en plus des données.
    needed=$((usage + (entries + 16) * block_size + 8 * inventory_size + 16 * 1024 * 1024))
    printf 'Espace disponible : %s octets. Estimation avec marge : %s octets.\n' "$((free))" "$needed"
    if (( free < needed )); then
        printf '%s\n' 'Espace insuffisant pour la copie.'
        return 1
    fi

    manifest "${dirs[@]}" > "$archive_dir/source.sha256" || return 1
    mkdir -- "$archive_dir/preuves" || return 1
    cp -a -- "${dirs[@]}" "$archive_dir/preuves/" || failed=1

    # Les chemins relatifs sont les mêmes dans les deux manifestes.
    if ! (
        cd -- "$archive_dir/preuves" || exit 1
        inventory "${dirs[@]}" > "$archive_dir/copie.inventaire" &&
        manifest "${dirs[@]}" > "$archive_dir/copie.sha256" &&
        cmp -s -- "$archive_dir/source.inventaire" "$archive_dir/copie.inventaire" &&
        cmp -s -- "$archive_dir/source.sha256" "$archive_dir/copie.sha256"
    ); then
        printf '%s\n' 'Inventaire ou manifeste de la copie différent ou non mesurable.'
        failed=1
    else
        printf '%s\n' 'Inventaire et manifeste SHA-256 vérifiés sur la copie.'
    fi

    if ! (
        list_evidence_dirs &&
        inventory "${dirs[@]}" > "$archive_dir/source-apres.inventaire" &&
        manifest "${dirs[@]}" > "$archive_dir/source-apres.sha256" &&
        cmp -s -- "$archive_dir/source.inventaire" "$archive_dir/source-apres.inventaire" &&
        cmp -s -- "$archive_dir/source.sha256" "$archive_dir/source-apres.sha256"
    ); then
        printf '%s\n' 'La source a changé pendant la copie ou sa relecture a échoué.'
        failed=1
    else
        printf '%s\n' 'Inventaire et manifeste SHA-256 stables à la relecture de la source.'
    fi

    (cd -- "$archive_dir/preuves" && check_evidence_tar "${dirs[@]}") || failed=1
    return "$failed"
}

backup_metadata() {
    stat --printf='%d:%i\t%s\t%y\t%z\t%w' -- "$1"
}

compare_backups() {
    local -a before=() sha=() identity=()
    local i path after failed=0
    for i in "${!backups[@]}"; do
        path=${backups[i]}
        printf 'Sauvegarde : %s\n' "$path"
        if [[ ! -f $path || -L $path ]] || ! before[i]=$(backup_metadata "$path"); then
            printf '%s\n' 'Fichier régulier absent ou métadonnées non mesurables.'
            failed=1
            continue
        fi
        identity[i]=${before[i]%%$'\t'*}
        printf '  Périphérique:inode, octets, modification, changement, création : %s\n' "${before[i]}"
        if ! sha[i]=$(ionice -c 3 nice -n 19 sha256sum -- "$path"); then
            printf '%s\n' '  SHA-256 : NON MESURE'
            failed=1
            continue
        fi
        sha[i]=${sha[i]%% *}
        printf '  SHA-256 : %s\n' "${sha[i]}"
    done

    for i in "${!before[@]}"; do
        path=${backups[i]}
        if [[ ! -f $path || -L $path ]] || ! after=$(backup_metadata "$path") ||
           [[ $after != "${before[i]}" ]]; then
            printf 'Sauvegarde modifiée pendant la mesure : %s\n' "$path"
            unset "identity[$i]"
            failed=1
        fi
    done
    if [[ -z ${identity[0]:-} || -z ${identity[1]:-} ]]; then
        printf '%s\n' 'Même inode : NON MESURE'
    elif [[ ${identity[0]} == "${identity[1]}" ]]; then
        printf '%s\n' 'Même inode : OUI'
    else
        printf '%s\n' 'Même inode : NON'
    fi
    if (( failed )); then
        printf '%s\n' 'Comparaison : NON MESURE'
        return 1
    fi
    if [[ ${sha[0]} == "${sha[1]}" ]]; then
        printf '%s\n' 'Comparaison : IDENTIQUES'
        return 0
    fi
    printf '%s\n' 'Comparaison : DIFFERENTES'
    return 1
}

inspect_vms() {
    local vm failed=0
    for vm in 9101 9403 9510 9520; do
        printf 'qm status %s\n' "$vm"
        qm status "$vm" || failed=1
        printf 'qm listsnapshot %s\n' "$vm"
        qm listsnapshot "$vm" || failed=1
    done
    return "$failed"
}

run_part() {
    local label=$1 action=$2
    printf '\n%s\n' "$label" | tee -a -- "$report" || exit_status=1
    if "$action" 2>&1 | tee -a -- "$report"; then
        verdicts+=("$label : PASS")
    else
        verdicts+=("$label : FAIL")
        exit_status=1
    fi
}

verdicts=()
exit_status=0
printf 'Archive créée : %s\n' "$archive_dir" | tee -a -- "$report"
run_part 'Archivage F02' archive_evidence
run_part 'Comparaison des sauvegardes' compare_backups
run_part 'État et snapshots des VM' inspect_vms
{
    printf '\nVerdicts\n'
    printf '%s\n' "${verdicts[@]}"
    printf 'Rapport : %s\n' "$report"
} | tee -a -- "$report"
exit "$exit_status"
)
