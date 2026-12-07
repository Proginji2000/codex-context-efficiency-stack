# Supervision P21 du stockage

La sonde utilise Python 3.8+ sous Linux. Elle relève les montages locaux avec
`os.statvfs` et lit les mesures distantes dans un fichier JSON. Elle travaille
sans réseau ni sous-processus.

## Utilisation

Sur VM9501, lancez le contrôle avec un fichier de mesures actualisé.

```sh
python3 scripts/p21-storage-check.py --input mesures.json
python3 scripts/p21-storage-check.py --input mesures.json --preflight --need-gib 12
```

Le fichier [des seuils](../scripts/p21-storage-thresholds.json) configure
VM9501 sur `/` et les autres cibles en entrée JSON. Utilisez `--config FICHIER`
pour choisir les cibles et adapter leurs chemins, leurs seuils et la péremption.
Pour une cible locale, renseignez `mount` avec le chemin absolu du montage.
`free_gib` mesure l'espace disponible pour un utilisateur non privilégié.
`used_pct` rapporte les blocs utilisés aux blocs utilisés ou disponibles.

Le contrôle produit une ligne JSON. Chaque entrée de `checks` indique la cible,
la mesure et son état, avec sa valeur ou la cause de l'état `UNKNOWN`.
L'état global suit l'ordre `STOP` (2), `UNKNOWN` (3), `WARN` (1), `OK` (0).
Une erreur d'usage ou de configuration sort avec le code 4 et un message sur stderr.
Les seuils sont stricts. Une valeur égale à un seuil conserve le niveau inférieur.

Le préflight ajoute un contrôle sur `preflight_target`, VM9501 par défaut.
Il donne `STOP` si l'espace libre est inférieur à deux fois `--need-gib`
plus le seuil STOP de `free_gib` pour cette cible.

`--state FICHIER` mémorise le dernier état global par remplacement atomique.
Utilisez un répertoire parent existant et accessible en écriture.
La première exécution enregistre la référence avec `changed=false`.
Seule une transition d'état donne `changed=true`. Si le fichier est inaccessible
ou invalide, le contrôle d'état donne `UNKNOWN`.
Le remplacement utilise un fichier temporaire privé dans le même répertoire.

## Mesures distantes

Fournissez un horodatage ISO 8601 avec fuseau pour chaque cible, à l'instant de
la collecte. Les valeurs sont des nombres en Gio ou en pourcentage de 0 à 100.
Une mesure absente, incohérente, future ou trop ancienne donne `UNKNOWN`.
La péremption `max_age_seconds` vaut 900 secondes par défaut. L'âge limite est inclus.
Pour plusieurs pools thin, déclarez une cible par pool avec ses deux mesures.
Remplacez les horodatages de cet exemple par ceux de votre collecte.

```json
{
  "measurements": {
    "thin_pool":  {"timestamp":"2026-12-07T12:00:00Z","data_pct":45,"metadata_pct":31},
    "host_root":  {"timestamp":"2026-12-07T12:00:00Z","used_pct":52},
    "backup_ssd": {"timestamp":"2026-12-07T12:00:00Z","used_pct":41},
    "pc_c":       {"timestamp":"2026-12-07T12:00:00Z","free_gib":214},
    "wsl":        {"timestamp":"2026-12-07T12:00:00Z","size_gib":42}
  }
}
```

## Exemple systemd (non déployé)

Cet exemple suppose que le fichier d'entrée est alimenté séparément et que le
compte du service peut écrire dans le répertoire d'état.

`p21-storage-check.service`

```ini
[Service]
Type=oneshot
ExecStart=/usr/bin/python3 /opt/p21/scripts/p21-storage-check.py --input /var/lib/p21/storage-input.json --state /var/lib/p21/storage-state.json
SuccessExitStatus=1
```

`p21-storage-check.timer`

```ini
[Timer]
OnBootSec=1min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
```

## Installateur retenu — installé le 07/12/2026

`systemd --user` n'est pas disponible sur VM9501 (pas de linger). `scripts/p21-storage-install.sh install` crée une tâche `cron` quotidienne (07:17) pour le compte courant. Retour : `uninstall`. État : `status`.
La lecture de la crontab arrête sans écrire en cas d'erreur. La table précédente est copiée dans `~/.local/share/p21-storage/crontab.avant`.
Essais avec une fausse crontab (non versionnés) : table absente, entrées conservées, double installation, désinstallation, erreur de lecture. Pas de revue indépendante.
Les mesures de l'hôte Proxmox restent `UNKNOWN`. Aucun canal d'alerte n'est branché.
