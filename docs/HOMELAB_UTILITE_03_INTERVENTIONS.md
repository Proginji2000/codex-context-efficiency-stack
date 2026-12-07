# HOMELAB-UTILITE-03 — interventions (2026-12-07 soir)

Suite (accords S1, S2, M1, F1) : `HOMELAB_UTILITE_04.md`. Les sections E et F ci-dessous décrivent l’état antérieur.

Source : commentaire Trello « RETOUR OPÉRATEUR HL-UTIL-02 ». Les relevés ne sont pas relancés. Aucune VM arrêtée, aucune donnée supprimée, aucune écriture mémoire.

## Faits nouveaux

- Archive F02 et comparaison : PASS. Les deux sauvegardes VM202 sont identiques.
- Les worktrees sortaient `INCONNU` parce qu'ils sont **orphelins** : leur pointeur vise `C:/Dev/polymarket-crypto-lab`, absent. Vérifié sur les 4 worktrees de `C:\Dev` ; même cause probable (HYPOTHÈSE) pour ceux de `.codex`. HEAD et index sont perdus. Aucune copie du dépôt principal trouvée dans les emplacements consultés (profondeur limitée).
- Les `target` de 3 worktrees `C:\Dev` pèsent 47,24 Gio sur 47,77. `Cargo.toml`, `Cargo.lock`, `.rustc_info.json` présents ; aucun fichier de type données.
- Mémoire : 249 entrées en attente au 07/12 au soir, **aucune présente à distance** sous son identifiant. Témoin positif : 12 entrées livrées sur 12 retrouvées. Sauvegarde SQLite intègre créée.

## A. Proxmox (`operator/HOMELAB_UTILITE_03_PVE.sh`, root)

| Étape | Commande | Retour | Condition |
|---|---|---|---|
| A1 | `etat` | — | aucune |
| A2 | `empreintes` (SHA256SUMS + `zstd -t`) | — | aucune ; `zstd -t` ne prouve pas la restaurabilité |
| A3 | `hiberner 9510` | `reveiller 9510` | coup d'œil console conseillé |
| A4 | `hiberner 9520` | `reveiller 9520` | décision de Quentin ; voir ci-dessous |
| A5 | `arreter 9403` | `demarrer 9403` | Jellyfin non utilisé |
| A6 | `arreter 9101 --acces-distant-verifie` | `demarrer 9101` | accès distant alternatif réussi |

**Hibernation (RECOMMANDATION).** `qm suspend --todisk` libère la RAM et conserve la mémoire et le cgroup : la décision sur la reprise F02 n'est plus un préalable. Limites : jamais essayée sur ces VM ; l'horloge saute au réveil ; le stockage doit accueillir environ la RAM de la VM ; une tâche F02 sensible au temps peut échouer. En cas de doute, laisser la VM allumée.

## B. Copie hors hôte (`operator/HOMELAB_UTILITE_03_PC_COPIE.ps1`)

Copie l'archive F02 et une sauvegarde VM202 vers `E:\Sauvegarde\P21\…`, vérifie les SHA-256. Environ 27,7 Gio. Paramètre `-Hote` à adapter si `root@homelab` ne répond pas.

## C. Analyse PC ciblée (`operator/HOMELAB_UTILITE_03_PC_ANALYSE.ps1`)

Lecture seule, compte propriétaire non élevé. Pour chaque worktree orphelin : fichiers dont le contenu n'existe dans aucun dépôt de référence. Pour les visualisations : dossiers de build et fichiers de données qu'ils contiennent.

## D. Suppressions — SOUMISES À VALIDATION

| Lot | Cible | Gain logique | Réversibilité | Commande |
|---|---|---|---|---|
| S1 | `target` de 3 worktrees `C:\Dev` | 47,24 Gio | reconstruction par compilation | `…NETTOYAGE.ps1 -Lot DevTargets` |
| S2 | DXCache de plus de 30 jours | 64,97 Gio | reconstruit à l'usage | `…NETTOYAGE.ps1 -Lot DXCache` |
| S3 | Une des deux sauvegardes VM202 (`/var/lib/vz/dump`) | 27,59 Gio sur la racine hôte | **aucune** | pas de script ; après copie B vérifiée |

Sans `-Apply`, les scripts simulent. Avec `-Apply`, ils exigent la phrase `SUPPRIMER <lot>`. Total S1+S2 : 112,21 Gio.

**S3.** `backup-ssd` est dans `local-lvm`. Les deux exemplaires partagent probablement le même disque physique (HYPOTHÈSE) : ils ne protègent pas d'une panne de disque. La redondance utile est la copie B.

**Hors lots :** sources des worktrees, sessions Codex, groupes de visualisation référencés, VM Rustified R32/R33.

## E. Mémoire distante

Outil : dépôt `agent-workspace`, branche locale `p21/memory-resume-20261207` @ b51b8a3, `scripts/aw-memory-resume.mjs` (31 tests mémoire + 2 tests passerelle). La livraison manuelle fonctionne avec `writes_enabled=0` : le service n'est ni modifié ni redémarré.

1. `backup` (moins d'une heure avant la livraison).
2. `compare`.
3. `deliver --max 3 --confirm LIVRER-3`, puis contrôle.
4. Lots de 50 au plus. La première mémoire globale vérifie le correctif face à la passerelle déployée.

**Accord requis** : ce sont des écritures distantes. Le déploiement du correctif dans le service reste nécessaire avant de remettre `writes_enabled=1`.

## F. Supervision

`scripts/p21-storage-install.sh install` (cron quotidien, lecture seule). Non exécuté : accord requis.

## Vérifications

- Scripts PC d'analyse et de nettoyage : PowerShell 5.1, données factices, chemins substitués ; confirmation remplacée pour l'essai de suppression ; refus sans terminal vérifié ; refus d'élévation non essayé.
- Script PVE : syntaxe, refus, une hibernation avec `qm` simulé. **Jamais exécuté sur l'hôte.**
- Script de copie : relu, **jamais exécuté**.
- Relecture par le coordinateur ; pas de revue indépendante du moteur.
