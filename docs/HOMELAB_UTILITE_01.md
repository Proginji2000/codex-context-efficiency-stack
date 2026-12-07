# HOMELAB-UTILITE-01 / P21-STORAGE-01 — bilan d'utilité et de stockage

> **Mise à jour du 07/12 soir :** les lots du §6 sont remplacés par `HOMELAB_UTILITE_01_CONSOLIDATION.md`. Ne pas exécuter le lot B5.

Date : 2026-12-07. Statut : **PARTIAL**. Lecture seule. Aucun arrêt, aucune désactivation, aucune suppression.
Suivi : https://trello.com/c/05zP2pUJ

## 1. Limites à lire avant la décision

- L'hyperviseur n'est pas accessible depuis VM9501 (10.92.0.1 : ports 22 et 8006 fermés). L'intérieur de VM9101, 9502, 9510 et 9520 n'a pas été relevé.
- La liste complète des VM/CT, leur RAM, leurs disques, leurs sauvegardes et leur usage sur 30 jours manquent. Le bloc `operator/HOMELAB_UTILITE_01_PVE_READONLY.sh` les relève.
- Le profil Windows de Quentin n'est pas lisible par `p21-exec`. Codex (97,17 Gio le 06/12) et WinRust (297,93 Gio le 06/12) ne sont pas actualisés. Le bloc `operator/HOMELAB_UTILITE_01_PC_READONLY.ps1` les relève.
- La roadmap `pc-secondaire-homelab` n'a pas été lue ni mise à jour : le broker refuse ce dépôt (code 4, non enregistré).
- Les recommandations marquées « provisoire » ne sont pas exécutables avant ces relevés.

## 2. Dépendances actuelles de P21

| Flux | Chemin constaté | Dépend de VM9101 ? | Classe |
|---|---|---|---|
| VM9501 → pc-principal / WSL / Thor | SSH direct vers l'adresse Tailscale du PC (100.97.164.109), relais DERP « par » | Non (FAIT : profil SSH sans ProxyJump) | AVÉRÉ : dépend de Tailscale sur VM9501 et sur le PC |
| VM9501 → VM9502 (mémoire) | SSH direct 10.92.0.20, port 22 ouvert | Non (même sous-réseau 10.92.0.0/24) | CONFIGURÉ. Écritures désactivées, dernière livraison 2026-11-29, 242 entrées en file. Lecture distante NOT MEASURED. SQLite local fait foi |
| Administration de VM9501 (compte `codex-admin`) | SSH entrant vu avec la source 10.92.0.1 (passerelle) | **Inconnu** | Le chemin en amont de la passerelle n'est pas visible d'ici. Le bloc hôte ne relève pas les règles NAT |
| Entrée Tailscale directe vers VM9501 | Bloquée : `ShieldsUp=true` sur VM9501 | Sans objet | FAIT |
| Sessions Claude à distance | `claude-remote.service` actif sur VM9501 | Non (HYPOTHÈSE : relais du fournisseur) | AVÉRÉ pour le service |
| Cockpit Agent Workspace | Écoute 127.0.0.1:8787, tunnel SSH vers VM9501 | **Inconnu** (selon le chemin SSH utilisé) | À confirmer avec les alias SSH du PC |
| Internet de VM9501 | Passerelle 10.92.0.1 | Non | FAIT |
| GitHub, Trello | Sortie directe de VM9501 | Non | AVÉRÉ |

Tailscale : trois nœuds visibles (`vm9501`, `desktop-d972rme`, `svc-access-01`). `svc-access-01` est en ligne, au repos, sans route de sous-réseau ni nœud de sortie visibles depuis VM9501. HYPOTHÈSE : `svc-access-01` est VM9101.

**Conclusion.** Aucun passage par VM9101 n'a été observé dans la configuration de VM9501 pour les flux vers le PC, WSL ou VM9502. Le chemin de bout en bout n'est pas démontré : la source 10.92.0.1 vue en SSH masque ce qui est en amont. Cela ne prouve pas que VM9101 est inutile : elle peut porter l'accès distant de Quentin ou un accès de secours. Il faut une alternative testée avant de toucher à un chemin d'administration.

## 3. Tableau décisionnel

« Gain RAM » = mémoire rendue à l'hôte. « Gain disque » = seulement après suppression autorisée. Un arrêt ne libère aucun disque.

| Composant | Catégorie | Usage observé et preuve | Recommandation | Gain RAM | Gain disque | Risque et retour |
|---|---|---|---|---|---|---|
| Hôte pve-homelab (31 Gio) | infra | Héberge les VM. 15 Gio disponibles au 01/12 | **CONSERVER** | — | — | Persistance pare-feu/NAT au reboot non qualifiée |
| VM9101 (la VM) | accès | `svc-access-01` en ligne (HYPOTHÈSE d'identité). Restauration locale qualifiée H5–H14 | **CONSERVER** | 0 | 0 | — |
| VM9101 — Tailscale | accès | Nœud en ligne, pas de trafic P21 observé vers lui | **CONSERVER** | 0 | 0 | Perte possible de l'accès distant |
| VM9101 — relais SSH | accès / secours | Qualifié historiquement. Clients actuels NOT MEASURED | **CONSERVER** jusqu'à relevé des connexions 30 jours et alternative testée | 0 | 0 | Perte d'un chemin d'administration |
| VM9101 — dashboard V0 | service | Aucune dépendance P21 trouvée. Usage réel NOT MEASURED | **DÉSACTIVER le service** (réversible), provisoire : unité distincte à identifier | NOT MEASURED | 0 | Retour : état initial relevé avant action |
| VM9501 (8192 Mio) | production | Moteur, Claude Remote, sync Trello actifs. 5,2 Gio disponibles au relevé | **CONSERVER** | 0 | voir § 5 | — |
| VM9502 (Supermemory, RTX 3070) | production / service | Joignable en SSH. Écritures distantes coupées, rappel distant non mesuré | **CONSERVER**. Réexaminer avec l'usage 30 jours | 0 | 0 | Arrêt = perte du rappel sémantique |
| VM9510 (active au 06/12) | laboratoire | Cible P21-C37-A. Documents locaux (21/11) : ISO non produite, aucune exécution. Le paquet est sur VM9501 | **ARRÊTER** + `onboot=0` (réversible), provisoire : vérifier que rien n'y tourne et qu'aucune preuve n'y existe seule | NOT MEASURED | 0 (suppression non proposée) | Retour : `qm start 9510` |
| VM9520 (active au 06/12) | laboratoire | F02 V6 non clos : r3.1 FAIL, r3.2 en échec multi-UID, correctif non validé. Sans réseau ni agent invité | **ARRÊTER** (réversible) **seulement après** les 3 conditions du § 4 | NOT MEASURED | 0 (suppression non proposée) | Un arrêt perd les processus, le cgroup et les fichiers volatils |
| VM201 runner Ubuntu (6144 Mio) | inutilisé à ce jour | Arrêtée, `onboot=0` depuis le 01/12. Aucun workflow `self-hosted` dans les dépôts locaux ni dans 3 dépôts lisibles de `C:\Dev` | **CONSERVER ARRÊTÉE**. Archivage puis suppression : à étudier plus tard | 0 (déjà rendu) | NOT MEASURED | Vérifier les workflows de `polymarket-crypto-lab` et des dépôts non locaux |
| VM202 runner Windows (8192 Mio) | inutilisé à ce jour | Idem | **CONSERVER ARRÊTÉE** | 0 (déjà rendu) | NOT MEASURED | Idem |
| VM9301 Minecraft | service futur | Préparée, suspendue | **CONSERVER** arrêtée, `onboot=0` (état à vérifier) | NOT MEASURED | 0 | Disque conservé |
| VM9401 VPN / qBittorrent | service futur | Préparée, tunnel non qualifié | **CONSERVER** arrêtée (état à vérifier) | NOT MEASURED | 0 | — |
| VM9402 DNS filtrant | service futur | Préparée, arrêtée au dernier relevé documentaire | **CONSERVER** arrêtée | 0 si déjà arrêtée | 0 | — |
| VM9403 Jellyfin | service futur (chantier ouvert) | P11 en attente de retour, montage SMB non réussi | **CONSERVER**. Arrêt possible entre deux sessions P11 | NOT MEASURED | 0 | Règles réseau J6/J9 non qualifiées au reboot hôte |
| Snapshots VM9501 `p21-cold-initial`, `p21-l6-qualified` | point de retour local (pas une sauvegarde indépendante) | LV 64 Gio, 57,67 % alloués (06/12) | **CONSERVER**. Revoir `p21-cold-initial` après une sauvegarde vérifiée | 0 | NOT MEASURED | Suppression irréversible |
| HP ProDesk | médias | Hors nettoyage | **HORS PÉRIMÈTRE** | — | — | — |

Les VM non citées dans les documents apparaîtront avec le relevé hôte. Elles restent « inconnues » : aucune action.

**Gain RAM déjà acquis** : runners arrêtés le 01/12 (14 336 Mio alloués ; mémoire disponible de l'hôte passée de 4,9 à 13 Gio). **Gain supplémentaire démontré par ce bilan : aucun à ce jour.** Les gains de VM9510/9520 dépendent de leur RAM résidente, non mesurée.

## 4. Conditions avant l'arrêt de VM9520

1. Vérifier à la console qu'aucune unité ni mission n'est active. Lister les preuves présentes uniquement dans la VM, les copier hors de la VM et vérifier chaque empreinte.
2. Copier hors de `/var/tmp` les preuves F02 restées sur l'hôte (`/var/tmp/f02-v6-r2`, `-r31`, `-r32`), puis vérifier leur SHA-256. SHA-256 déclaré pour l'export r3.2 : `b2e55259465bd8eab4ae2db5c4ada971029b08c5417c01d33bafaa03c5b487f9`.
3. Décider explicitement si F02 reste à reprendre et si le cgroup actuel doit être conservé. Le correctif ciblé exige un cgroup existant : après arrêt, la procédure r3.2 impose un STOP et une préparation neuve.

**Risque à vérifier (HYPOTHÈSE).** `/var/tmp` peut être purgé par `systemd-tmpfiles` selon la configuration de l'hôte. Les preuves datent du 28/11. Le bloc hôte affiche la règle active. La copie de preuves n'a pas été faite : cette mission n'écrit rien sur l'hôte hormis le rapport.

## 5. Stockage

### 5.1 Hôte (acquis du 06/12, non rejoué)

| Volume | Taille | Occupation | Commentaire |
|---|---:|---:|---|
| `nvme-vms` (thin) | 912,76 Gio | 27,28 % (~249 Gio), métadonnées 1,02 % | Aucune pression |
| `local-lvm` (SATA, thin) | 154,11 Gio | 34,31 %, métadonnées 2,16 % | Contient `backup-ssd` |
| Racine hôte | 73 Gio | 38 Gio (55 %) | — |
| `backup-ssd` | 125 Gio | 50 Gio (43 %) | Inclus dans `local-lvm` : ne pas additionner |

Pas de candidat hôte chiffré. La copie hors hôte reste différée (risque accepté).

### 5.2 PC principal (mesuré le 07/12, compte `p21-exec`)

| Volume | Total | Libre |
|---|---:|---:|
| C: | 1 861,9 Gio | **427,20 Gio** (297,51 le 06/12 : +129,69 Gio) |
| D: (SSD) | 1 863,0 Gio | 784,51 Gio |
| E: (Utilisateurs) | 1 862,89 Gio | 773,85 Gio |

La cause du gain de 129,69 Gio n'est pas établie par ce relevé.

| Zone | Taille | Candidat | Gain maximal | Classe et condition |
|---|---:|---|---:|---|
| `C:\RustifiedLab\work` (alpha1, alpha2, baseline, clean) | 30,02 Gio | 4 répertoires de build avec `install.wim` | 30,02 | À confirmer : reproductibilité depuis l'ISO source à vérifier |
| `C:\RustifiedLab\output` | 15,81 Gio | ISO alpha1 (7,83) et alpha2 (7,98) | 15,81 | À confirmer : versions dépassées par R3.x |
| `C:\RustifiedLab\r33-vm-…` | 56,27 Gio | `clone` (27,94) et `export` (28,30) | 0 maintenant | **Actif** : qualification R3.3 en attente. Passer par Hyper-V, jamais à la main sur les VHDX/AVHDX |
| `C:\RustifiedLab\source` | 8,44 Gio | ISO Windows source | 0 | Conserver |
| `C:\P21Workspace\hermes-build` | 13,98 Gio | `target` (7,12), `cargo-home` (1,61), `downloads` (1,03) | 9,76 | Reproductible si accès aux sources. `tools` (4,21) déposés pour le lot : conserver |
| `C:\P21Workspace\clipjar-build` | 1,01 Gio | `target`, `cargo-home` | 1,01 | Reproductible |
| WSL `p21-ubuntu` `ext4.vhdx` | 46,74 Gio | aucun | 0 | Actif. Pas de compactage dans cette mission |
| `C:\Dev\worktrees` | 47,77 Gio (11 refus) | 3 arbres d'octobre : 21,26 / 21,04 / 5,46 | 47,76 | **Bloqué** : état Git et commits non publiés NOT MEASURED |
| `C:\Dev\Archives` | 45,76 Gio (16 refus) | dont `polymarket-btc-arb-radar` 20,7 | 0 sur la capacité totale | Archives personnelles : déplacement vers D:/E: possible sur décision |
| NVIDIA sous `ProgramData` | 4,98 Gio | paquets et caches | NOT MEASURED | Détail dans le bloc PC |
| `C:\Dev` total visible | 128,54 Gio (389 refus) | — | — | 155,75 le 06/12 ; mesure partielle, non comparable |
| WinRust, Codex, Hyper-V, disques virtuels | — | — | NOT MEASURED | Bloc PC. L'usage interne de Docker et de WSL n'est pas relevé |
| `E:\Sauvegarde` | 11,98 Gio | aucun | 0 | Sauvegarde : conserver |

Les gains sont des tailles logiques. Ils ne tiennent pas compte des liens physiques ni de la compression.

### 5.3 VM9501 (mesuré le 07/12)

Racine : 18,50 Gio utilisés sur 60,95 ; 42,44 disponibles ; inodes 6 %. Aucune urgence. Détail : lot Codex `vm9501-storage` (job `4b875b2c`).

| Candidat | Gain maximal | Classe |
|---|---:|---|
| Cache npm (`~/.npm/_cacache`, `_prebuilds`) | 2,36 Gio | Reproductible |
| Caches uv, node-gyp, Codex, Claude, pip | ~0,36 Gio | Reproductible |
| `/tmp/claude-1001` | ≤ 1,34 Gio | À confirmer : contient des dépôts et des worktrees |
| `~/.codex/backups` (deux sauvegardes du 07/12) | ≤ 1,01 Gio | **Conserver** : retour arrière récent |
| CLI secondaires sous `/opt/codex-stack` (Codex 0.169.0, Claude 2.1.332) | ≤ 0,77 Gio | Conserver tant que P21-CLI-01 les désigne comme repli |
| Daemon Codex 0.167.0 | ≤ 0,43 Gio | À confirmer |
| `/tmp/follow-*`, `f04-*`, `thor_shots` | ≤ 0,38 Gio | À confirmer : preuves de chantiers |
| `node_modules` hors moteur | ≤ 0,37 Gio | Reproductible si lot clos |
| Journaux archivés | ≤ 0,08 Gio | Sans intérêt |
| Base moteur (348 Mio), dépôts, `~/backups`, `/var/backups` | 0 | **Critique** |

De nombreux dépôts ont des commits absents des références distantes connues localement (dont `agent-workspace`). Les références locales peuvent être anciennes. Aucun dépôt n'est candidat à la suppression.

`/var/backups` : 1,9 Gio le 06/12 ; non lisible en entier par ce compte.

## 6. Lots proposés (aucun n'est autorisé)

### Lot A — changements réversibles

| Id | Action | Préalable | Retour |
|---|---|---|---|
| A1 | Désactiver le service du dashboard V0 sur VM9101 | Unité identifiée ; Tailscale et SSH hors de cette unité ; `is-enabled` et `is-active` notés | Restaurer exactement ces deux états |
| A2 | `qm shutdown 9510` puis `qm set 9510 --onboot 0` | Relevé hôte ; console sans travail actif | `qm set 9510 --onboot <ancien>` ; `qm start 9510` |
| A3 | Même action sur VM9520 | Les 3 conditions du § 4 | Démarrage possible ; l'état volatil n'est pas restauré |

### Lot B — suppressions irréversibles, à autoriser une par une

| Id | Cible | Gain maximal | Préalable |
|---|---|---:|---|
| B1 | Caches reproductibles VM9501 | 2,72 Gio | Aucun job actif |
| B2 | `hermes-build\{target,cargo-home,downloads}` et `clipjar-build\{target,cargo-home}` | 10,77 Gio | Livrables et empreintes vérifiés |
| B3 | `RustifiedLab\work\{alpha1,alpha2,baseline,clean}-20261129-*` | 30,02 Gio | Reproductibilité démontrée |
| B4 | ISO alpha1 et alpha2 | 15,81 Gio | Accord : plus de comparaison avec ces versions |
| B5 | VM de test R3.3 (clone 27,94 et export 28,30 ; 0,03 d'autres fichiers) | 56,27 Gio | Verdict R3.x rendu. `Remove-VM` conserve les disques virtuels : leur retrait est un geste distinct |
| B6 | Worktrees `C:\Dev` d'octobre | 47,76 Gio | Pour chaque arbre : `HEAD` (même détaché) publié ou intégré sur le distant relu, aucun fichier modifié, fichiers ignorés inventoriés. Contrôle non couvert par le bloc PC |

B1 à B2 : 13,49 Gio à faible risque, sur deux machines. B3 à B6 : jusqu'à 149,86 Gio, sous conditions. Ce sont des tailles de fichiers : le gain réel par volume sera mesuré après chaque lot. Aucune suppression de VM, de volume Proxmox ou de snapshot n'est proposée.

## 7. Politique permanente

Voir [P21_STORAGE_POLICY.md](P21_STORAGE_POLICY.md).

## 8. Preuves et traçabilité

- Job moteur `4b875b2c-ddff-4580-ac9c-41f80f91cb9e` : `vm9501-storage` (codex-review, run `dfc7861c…`), `docs-deps` (codex-dev, run `e3ed4e06…`). Modèle configuré : gpt-6.2-sol.
- Mesures directes du coordinateur : réseau et Tailscale de VM9501, compteurs mémoire en lecture seule, PC principal (scripts temporaires sous `C:\P21Workspace`, supprimés).
- Acquis réutilisés : audits du 06/12 (carte Trello), arrêt des runners du 01/12 (carte P21-HEALTH-01).
- Revue indépendante `2e8387f9` (run `973f8174…`) de la première version des blocs : **FAIL** (activation de stockage, Git en administrateur, texte libre dans le rapport). Blocs réécrits ; B6 ne peut plus s'appuyer sur le bloc PC.
- Revues suivantes : `39924baf` FAIL, `f210982e` FAIL, `d518eaca` (run `8d61ec03…`) : **bloc hôte PASS**, bloc PC FAIL sur un point (argument SSH surnuméraire). Ce point est corrigé et vérifié par un test sous PowerShell 5.1, sans nouvelle revue.
- Blocs opérateur : syntaxe contrôlée (`bash -n`, analyseur PowerShell). **Aucun des deux blocs complets n'a été exécuté.**
