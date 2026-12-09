# P21 — Reprise depuis GitHub (point vérifié le 9 décembre 2026)

**STATUS : PARTIAL — le code publié est récupérable ; la totalité des états locaux n'est pas attestée sur GitHub.**

Ce registre a été créé directement sur GitHub à la demande du propriétaire : **aucune sauvegarde sur le PC principal** et aucune publication de secrets. Il décrit seulement ce qui a été réellement contrôlé sur les dépôts distants. Il ne prouve ni l'état actuel des disques, ni celui des services de VM9501.

## 1. Références de reprise sur GitHub

Les trois dépôts sont **privés**, accessibles avec le compte GitHub autorisé. Une branche de conservation `archive/recovery-2026-12-09` a été créée sur chacun, puis comparée à sa branche de référence : `identical`, zéro commit d'écart.

| Dépôt | Branche source au contrôle | Référence archivée | Commit exact |
| --- | --- | --- | --- |
| [Agent Workspace](https://github.com/Proginji2000/agent-workspace) | `p21/candidate-snapshot` | [archive](https://github.com/Proginji2000/agent-workspace/tree/archive/recovery-2026-12-09) | `731cc17442f93e4ad241c476d59bc71c96d94860` |
| [Codex Stack](https://github.com/Proginji2000/codex-context-efficiency-stack) | `main` | [archive](https://github.com/Proginji2000/codex-context-efficiency-stack/tree/archive/recovery-2026-12-09) | `b818bbc0ac1a3b4c70f6fbfbc1089aa8ce258caf` |
| [Homelab](https://github.com/Proginji2000/pc-secondaire-homelab) | `main` | [archive](https://github.com/Proginji2000/pc-secondaire-homelab/tree/archive/recovery-2026-12-09) | `46d162b66d356b2687594ebeeba5081ad07e1469` |

Ces branches protègent une **référence distante identifiée**. Elles ne constituent pas une copie de fichiers non commités ni de commits locaux non poussés. Ne pas déplacer ni supprimer ces références sans nouveau point de reprise.

## 2. État des composants et limites prouvées

### Agent Workspace

- Le `package.json` de la branche distante de référence annonce `1.9.2`, plus récente que l'ancienne V1.7 documentée. **Cela ne prouve pas l'égalité du code distant avec le checkout de production ou avec le commit local V1.7.**
- Le document [DEPLOY-V1.7.md](https://github.com/Proginji2000/agent-workspace/blob/archive/recovery-2026-12-09/DEPLOY-V1.7.md) et le script [deploy-v1.7-ssh.sh](https://github.com/Proginji2000/agent-workspace/blob/archive/recovery-2026-12-09/scripts/deploy-v1.7-ssh.sh) existent bien sur GitHub.
- **Manque historique vérifié :** le commit `30f33ecc2e42fb01a57fa3044c1b83ffbd09f347`, rapporté comme candidat V1.7 dans l'ancien worktree `agent-workspace-v17`, **n'est pas résolu par l'API GitHub dans ce dépôt** au 9 décembre 2026.
- Le script V1.7 exige cet objet Git localement et une version préalable `1.5.1` ; **ne pas l'exécuter sur un checkout 1.9.2 ou sur une machine reconstruite sans contrôler ses préconditions**.
- Des révisions postérieures existent sur GitHub. Aucune conclusion ne peut être tirée sur le déploiement effectivement actif, la base SQLite, ou les commits non publiés.

### Stack Claude / Codex

- Le dépôt distant contient les sources et la documentation P21 ; des mises à jour CLI et modèle ont été fusionnées jusqu'au point d'ancrage ci-dessus.
- Les documents de qualification anciens sont des **jalons historiques**, pas des preuves que la VM est toujours au même état. Vérifier la situation opérationnelle avant toute reprise.
- L'environnement de qualification antérieur utilisait des profils CLI distincts et une VM sur Homelab. Les fichiers d'authentification, jetons et clés privées ne doivent pas être versionnés.

### Homelab

- Le dépôt distant contient les runbooks, checkpoints et handoffs VM9501 accessibles à la personne autorisée.
- Proxmox, ses VM, leurs snapshots, les bases applicatives, les comptes système et les fichiers de configuration actifs **ne sont pas remplacés par ce dépôt**.
- Une réinitialisation du seul PC Windows n'implique pas l'effacement des disques de l'hôte Homelab ; ne pas supposer l'inverse lors d'une opération sur Proxmox.

## 3. Reconstitution du code après réinstallation de Windows

S'authentifier avec le compte GitHub habilité ; puis, dans le terminal d'un **nouvel environnement**, récupérer les références archivées :

```powershell
git clone --branch archive/recovery-2026-12-09 https://github.com/Proginji2000/codex-context-efficiency-stack.git
git clone --branch archive/recovery-2026-12-09 https://github.com/Proginji2000/agent-workspace.git
git clone --branch archive/recovery-2026-12-09 https://github.com/Proginji2000/pc-secondaire-homelab.git
```

Contrôler les versions récupérées, sans exécuter automatiquement un script de déploiement :

```powershell
git -C .\codex-context-efficiency-stack rev-parse HEAD
git -C .\agent-workspace rev-parse HEAD
git -C .\pc-secondaire-homelab rev-parse HEAD
```

Les résultats attendus sont les trois SHA complets du tableau ci-dessus. Pour les derniers développements, consulter séparément les branches source et l'historique des PR ; ne pas écraser la référence archivée.

## 4. Éléments non reconstructibles depuis ces archives GitHub

| Élément | Pourquoi la référence distante ne suffit pas |
| --- | --- |
| Code local non commité ou commits non poussés | GitHub ne reçoit pas les objets présents uniquement sur une machine. |
| Commit historique V1.7 `30f33ec...` | Objet Git absent de ce dépôt distant lors de la vérification ; il peut subsister uniquement sur VM9501. |
| Base de données SQLite / données de missions | Données d'exploitation, non attestées dans l'archive Git. |
| OAuth Claude / ChatGPT, identités SSH et secrets | Ne jamais publier les valeurs en clair ; réauthentification et récupération par les mécanismes officiels. |
| Configuration réelle de systemd, réseau, stockage, snapshots Proxmox | Les runbooks décrivent le déploiement, sans certifier l'état réel au moment de la restauration. |
| Autres projets et modifications sur le PC Windows | Hors de ce contrôle ciblé sur les trois dépôts P21. |

## 5. Conditions STOP avant une restauration ou un déploiement

- Ne jamais déclarer une sauvegarde **complète** sans avoir vérifié l'absence de changements locaux non publiés et la récupération des données de service.
- Ne pas réinitialiser l'hôte Homelab en supposant que les dépôts GitHub contiennent ses VM et bases.
- Ne pas publier de `.env`, tokens OAuth, clés SSH, authentifications CLI, dumps de variables d'environnement, bases de données privées ou journaux avec secrets.
- Ne pas utiliser `danger-full-access`, désactiver AppArmor ou contourner les frontières de sécurité pour effectuer la restauration.
- Ne pas exécuter le vieux script V1.7 sans contrôler le commit cible, la version de production et le rollback sur la VM réelle.

## 6. Actions de consolidation encore ouvertes

1. **V1.7 historique :** depuis VM9501, comparer `30f33ec...` avec la branche GitHub actuelle, vérifier les secrets et publier uniquement les objets/fichiers de code manquants si ce commit doit être conservé. Ne jamais fabriquer un commit équivalent à partir d'une simple description.
2. **Worktrees P21 :** inventorier les commits locaux non poussés et publier les changements non sensibles sur les dépôts privés concernés, sans suppression ni `force push`.
3. **Données et identités :** ne pas les confondre avec du code Git ; établir une stratégie de récupération sécurisée distincte si l'hôte Homelab lui-même devait être réinitialisé.

**VERIFICATION :** les trois références GitHub archivées ont été comparées à leurs branches source (`identical`). Aucun accès SSH, aucune inspection des disques et aucun test de restauration n'ont été réalisés dans cette opération.

## 7. Inventaire de l'ensemble des dépôts accessibles

Le 9 décembre 2026, 16 dépôts sont visibles via le compte GitHub lié. Une branche de récupération a été créée sur **15 dépôts** et son égalité avec la branche source a été vérifiée. Le seizième, `emerald-android`, est **public et archivé** : GitHub refuse la création d'une branche (403). Son `main` existe et le SHA a été relevé, sans désarchiver le dépôt.

| Dépôt | Branche source | SHA GitHub vérifié | État de la branche de récupération |
| --- | --- | --- | --- |
| [`pokemon-stock-radar`](https://github.com/Proginji2000/pokemon-stock-radar) | `main` | `3fd7c926d8bdb76524a397051ec5ffbdfd29c854` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/pokemon-stock-radar/tree/archive/recovery-2026-12-09) |
| [`melonDS-android-fastforward-audio`](https://github.com/Proginji2000/melonDS-android-fastforward-audio) | `thor-fastforward-audio` | `d20d269aa63c86a9d909289c50b0192aa75a0c7b` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/melonDS-android-fastforward-audio/tree/archive/recovery-2026-12-09) |
| [`melonDS-core-fastforward-audio`](https://github.com/Proginji2000/melonDS-core-fastforward-audio) | `thor-fastforward-audio-core` | `b7dccf0b3ed067039c2dff45baae418f806fc487` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/melonDS-core-fastforward-audio/tree/archive/recovery-2026-12-09) |
| [`the-last-of-us-part1-dlss5-neural-rendering`](https://github.com/Proginji2000/the-last-of-us-part1-dlss5-neural-rendering) | `main` | `5f76125e3597cc3fbb7352d1a25f6c1007fd792b` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/the-last-of-us-part1-dlss5-neural-rendering/tree/archive/recovery-2026-12-09) |
| [`codex-context-efficiency-stack`](https://github.com/Proginji2000/codex-context-efficiency-stack) | `main` | `b818bbc0ac1a3b4c70f6fbfbc1089aa8ce258caf` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/codex-context-efficiency-stack/tree/archive/recovery-2026-12-09) |
| [`polymarket-crypto-lab`](https://github.com/Proginji2000/polymarket-crypto-lab) | `main` | `7a01cea5fd1badc19df9c5e9ecb9d95e8f67a801` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/polymarket-crypto-lab/tree/archive/recovery-2026-12-09) |
| [`open-ros-research`](https://github.com/Proginji2000/open-ros-research) | `main` | `40aa285e5b257d7e248ebe928062226201f3dbcc` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/open-ros-research/tree/archive/recovery-2026-12-09) |
| [`pc-secondaire-homelab`](https://github.com/Proginji2000/pc-secondaire-homelab) | `main` | `46d162b66d356b2687594ebeeba5081ad07e1469` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/pc-secondaire-homelab/tree/archive/recovery-2026-12-09) |
| [`emerald-android`](https://github.com/Proginji2000/emerald-android) | `main` | `0a537aea17a860379a3109bc2a718404de8a02e5` | Non créée — dépôt archivé, `main` conservé |
| [`ayn-thor-wifi-fix`](https://github.com/Proginji2000/ayn-thor-wifi-fix) | `main` | `22268f1f4ed46729e48fc54a7ca6633b27c09a98` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/ayn-thor-wifi-fix/tree/archive/recovery-2026-12-09) |
| [`rustified-windows`](https://github.com/Proginji2000/rustified-windows) | `main` | `c3d81a8c97cd28c16026fa9924b429bdd187eaaa` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/rustified-windows/tree/archive/recovery-2026-12-09) |
| [`emerald-extended`](https://github.com/Proginji2000/emerald-extended) | `main` | `aba29f68ac42e9dc42661886e81903128de78f89` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/emerald-extended/tree/archive/recovery-2026-12-09) |
| [`Follow`](https://github.com/Proginji2000/Follow) | `main` | `961818b3b42bd946d3c20d9196d2b6d2f5665dfe` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/Follow/tree/archive/recovery-2026-12-09) |
| [`agent-workspace`](https://github.com/Proginji2000/agent-workspace) | `p21/candidate-snapshot` | `731cc17442f93e4ad241c476d59bc71c96d94860` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/agent-workspace/tree/archive/recovery-2026-12-09) |
| [`p21-trello-sync`](https://github.com/Proginji2000/p21-trello-sync) | `p21/initial` | `51c171a6f9a7e6b71523ef23e4bc68954519003e` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/p21-trello-sync/tree/archive/recovery-2026-12-09) |
| [`M2LOG-Memory`](https://github.com/Proginji2000/M2LOG-Memory) | `main` | `9288769aa3ca9b1e72b876e7c98f460c7320a9e1` | [`archive/recovery-2026-12-09`](https://github.com/Proginji2000/M2LOG-Memory/tree/archive/recovery-2026-12-09) |

**Précision chronologique :** la branche de récupération du dépôt Codex Stack a été créée **avant** l'ajout du présent registre. Son commit archivé reste `b818bbc0...` ; le registre est publié sur `main` par des commits ultérieurs. Le statut `ahead` lors d'une nouvelle comparaison est donc attendu et ne signifie pas une perte.

Cette opération n'a jamais eu accès aux répertoires locaux du PC ni aux disques de VM9501. Elle protège les références distantes, pas les états de travail non publiés.
