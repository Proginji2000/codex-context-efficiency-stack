# P21-FIX-01 — canal permanent de ressources personnelles (Windows / WSL)

État : **déployé et accepté en exploitation le 2026-12-01** (lecture Windows et WSL personnelle, refus, révocation ciblée, journaux). Bilan, capacités validées et restant à qualifier : `docs/FIX01_BILAN_FINAL.md`. Passation Émeraude : `docs/EMERALD_HANDOFF_P21.md`.

## Principe
`p21-exec` n'accède jamais au profil de Quentin. Un fournisseur PowerShell 5.1, lancé sous l'identité du propriétaire (tâche planifiée non élevée), copie uniquement les ressources listées dans un catalogue que `p21-exec` ne peut pas modifier.

```
VM9501  aw-resource.mjs ──ssh/scp──> C:\P21Workspace\resources\requests\<id>.json   (p21-exec écrit)
                                     Provider.ps1 (propriétaire) : valide, copie, SHA-256
        <──scp── C:\P21Workspace\resources\staging\<id>\{result.json,payload.*}      (p21-exec lit)
                                     audit.log (JSON lines, append-only) / heartbeat.json
```

## Fichiers
- `scripts/aw-resource.mjs` : CLI `list`, `get <id> [--dest d] [--force]`, `put <id> <fichier>`, `status [requestId]`, `revoke-check <id>` ; `--json`, `--test`. Codes : 0 ok, 2 usage, 3 refusé, 4 inconnu, 5 délai, 6 intégrité, 7 transport. Journal local `data/resources-audit.log`.
- `scripts/lib/resource-path.mjs` : contrôle syntaxique des chemins, état et droits d'une entrée.
- `scripts/resources/Provider.ps1` : fournisseur (côté PC). `Install-Provider.ps1`, `Uninstall-Provider.ps1` : blocs opérateur. `Test-Provider.ps1`, `Test-Install.ps1`, `Setup-TestFixtures.ps1` : tests et données factices. `catalog.example.json`, `catalog.acceptance.json` : modèles. `acceptance.sh` : test d'acceptation (VM9501).
- `profiles/professional.example.json` : PC professionnel, **désactivé**, soumis aux politiques applicables, aucune installation sans autorisation adaptée.
- Tests : `test/aw-resource.test.mjs`, `test/fixtures/resource-path-vectors.json` (vecteurs partagés Node/PowerShell), `test/e2e/resource-e2e.mjs`.

## Catalogue (`C:\ProgramData\P21\resources\catalog.json`, propriété du propriétaire)
`{"version":1,"resources":[{id,type,host,root,path,maxBytes,expires?,revoked?,distro?,overwrite?,rights?}]}`
- `id` : `res.<slug>` ; `type` : `file` | `dir-tar` ; `host` : `windows` | `wsl-personal` (`distro` obligatoire).
- `path` doit être sous `root` ; chemins Windows lettre de lecteur seulement (ni UNC, ni `\\?\`, ni `..`, ni noms réservés, ni flux `:`, ni noms courts `~1`) ; chemins WSL `/[A-Za-z0-9._/-]`, jamais sous `/mnt`, `/proc`, `/sys`, `/dev`.
- Droits : `read` par défaut. `write` et `exec` n'existent que par un objet explicite `{"target":"C:\\P21Workspace\\export\\<dossier>"}` (cible strictement sous `export`). `write` : fichier Windows seulement, source = fichier déposé par `put` dans la cible, refus si le fichier existe sans `overwrite:true`. `exec` : **non qualifié, toujours refusé** (`exec-not-implemented`) ; jamais listé comme droit.
- Révocation : `revoked:true` ou suppression de l'entrée ; expiration : `expires` (UTC ; date illisible = refus).
- Contrôles fournisseur : racine et chaque composant sans point de reparse (jonction/lien symbolique), chemin final réel identique (`GetFinalPathNameByHandle`), lien dur refusé, arbres parcourus sans suivre de lien, taille plafonnée pendant la copie, SHA-256 calculé pendant la copie. WSL : `realpath` identique au chemin (aucun lien dans la chaîne), sous la racine, pas de lien dur ni de lien/spécial dans un dossier, taille plafonnée.

## Tests exécutés (réels, données factices, aucun fichier personnel)
- `Test-Provider.ps1` sous `p21-exec` : 91 réussis, 0 échec (dont contrôles ACL agent et nom de distribution). `Test-Install.ps1` (contrôles d'ACL de l'installeur, propriétaire simulé) : 16 réussis. L'installation administrateur elle-même n'est PAS testée.
- `node --test test/aw-resource.test.mjs` : 16 réussis, 0 échec ; `test/aw-project-resolve.test.mjs` : 1 réussi.
- `test/e2e/resource-e2e.mjs` (VM9501 vers `pc-principal`, fournisseur en mode test sous `p21-exec`) : 43 réussis, 0 échec (récupération avec SHA-256 égal, ID non catalogué, hors racine, jonction, lien dur, taille, révocation à chaud, expiration, write sans cible, exec, WSL dédiée `p21-ubuntu` : fichier, dossier, lien symbolique, lien dur, journaux, purge).
- `npm test` (`test/*.test.js`) dans ce worktree sans `node_modules` : 21 échecs `Cannot find package 'better-sqlite3'` (environnement, sans rapport) ; NOT MEASURED avec dépendances.
- Limites : liens symboliques Windows non testables (création refusée à `p21-exec`, même contrôle `ReparsePoint` que les jonctions) ; WSL personnelle jamais touchée (la dédiée simule le rôle en test) ; tâche planifiée jamais testée.

## Bloc opérateur : `scripts/resources/Install-Provider.ps1` (PowerShell administrateur, compte de Quentin, une fois)
Autonome. Étapes : copie de `Provider.ps1` vers un dossier temporaire créé avec ACL SYSTEM+Administrateurs seulement, **puis** contrôle du SHA-256 de cette copie contre `-ExpectedSha256` (le dossier `C:\P21Workspace\resources-stage`, inscriptible par `p21-exec`, n'est lu qu'une fois : pas de TOCTOU) ; sauvegarde de l'existant dans `C:\ProgramData\P21\backup\<horodatage>` (code, catalogue, ACL, tâche) ; création des dossiers avec ACL explicites (héritage coupé, propriétaire Administrateurs) ; catalogue **vide** créé s'il n'existe pas (jamais copié depuis le dépôt) ; refus `Delete` non hérité pour `p21-exec` sur `C:\P21Workspace` (sinon renommage possible de la racine, car Utilisateurs authentifiés peut créer sous `C:\`) ; **vérification de chaque ACL, STOP au moindre écart** (SID non prévu, règle de refus, droit d'écriture de `p21-exec`, point de reparse, propriétaire inattendu, héritage non coupé) ; tâche planifiée `LogonType Interactive`, `RunLevel Limited`, identité de Quentin, vérifiée ; contrôle du battement (identité = Quentin, `elevated=false`, mode prod).
```powershell
# Console administrateur de Quentin (si l'élévation UAC utilise un autre compte : -OwnerAccount "PC\quentin")
Set-Location C:\P21Workspace\resources-stage
Get-Content .\Install-Provider.ps1 | Out-Null   # relire d'abord Install-Provider.ps1 et Provider.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Provider.ps1 -ExpectedSha256 <SHA-256 de Provider.ps1 donné par le coordinateur>
# Contrôle ultérieur sans rien modifier :
powershell -NoProfile -ExecutionPolicy Bypass -File .\Install-Provider.ps1 -ExpectedSha256 <idem> -VerifyOnly
```
**Contrat READ_CONTROL (défaut démontré lors de l'acceptation du 2026-12-01).** Le fournisseur tourne sous le jeton **non élevé** de Quentin. `C:\ProgramData\P21` appartient aux Administrateurs et son ACL est protégée : sans droit `READ_CONTROL`, `Get-Acl` y échoue, le contrôle `Get-AgentWriteRisk` échoue fermé et toute lecture est refusée (`catalog-writable-by-agent`, motif sans chemin). Prérequis des installations futures : `C:\ProgramData\P21` porte une ACE `Allow` pour le propriétaire (Quentin) avec `ReadPermissions`, **non héritée** (ce dossier seulement) ; commande administrateur : `icacls C:\ProgramData\P21 /grant "<PC>\Quentin:(RC)"`. `Install-Provider.ps1` le VÉRIFIE (installation et `-VerifyOnly`, STOP avec la commande exacte) sans jamais l'appliquer, comme le reste de ce dossier ; `Test-Install.ps1` couvre absent / présent / compatible avec le contrôle `locked`. Aucun droit de `p21-exec` n'est modifié. Le fournisseur actif n'a pas été réinstallé (`Provider.ps1` inchangé, SHA-256 `086a04a4…48c9`) : la correction a été appliquée à la main et vérifiée (avant : accès refusé ; après : `Get-Acl` réussit sans élévation).

Le SHA-256 de `Install-Provider.ps1` lui-même est communiqué hors dépôt par le coordinateur ; le comparer avant exécution (`Get-FileHash`). ACL cibles : `C:\ProgramData\P21\resources` (SYSTEM, Administrateurs, Quentin : contrôle total ; `p21-exec` : lecture/exécution) ; `C:\P21Workspace\resources` (idem) ; `...\requests` (`p21-exec` : lecture, création de fichiers, suppression d'enfants ; ni sous-dossier, ni suppression/renommage du dossier, ni changement de droits : testé sous `p21-exec`) ; `...\staging` hérite (lecture seule pour `p21-exec`).

Le fournisseur applique en mode prod, à chaque requête, un contrôle de fail-closed : refus (`catalog-writable-by-agent`, `root-writable-by-agent`) si le catalogue ou la racine d'une ressource Windows (ou un de leurs parents) est modifiable par `p21-exec`, Tout le monde, Utilisateurs authentifiés, Utilisateurs ou Réseau.

**Racines personnelles : piège constaté.** `C:\` donne *Modify* aux Utilisateurs authentifiés sur tout sous-dossier créé directement dessous (FAIT, `icacls C:\`). Un dossier `C:\P21Personal` créé sans précaution est donc modifiable par `p21-exec` et sera refusé par le fournisseur. Créer la racine ainsi (Quentin, console non élevée suffit) :
```powershell
$d='C:\P21Personal\share'; New-Item -ItemType Directory $d -Force | Out-Null
icacls C:\P21Personal /inheritance:r /grant:r "${env:USERNAME}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
```
Un dossier sous `C:\Users\<Quentin>` convient aussi (profil fermé à `p21-exec`).

## Acceptation (Quentin crée les ressources lui-même ; aucune donnée sensible)
1. Windows : `[IO.File]::WriteAllText('C:\P21Personal\share\p21-acceptance.txt',"P21-ACCEPTANCE-1`n",(New-Object Text.UTF8Encoding($false)))` et idem pour `p21-acceptance-revoke.txt`.
2. Ubuntu personnelle : `mkdir -p ~/p21-share && printf 'P21-ACCEPTANCE-1\n' > ~/p21-share/p21-acceptance.txt` ; relever `realpath ~/p21-share` et `wsl -l -q` (nom exact de la distribution).
3. Copier `scripts/resources/catalog.acceptance.json` vers `C:\ProgramData\P21\resources\catalog.json` en remplaçant `<NOM-DE-LA-DISTRIBUTION-PERSONNELLE>` et `<UTILISATEUR-WSL>` (chemins WSL canoniques, sans lien).
4. Sur VM9501 : `scripts/resources/acceptance.sh` (enchaîne status, list, get Windows avec SHA-256 comparé à l'annonce du fournisseur et au contenu attendu, get WSL, ID hors catalogue, identifiant de type chemin, chemin hors racine, puis demande la révocation de `res.accept-revoke` ; `--no-wait` puis `--phase2` pour reprendre). Si le fournisseur n'est pas actif : code 2 et message explicite.
Le fournisseur appelle `wsl.exe -d <distro du catalogue> --exec /bin/sh -s` **sous l'identité de Quentin** ; seule la distribution nommée dans l'entrée est atteinte, seul le chemin de l'entrée est lu. Les exécutions de commandes personnelles (`exec`) restent **non qualifiées** : toujours refusées (`exec-not-implemented` ou `right-not-granted`), absentes de `list`, aucun client ne les émet ; ne pas les considérer comme disponibles.

## Retour arrière
`scripts/resources/Uninstall-Provider.ps1` (administrateur) : désactive et supprime la tâche, sauvegarde catalogue/code/audit (`...\backup\uninstall-<horodatage>`), supprime `C:\ProgramData\P21\resources` et `C:\P21Workspace\resources` (`rmdir /s /q`, sans suivre de lien), retire le seul refus `Delete` de `p21-exec` sur `C:\P21Workspace` ; `-RestoreFrom <sauvegarde d'installation>` restaure l'ancien code et l'ancienne tâche. Côté code : supprimer les fichiers listés (aucun commit, aucune dépendance).

**Rollback de la correction READ_CONTROL (séparé du retour arrière du fournisseur).** `Uninstall-Provider.ps1` ne touche pas l'ACL de `C:\ProgramData\P21` : l'ACE `(RC)` de Quentin est conservée par défaut (lecture des permissions seulement, sans effet de sécurité, utile à toute réinstallation). Pour la retirer, en administrateur : `icacls C:\ProgramData\P21 /remove:g "<PC>\Quentin"` ; le fournisseur, s'il est encore actif, refuse alors tout accès (échec fermé) jusqu'à rétablissement, et `Install-Provider.ps1` s'arrête avec la commande de réapplication.

## Risques résiduels
- Démontré en exploitation (2026-12-01) : installation, tâche planifiée, `wsl.exe` sous l'identité de Quentin, distribution personnelle (lecture). Reste non démontré : voir `docs/FIX01_BILAN_FINAL.md` § À qualifier.
- Fenêtre de clignotement possible de `powershell.exe` chaque minute (`-WindowStyle Hidden` n'évite pas tout flash).
- Le fournisseur ne fonctionne que session du propriétaire ouverte ; latence jusqu'à 60 s (pas de déclencheur sur fichier).
- Le contrôle des liens est une vérification avant copie ; une racine modifiable par `p21-exec` ouvre une fenêtre de course. Racines non modifiables par `p21-exec` exigées.
- Le script que la tâche exécute tourne avec les droits de Quentin : son intégrité repose sur l'ACL du dossier `C:\ProgramData\P21\resources`.
- `write` écrit dans le profil du propriétaire : à n'accorder qu'à un fichier précis, avec `overwrite` explicite.
