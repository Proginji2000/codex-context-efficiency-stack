# Passation vers le projet Émeraude (2026-12-01)

Objet : ce que le projet Émeraude peut utiliser des capacités P21 acquises, et l'état des livrables Emerald existants. Sources : état persistant P21 FIX-01..04, dépôts locaux, `docs/FIX01_BILAN_FINAL.md`.

## 1. Capacités P21 utilisables
| Capacité | État | Usage Émeraude | Limite |
|---|---|---|---|
| Ressources personnelles Windows/WSL (FIX-01) | Validé en lecture | Récupérer des fichiers NON sensibles déclarés au catalogue (`node scripts/aw-resource.mjs list` / `get <id> --dest <dir>`), SHA-256 vérifié | Session de Quentin ouverte, latence jusqu'à 60 s ; ajout au catalogue par Quentin seul ; `write`/`exec` à qualifier ; ROM et sauvegardes : à ne pas transiter sans décision explicite |
| Broker GitHub V5 | Déployé 2026-11-30, lectures qualifiées | issues/PR/CI/fetch/dry-run sur `emerald-android` (fork inscrit) | Écritures réelles non qualifiées (`--dry-run` d'abord) ; aucune écriture vers le parent/upstream ; jamais `gh`/`git push` directs |
| FIX-03/04 (service, release `0da670f`) | Déployé | Routage de jobs entre Codex et Claude | Chevauchement d'écrivains FIX-04 : PARTIAL, à vérifier au premier besoin réel |
| pc-principal (Windows, GPU) / pc-wsl `p21-ubuntu` | Opérationnels | Build Android et recette (APK Dev FR déjà compilé en `p21-ubuntu`), Thor via ADB 5038 | Règles du CLAUDE.md : lecture seule Thor par défaut, bootloader déverrouillé |

## 2. Livrables Emerald existants (état local au 2026-12-01)
- `~/projects/emerald-android` : branche `integration/ee-20261129`, HEAD `df4068c` (outillage QA Thor, chemins portables). Remote `origin` = fork `Proginji2000/emerald-android`. Correctif de sauvegarde `f0fc148` (`CtrSave_ReclaimForeign`) ; build Dev APK documenté (`docs/AYN_THOR_DEV_BUILD.md`).
- `~/projects/emerald-extended` : branche `integration/ee-20261129`, HEAD `45d92e2` (atelier `ee` : new-map, validate, apply, build, render ; pilote `aube` ; matrice espèces 386 lignes).
- Worktrees : `emerald-android-wt/{a-compat,c-workshop,d-architecture}`, `emerald-extended-wt/{pkhex,workshop}`.
- **Non commités** dans `emerald-android-wt/c-workshop` (branche `work/ee-c-workshop-20261129`) : `docs/workshop/DATA_CONTRACTS.md` (modifié), `tools/workshop/ee_validate.py` (modifié), `docs/workshop/WORKFLOW.md`, `tools/workshop/examples/pilot_chapter.json`, `tools/workshop/tests/test_content.py` (nouveaux). Issus du job `e96f739c` (validator-v2) ; 72 tests du validateur exécutés OK par le coordinateur. À relire puis commiter par le coordinateur.
- Jobs repris sur Claude, ne pas resoumettre : `c327a726` cross-review PASS (1 P1 + 6 P2) et `e96f739c` validator-v2 PARTIAL côté agent. Preuves : `~/p21-evidence/emerald-resubmit-20261130/` (`result-cross-review.json`, `result-validator-v2-attempt{1,2}.json`, `SHA256SUMS`).
- État de reprise antérieur : `emerald-extended/docs/EMERALD_EXTENDED_STATUS_2026-11-29.md`.

## 3. Reste à faire côté Émeraude
1. Traiter le P1 et les 6 P2 de la cross-review (`result-cross-review.json`).
2. Relire et commiter les livrables non commités de `c-workshop`.
3. Recette physique sur Thor : `docs/operator/THOR_RECETTE_LOT.md` (jamais exécutée) ; EE-001/#8 reste une hypothèse (propriétaire étranger du `.sav`) tant que la recette n'a pas eu lieu, avec `debug.txt`.
4. Publication : par le coordinateur via le broker, après vérification ; `aw-gh-admin allow` seulement si un dépôt non enregistré est requis.
5. Si Émeraude a besoin d'un fichier personnel (hors ROM) : demander à Quentin son ajout au catalogue, puis `get`. Pour tout besoin d'écriture ou d'exécution : qualifier d'abord `put` (voir bilan, « À qualifier »).

## 4. Interdits et rappels
- Aucun secret ni donnée sensible via le canal de ressources ; Quentin garde seul la main sur le catalogue.
- Aucune modification moteur, broker, SQLite, F02 ou Supermemory depuis cette passation.
- Tâches déléguées à Codex : pas de GitHub ; le coordinateur publie.
