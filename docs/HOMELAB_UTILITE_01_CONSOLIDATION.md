# HOMELAB-UTILITE-01 — consolidation du 2026-12-07

> **Mise à jour du 07/12 soir :** voir `HOMELAB_UTILITE_03_INTERVENTIONS.md` pour les résultats HL-UTIL-02 et les interventions à jour.

Ce document **remplace les lots** de `HOMELAB_UTILITE_01.md` §6. Sources : relevés opérateur PC et Proxmox du 07/12 (commentaires de la carte Trello 05zP2pUJ), diagnostic moteur, mesures VM9501. Aucun arrêt, désactivation ni suppression n'a été exécuté.

## 1. Mémoire distante (Supermemory)

**Cause (FAIT).** `memory_settings.writes_enabled=0` : le worker ne prend aucune ligne. Ce n'est pas une panne observée. La date et l'auteur du réglage sont inconnus. `AW_MEMORY_REMOTE_WRITES=0` n'initialise que le réglage absent.

**État à 19:29 UTC.** 339 lignes, 246 en attente (240 projet, 6 globales, toutes `upsert`), 93 livrées, 0 échec, 246 identifiants distincts, aucun bail. Dernière livraison : 29/11. La file grossit à chaque mémoire enregistrée.

**Défaut P1 (FAIT dans le code).** Une mémoire globale partait avec `projectId: null`, que la passerelle SSH refuse. La file se serait bloquée au `seq=165`. Correctif : branche locale `p21/memory-resume-20261207` @ 9a2490c du dépôt `agent-workspace` ; 17 tests mémoire sur 17 passent. **Non publié, non fusionné, non déployé.** La version réellement exécutée par le service et la passerelle de VM9502 ne sont pas vérifiées.

### Reprise sans perte ni duplication (autorisation requise)

1. Déployer le correctif et redémarrer le service (action root, hors de ce lot). Garder `writes_enabled=0`.
2. Sauvegarder la base par l'API SQLite Backup (source `mode=ro`), fichier en mode 600. Vérifier `PRAGMA integrity_check`, compteurs et bornes `seq`.
3. Comparer en lecture l'inventaire distant aux identifiants et empreintes en attente. Rapprocher chaque correspondance.
4. Qualifier en isolé le rejeu d'un même identifiant (mise à jour sans doublon) dans les deux périmètres.
5. Pilote : un seul worker, `drainOutbox({max:3})`, worker automatique suspendu. Vérifier trois acquittements et trois documents uniques.
6. Poursuivre par lots bornés. Vérifier la première mémoire globale.

**STOP** au premier échec, doublon, écart d'empreinte ou acquittement ambigu : revenir à `writes_enabled=0`, noter le dernier `seq`. Ne pas restaurer la base sans autorisation.

## 2. VM9510 et VM9520

| VM | Prérequis d'arrêt | État | Gain RAM (RSS mesuré) |
|---|---|---|---|
| 9510 | Aucune dépendance démontrée ; qualification C37-A jamais exécutée (ISO non produite) ; snapshot présent | **Réunis pour un arrêt réversible**, après un coup d'œil console (intérieur non mesuré, agent muet) | ~1,08 Gio |
| 9520 | a) preuves F02 de l'hôte archivées et vérifiées ; b) contrôle console des preuves restées dans la VM ; c) décision sur la reprise F02 (le cgroup est perdu à l'arrêt) | **Non réunis** | ~2,02 Gio |

**Preuves F02.** Elles sont sous `/var/tmp`, purgé après 30 jours (`q /var/tmp 1777 root root 30d`). Elles datent du 28/11 : agir avant la fin décembre. L'hôte est injoignable depuis VM9501 : l'archivage **n'est pas fait**. Bloc : `operator/HOMELAB_UTILITE_02_PVE_ARCHIVE.sh` (copie vers `/root`, SHA-256 à la source et sur la copie, aucune source modifiée). La copie reste sur le même disque que l'hôte : une seconde copie hors hôte est recommandée.

## 3. VM9101 et VM9403 — arrêt temporaire préparé

**FAIT.** Les alias SSH du PC passent par Proxmox (`ProxyJump`). Aucun alias fourni ne vise VM9101. Aucune connexion SSH acceptée sur VM9101 dans les 30 jours consultés. Aucune route ni exit node annoncés. `onboot=0` sur toutes les VM : rien à modifier pour le démarrage.

**HYPOTHÈSE.** Vu depuis VM9501, les seuls pairs Tailscale sont le PC et `svc-access-01`. VM9101 peut donc être le seul point d'entrée d'administration depuis l'extérieur.

### Test d'accès distant (avant tout arrêt, VM9101 allumée)

Appareil hors du réseau domestique (données mobiles, Wi-Fi coupé) :

1. Ouvrir la session Claude Remote Control de P21 et obtenir une réponse.
2. Noter chaque accès distant réellement utilisé : SSH, interface Proxmox, tableau de bord, PC.
3. Pour chacun, noter s'il passe par `svc-access-01`.
4. Si l'administration à distance de Proxmox est utile : établir et réussir un autre chemin avant l'arrêt.

Résultat attendu : « aucun accès utile ne dépend de VM9101 ». Sinon : conserver VM9101.

### Commandes (non exécutées, accord requis ; root, pve-homelab)

```bash
qm shutdown 9403 --timeout 180   # retour : qm start 9403
qm shutdown 9101 --timeout 180   # retour : qm start 9101  (depuis le réseau local)
```

Pas de `--forceStop`. Si une VM ne s'arrête pas, la laisser et le signaler. VM9403 : vérifier d'abord que Jellyfin ne sert à personne ; sa préparation (montage SMB) reste ouverte sur la carte P11.

Gains RAM potentiels (RSS) : 9101 ~1,92 Gio ; 9403 ~1,92 Gio ; les quatre VM ensemble ~6,94 Gio. Non mesurés après arrêt. Aucun gain disque.

## 4. Candidats Windows (269,59 Gio, taille logique, pas un gain garanti)

| Priorité | Candidat | Gio | Condition avant retrait |
|---|---|---|---|
| 1 | `%LOCALAPPDATA%\NVIDIA\DXCache` | 73,28 | Applications GPU fermées. Reconstruit à l'usage ; premiers lancements plus lents |
| 2 | `.codex\visualizations` | 47,92 | Analyse des artefacts et références de sessions. Ce n'est pas un cache prouvé |
| 3 | `.codex\worktrees` | 44,02 | Par worktree : propre, commits publiés, non suivis et ignorés inventoriés |
| 3 | `C:\Dev\worktrees` (5,46 ; 21,26 ; 21,04 ; 0,01) | 47,77 | Idem |
| 4 | `RustifiedLab\work` anciennes builds et ISO alpha | 45,83 | Reproductibilité prouvée ; aucun lien avec R32/R33 |
| 5 | Hermes / Clipjar (build, cargo-home, téléchargements) | 10,77 | Outils et livrables préservés |

**Préservés, hors candidats :** `.codex\sessions` et `archived_sessions` ; VM Hyper-V `RUSTIFIED-R32-TEST` et `RUSTIFIED-R33-TEST`, leurs disques, checkpoints et dossiers (`r32-operator-…` 57,69 ; `r33-vm-…` 56,27) ; ISO source (8,44). Le lot B5 antérieur (retrait de la VM R3.3) est **retiré**.

Analyse suivante : `operator/HOMELAB_UTILITE_02_PC_ANALYSE.ps1`, compte propriétaire non élevé, lecture seule.

## 5. Sauvegardes Windows Proxmox (2 × 27,59 Gio)

`vzdump-qemu-202-2026_10_13-16_20_06.vma.zst` existe sous `/var/lib/vz/dump` et `/mnt/backup-ssd/dump`. Même nom et même taille ne prouvent pas l'identité. Comparaison SHA-256 : **non mesurée**, incluse dans le bloc Proxmox. Aucune suppression, même si les empreintes sont identiques : un second exemplaire sur un autre support est une protection, et aucun job de sauvegarde n'est défini.

## 6. Supervision du stockage

`scripts/p21-storage-check.py` (22 tests) : seuils de la politique, préflight, signal seulement sur changement d'état, sans réseau ni modèle. Voir `P21_STORAGE_CHECK.md`. **Non déployé.** Reste : collecteurs des mesures hôte et PC (sans eux, ces cibles restent `UNKNOWN`), minuterie, canal d'alerte.

## 7. Lots d'intervention

| Lot | Contenu | Réversible | Attend |
|---|---|---|---|
| I-1 | Bloc Proxmox : archive F02 + comparaison des sauvegardes | oui (ajout seul) | exécution par Quentin — **prioritaire** |
| I-2 | Bloc PC d'analyse | lecture seule | exécution par Quentin |
| I-3 | Arrêt VM9510 | oui | accord |
| I-4 | Test d'accès distant, puis arrêt VM9403 et VM9101 | oui | test puis accord |
| I-5 | Arrêt VM9520 | oui (cgroup perdu) | I-1, contrôle console, décision F02 |
| I-6 | Cache DXCache | non (reconstruit) | accord |
| I-7 | Visualisations, worktrees, builds | non | I-2 puis accord par élément |
| I-8 | Reprise mémoire (§1) | par étapes | accord et action root |
| I-9 | Déploiement de la supervision stockage | oui | accord |

## 8. Vérifications des deux blocs

- Proxmox (`sha256 7b7b9f2fa25cfc926919b516d1b8697d7e2e2cb3307ac3e853f9a41b03dc3449`) : relu par le coordinateur ; essais sur arborescence factice (nominal, mauvaise empreinte, sauvegardes différentes, refus hors root). **Jamais exécuté sur Proxmox.**
- PC (`sha256 aa7784c4857b2ec0606a1d02a1203ed677e78e32270a0714de712b34a45bbacd`) : essai sous PowerShell 5.1 sur données factices (verdicts CANDIDAT, CONSERVER, INCONNU conformes). Chemins du profil substitués pour l'essai. Refus d'élévation non essayé. Un processus Git actif sur le PC rend les verdicts INCONNU : fermer les IDE avant.
- Les verdicts du bloc PC s'appuient sur les métadonnées de l'index, sans hacher les contenus. `CANDIDAT` n'autorise aucun retrait.
