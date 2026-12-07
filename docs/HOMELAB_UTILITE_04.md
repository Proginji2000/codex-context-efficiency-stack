# HOMELAB-UTILITE-04 — accords S1, S2, M1, F1 (2026-12-07)

## État

| Code | Objet | État |
|---|---|---|
| M1 | Pilote mémoire de 3 entrées | **PASS** : entrées 94 à 96 présentes à distance, empreintes égales ; 247 en attente ; `writes_enabled=0` |
| F1 | Cron de supervision sur VM9501 | **PASS** : installé (07:17), un passage manuel en environnement réduit `rc=0` ; premier déclenchement cron non constaté |
| S1, S2 | Nettoyage PC | autorisés ; à exécuter par le propriétaire (bloc 1) |
| S3 | Doublon de sauvegarde VM202 | **non autorisé** ; après copie `E:` vérifiée et décision distincte |

Pilote M1 : il ne couvre que des entrées antérieures aux premières mémoires globales. La reprise complète demande un nouvel accord.
Supervision : état global `UNKNOWN` tant que les mesures Proxmox manquent. Aucun canal d'alerte.

Références GitHub `polymarket-crypto-lab` : relevées par ChatGPT (commentaire Trello). Le broker refuse ce dépôt (code 4) : non vérifiées par Claude.

## Bloc 1 — PC principal (PowerShell **non** administrateur, compte propriétaire)

Fermez d'abord Codex, les éditeurs, les jeux et les compilations. Coller le bloc entier.
Chaque suppression demande la phrase `SUPPRIMER DevTargets` puis `SUPPRIMER DXCache`. Toute autre saisie annule ce lot.
Le clone de référence utilise vos identifiants GitHub. Il ne recrée pas `C:\Dev\polymarket-crypto-lab`.

```powershell
& {
  $ErrorActionPreference = 'Stop'
  $k = 'C:\P21Workspace\export\homelab-utilite-03'
  $attendu = @{
    'HOMELAB_UTILITE_03_PC_ANALYSE.ps1'   = '41b7078e333d0d0724fe36b293148f33dffc3b74ecac1f54ff02c9f390495201'
    'HOMELAB_UTILITE_03_PC_COPIE.ps1'     = '3510b3a78d6f95ff75be889f8dea48f501228e8b076733e236f21b60cfddb14d'
    'HOMELAB_UTILITE_03_PC_NETTOYAGE.ps1' = '7729b6175946e0eb71d46d3d3344b552ac91132251c1ce31455e2842d347c1ce'
    'HOMELAB_UTILITE_03_PVE.sh'           = '25023f72dc7c07871afb7b09bb4958bbc168e870af0b0444e128a2dd133d5ea6'
  }
  foreach ($n in $attendu.Keys) {
    if ((Get-FileHash -LiteralPath "$k\$n" -Algorithm SHA256).Hash -ine $attendu[$n]) { throw "STOP - empreinte : $n" }
  }
  $ps = @('-NoProfile', '-ExecutionPolicy', 'Bypass')

  '=== 1. Reference des sources (clone nu)'
  $ref = 'C:\Dev\Archives\polymarket-crypto-lab-reference.git'
  if (Test-Path -LiteralPath $ref) { git -C $ref fetch origin '+refs/heads/*:refs/heads/*' }
  else { git clone --bare https://github.com/Proginji2000/polymarket-crypto-lab.git $ref }
  if ($LASTEXITCODE -ne 0) { Write-Warning 'Clone en echec : analyse incomplete.' }
  else {
    'Branches : ' + @(git -C $ref for-each-ref refs/heads).Count
    'Archive  : ' + (git -C $ref rev-parse refs/heads/archive/pre-windows-reinstall-20261025)
  }

  '=== 2. Analyse en lecture seule'
  New-Item -ItemType Directory -Force "$env:LOCALAPPDATA\P21" | Out-Null
  powershell.exe @ps -Command "& '$k\HOMELAB_UTILITE_03_PC_ANALYSE.ps1' -Reference '$ref','C:\Dev\market-intelligence-lab','C:\Dev\pokemon_stock_radar'"

  '=== 3. S1 puis S2 : simulation, puis suppression confirmee'
  foreach ($lot in 'DevTargets', 'DXCache') {
    powershell.exe @ps -File "$k\HOMELAB_UTILITE_03_PC_NETTOYAGE.ps1" -Lot $lot
    if ($LASTEXITCODE -ne 0) { Write-Warning "Simulation $lot en echec : lot non applique."; continue }
    powershell.exe @ps -File "$k\HOMELAB_UTILITE_03_PC_NETTOYAGE.ps1" -Lot $lot -Apply
  }

  '=== 4. Copie verifiee vers E: (environ 27,7 Gio, prealable a S3)'
  powershell.exe @ps -File "$k\HOMELAB_UTILITE_03_PC_COPIE.ps1"

  '=== 5. Depot du script Proxmox'
  scp "$k\HOMELAB_UTILITE_03_PVE.sh" root@homelab:/root/
}
```

À retourner : branches et SHA d'archive, chemin du rapport d'analyse, lignes `APRES`, ligne `PASS` de la copie.
Attendu pour l'archive : `95a81ca6c9793e159453c793c1d3640605366ecb`.

## Bloc 2 — Proxmox (root sur `pve-homelab`)

### 2a. Contrôles (lecture seule, coller ensemble)

```bash
cd /root
echo '25023f72dc7c07871afb7b09bb4958bbc168e870af0b0444e128a2dd133d5ea6  HOMELAB_UTILITE_03_PVE.sh' | sha256sum -c -
for v in 9510 9520 9403; do
  echo "== VM $v"; qm status "$v"
  qm config "$v" --current 1 | grep -E '^(name|memory|vmstatestorage|hostpci|lock|scsi|virtio|sata)'
  qm listsnapshot "$v"
done
pvesm status
```

STOP si : empreinte en échec, ligne `lock:` ou `hostpci`, ou espace insuffisant.
Espace (RECOMMANDATION, marge prudente) : le stockage vmstate doit offrir au moins 2 × RAM de la VM + 1 Gio. `memory` est en Mio ; `pvesm` affiche des Kio. Sans `vmstatestorage`, vérifier le stockage des disques de la VM.

### 2b. Actions (**une commande à la fois**, VMID à retaper)

```bash
bash HOMELAB_UTILITE_03_PVE.sh hiberner 9510
```
```bash
bash HOMELAB_UTILITE_03_PVE.sh hiberner 9520
```
Jellyfin (VM9403), seulement si personne ne l'utilise et hors session P11 :
```bash
bash HOMELAB_UTILITE_03_PVE.sh arreter 9403
```
Contrôle :
```bash
bash HOMELAB_UTILITE_03_PVE.sh etat
```

Retour : `reveiller 9510`, `reveiller 9520`, `demarrer 9403`.
Hibernation jamais essayée sur ces VM. En cas d'erreur, ne pas relancer : transmettre la sortie.
**VM9101 reste allumée** jusqu'à validation de l'accès distant alternatif (`HOMELAB_UTILITE_01_CONSOLIDATION.md` §3).
