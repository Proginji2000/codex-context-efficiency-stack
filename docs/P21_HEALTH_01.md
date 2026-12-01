# P21-HEALTH-01 — contrôle de santé global sans appel IA

Date : 2026-12-01 (≈ 19:45–20:00 UTC). Exécutant : Claude Code (VM9501), session de maintenance.
Périmètre : lectures seules. Aucun modèle, embedding, job, redémarrage, écriture mémoire ni requalification.

STATUS : PARTIAL (aucun FAIL ; un point PARTIAL à surveiller, plusieurs NOT MEASURED assumés).

## Bilan par composant

| Composant | Statut | Nature | Preuve | Limites |
|---|---|---|---|---|
| Agent Workspace (systemd) | PASS | réel | `active` depuis 2026-11-30 17:59 UTC, PID 4156588, NRestarts=0 | — |
| API locale 127.0.0.1:8787 | PASS | réel | `/api/health` 200 : claude 2.1.311, codex-cli 0.167.0 présents | sonde de présence, pas un test métier |
| SQLite `workspace.db` | PASS | réel, lecture `mode=ro` | `quick_check=ok`, `foreign_key_check` vide | pas de sauvegarde cohérente refaite (non nécessaire) |
| Supermemory — état local | PASS | réel | `writes_enabled=0`, `memories` : 118 (tous rattachés à un projet), outbox : 124 en file, 93 livrées, 31 en attente (0 tentative, 0 erreur), `failed=0`, `stale_remote=0`, `fallback=0` | les 31 en attente datent du 2026-11-29 16:53 : cohérent avec les écritures distantes coupées |
| Supermemory — lecture distante / recherche | NOT MEASURED | — | — | le rappel hybride passe par SSH `aw-memory-read` et peut solliciter un index/embedding distant : non exécuté. À confirmer au prochain usage autorisé |
| Écritures Supermemory | PASS | réel | `AW_MEMORY_REMOTE_WRITES=0` (environnement du service) et `writes_enabled=0` (base) ; inchangés | — |
| Mémoire automatique | PASS | réel | extraction et rappel actifs, observation et promotion globale inactives | — |
| MCP (aw-engine, aw-memory, aw-memory-v18) | PASS | réel | 3 serveurs stdio déclarés ; outils `engine_*` chargés et appelables en cette session ; `engine_status`, `engine_runtime_status`, `engine_supervise` répondent | liste des outils mémoire non rappelée (évite le chemin distant) |
| Moteur / routage | PASS | réel | 11 agents activés, 0 en cours, aucun cooldown, 0 lancement incertain, dispatcher actif (bail valide), bail `runs` détenu | — |
| Jobs / files | PASS | réel | 176 runs terminés, 3 annulés, 5 échoués (historique, aucun actif, `draining=false`) | 2 missions canary anciennes (2026-11-15) restent `blocked` : historique, sans effet |
| Quotas et continuité | PARTIAL | preuve antérieure | tâche annulée du 2026-11-30 : Codex ≥ 80 %, réinitialisation 2026-12-03T19:13Z ; Claude admis ; `quotaPolicy` 40/60/80 par défaut | aucune mesure active (interdite) ; `availability` vide = quota non sondé ; pas de nouvelle simulation |
| Isolation concurrente / modèles réels | NOT MEASURED | — | — | à confirmer au prochain usage métier |
| Broker GitHub | PASS | réel | `whoami` : `authenticated=yes` ; `repo-view` OK sur les dépôts privés `agent-workspace`, `p21-trello-sync`, `codex-context-efficiency-stack` ; `issue-view`, `pr-list` OK | écritures hors périmètre de la sonde |
| SSH pc-principal | PASS | réel | `p21-exec` sur DESKTOP-D972RME ; `wsl.exe -d p21-ubuntu uptime` répond (la distribution a démarré à cet appel : uptime 0 min) | espace disque Windows : sortie non exploitable (0) → NOT MEASURED |
| ResourceProvider / FIX01 | NOT MEASURED | — | aucune nouvelle preuve relue dans ce lot | pas de nouvelle acceptation, comme demandé |
| Trello | PASS | réel | carte HEALTH-01 en « Attente de retour » ; 4 autres cartes lues, cohérentes avec leurs états | chantiers d'automatisation non testés (service non déployé) |
| Ressources VM9501 | PARTIAL | réel | disque 44 Go libres (27 %), charge ≈ 0,2 ; **RAM disponible ≈ 100–120 Mo sur 3,9 Go, sans swap** (nombreuses sessions `claude.exe` ≈ 170–230 Mo chacune) | risque OOM si une session s'ajoute ; aucun OOM observé (journal erreurs 24 h inaccessible à ce compte) |
| Sauvegardes | NOT MEASURED | — | `data/snapshots` contient 26 instantanés par run (dernier 2026-11-30 22:13) ; ce ne sont pas des sauvegardes de la base ; scripts de sauvegarde FIX-03/04 présents | emplacement et fraîcheur d'une sauvegarde de base non vérifiés ; aucune sauvegarde créée ici |
| Publication `agent-workspace` | BLOCKED (connu) | preuve Trello | dépôt privé vide, push refusé par le secret gate (fixture historique) — décision opérateur attendue | hors périmètre de ce lot |
| Journal d'erreurs système | NOT MEASURED | — | `journalctl` : compte hors groupes `adm`/`systemd-journal` ; `systemctl --failed` : aucun service en échec | — |

## Défaut démontré et action proposée

- FAIT : mémoire disponible ≈ 100 Mo, swap nul, plusieurs sessions Claude résidentes.
- RECOMMANDATION (aucune action appliquée) : fermer les sessions inactives, ou ajouter du swap/RAM sur décision de l'opérateur (action root, hors de ce lot).

## Coût externe

Aucun appel Claude/Codex/LLM/embedding supplémentaire. Seul coût : le travail de cette session Claude (non nul, assumé par la mission).

## Script réutilisable

`scripts/p21-healthcheck.py` : lecture seule, sans modèle, timeouts courts, JSON concis. Mode hors-ligne par défaut ; `--net` ajoute l'API locale et `whoami` du broker. Aucun timer ni service créé.

Résultat observé avec `--net` : `overall=OK`, `resources=PARTIAL`, autres sondes `PASS`.

Fréquence proposée (après décision, non déployée) : une fois par jour en mode `--net`, avec alerte seulement sur changement de statut. Pas de sondage plus fréquent.

## Reste à confirmer au prochain usage métier

Rappel Supermemory réel, comportement des modèles, isolation concurrente, quotas actifs après la réinitialisation du 2026-12-03.
