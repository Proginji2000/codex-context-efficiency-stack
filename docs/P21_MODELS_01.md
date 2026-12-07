# P21-MODELS-01 — Modernisation des modèles

## Routage avant et après

**FAIT.** Le brief P21-MODELS-01 fournit l’état de référence vérifié le 5 décembre 2026.
La colonne « Après » présente la cible par rôle. Le statut « configuré » désigne cette configuration déclarée.
Les rôles Claude conservent les versions 5.5 relevées pour Opus, Sonnet et Haiku.
Fable passe de 5.1 à 5.2 (`claude-fable-5-2`, exposé par la découverte du 5 décembre 2026), toujours en sélection manuelle ; 5.1 reste le retour arrière.

| Rôle | Avant (5 décembre 2026) | Après (cible) | Effort | Secours | Statut vérifié |
| --- | --- | --- | --- | --- | --- |
| `codex-quick` | `gpt-6-luna` | `gpt-6-luna` | `low` | — | configuré |
| `codex-dev` | `gpt-6.1-terra` | `gpt-6.2-sol` | `medium` | `codex-sol-legacy` sur décision explicite | configuré |
| `codex-sol` | `gpt-6.1-sol` | `gpt-6.2-sol` | `high` | `codex-sol-legacy` sur décision explicite | configuré |
| `codex-review` | `gpt-6.1-sol` | `gpt-6.2-sol` | `high` | `codex-sol-legacy` sur décision explicite | configuré |
| `codex-frontier` | `gpt-6-astra` (escalade) | `gpt-6.2-astra` (escalade) | `high` | Restauration du rôle | configuré |
| `codex-ui` | — | `gpt-6.1-terra` | `medium` | — | configuré |
| `codex-sol-legacy` | — | `gpt-6.1-sol` | `high` | Secours manuel | configuré |
| `claude-opus` | `claude-opus-5-5` | `claude-opus-5-5` | `high` | — | configuré |
| `claude-review` | `claude-opus-5-5` | `claude-opus-5-5` | `high` | — | configuré |
| `claude-sonnet` | `claude-sonnet-5-5` | `claude-sonnet-5-5` | `medium` | — | configuré |
| `claude-analyst` | `claude-sonnet-5-5` | `claude-sonnet-5-5` | `medium` | — | configuré |
| `claude-haiku` | `claude-haiku-5-5` | `claude-haiku-5-5` | `low` | — | configuré |
| `claude-fable` | `claude-fable-5-1` (manuel) | `claude-fable-5-2` (manuel) | `high` | `claude-fable-5-1` par restauration | configuré |

**FAIT.** Le modèle observé vaut `UNKNOWN` pour chaque rôle jusqu’au relevé du prochain vrai job.
Consignez séparément le modèle demandé et le modèle attesté par une trace d’exécution.
Conservez `UNKNOWN` si la trace ne confirme pas le modèle utilisé.

Les profils Codex locaux `sol-high` et `sol-xhigh` déclarent GPT-6.2 Sol.
Le profil `astra-high` déclare GPT-6.2 Astra. Le profil de secours manuel est `sol61-legacy-high`.
`codex-dev` garde la capacité de tier 2 (tâches courantes) avec le modèle Sol : le routage des tâches complexes reste sur `codex-sol`.
Le tableau décrit les rôles du moteur. Les TOML décrivent les profils Codex locaux.

## Revue régulière des sorties de modèles

**RÈGLE.** Le coordinateur effectue la revue chaque lundi à 9 h.
Émettez une alerte uniquement si un changement affecte un rôle, sa disponibilité ou son secours.
Conservez les seuils de quota à 40/60/95 %.
Toute migration exige une décision explicite. Interdisez les mises à jour automatiques aveugles et toute bascule vers une API payante.

1. Relevez les sorties et les retraits annoncés dans le catalogue du fournisseur.
2. Vérifiez la disponibilité effective dans la CLI avec `discovery`, puis confrontez le résultat à `models_cache` pour l’abonnement concerné.
3. Comparez les modèles disponibles à la correspondance entre rôles, modèles, efforts et secours.
4. Repérez les obsolescences et les retraits qui touchent un rôle actif ou un secours.
5. Soumettez la migration proposée au coordinateur, avec le motif et la preuve de disponibilité.

### Migration contrôlée

**RECOMMANDATION.** Migrez un agent à la fois pour permettre une restauration ciblée.

1. Sauvegardez la configuration active de l’agent, y compris le modèle, l’effort et le routage.
2. Appliquez la migration approuvée à cet agent.
3. Relevez le modèle demandé et le modèle observé lors du prochain vrai job de cet agent.
4. Attendez la confirmation du modèle observé avant de passer à l’agent suivant.

### Retour arrière

**STOP.** Suspendez la migration si le modèle est indisponible, si le job échoue ou si la trace révèle un autre modèle.

1. Activez le secours approuvé si le rôle doit reprendre immédiatement et si ce secours est disponible.
   Pour GPT-6.2 Sol, sélectionnez explicitement `codex-sol-legacy`. Son utilisation reste temporaire.
   Pour le profil Codex local, copiez `sol61-legacy-high.toml` dans le dossier des agents avant d’inscrire le bloc dédié. [Extrait de configuration](../templates/config.routing.snippet.toml).
2. Restaurez la sauvegarde de la configuration de l’agent concerné.
3. Vérifiez le modèle demandé et le modèle observé lors du prochain vrai job après restauration.
4. Retirez le secours temporaire après confirmation de la reprise.

## États réels au 5 décembre 2026 (v2)

| Élément | État | Preuve |
| --- | --- | --- |
| Registre vivant (`engine_agents`) | **FAIT.** Aligné sur le tableau « Après » ; `codex-dev` reste au tier 2. | `engine_supervise` : modèles et efforts relevés après la migration |
| Profils Codex locaux (`~/.codex/agents`) | **FAIT.** `sol-high`, `sol-xhigh` en `gpt-6.2-sol` ; `astra-high` en `gpt-6.2-astra` ; `sol61-legacy-high` ajouté. | Validation `tomllib` |
| Graine du moteur (`registry.js`) | **FAIT.** Candidat local `14d9aafe092636db04822f46640341c798e5d9ea` (parent `fdc9882` = HEAD vivant). **Publiée** sur une base distante propre : `agent-workspace` branche `p21/models-01-engine` @ `40c888398beac2fd4f9a6a267880f54cdcbc8495` (1 commit sur `p21/delegation-engine-contract` @ `7d05bf8`). Tests ciblés 47/47 sur cette base. Seul écart de contenu avec le candidat local : la fixture de test déjà neutralisée en amont. | `aw-gh push --dry-run` puis `push`, SHA relu par `repo-fetch` |
| Déploiement de la graine | **À FAIRE** par `operator/P21_MODELS_01_DEPLOY.sh` (v3 ; root ; `check` puis `apply`). Il ne s'exécute que si le HEAD vivant vaut exactement `fdc9882` (ou le candidat : vérification sans redéploiement), si `pre-restart-check` et `aw-quiescence` disent SAFE avant l'arrêt et à nouveau pendant l'arrêt, et restaure le code précédent (jamais la base) si une vérification échoue. Le registre vivant n'est pas modifié. | `check` réel : lecture seule |
| Scripts PowerShell | **FAIT.** `update-codex-global.ps1` copie et référence `sol61-legacy-high` ; `verify-stack.ps1` et `verify-staged-profile.ps1` attendent les modèles 6.2 ; `audit-project-inheritance.ps1` reconnaît 6.2. Testés sur pc-principal (PowerShell 7.6.10, compte `p21-exec`) dans un profil temporaire (`CODEX_HOME`) supprimé ensuite : analyse AST sans erreur ; installation `exit=0` ; modèles installés conformes ; `verify-stack` `exit=0` ; `verify-staged-profile` : toutes les vérifications de modèles et de profil `[OK]`, `exit=1` uniquement parce que la CLI `codex` est absente du PATH de `p21-exec` (logique antérieure, non modifiée). Profil réel Windows non modifié. | Sortie du test du 6 décembre 2026 |
| Modèle demandé / observé | **FAIT** pour `codex-dev` (run documentaire : demandé `gpt-6.2-sol`, journal de session Codex `gpt-6.2-sol`) ; `UNKNOWN` pour les autres rôles. | Journal de session Codex |

**RÈGLE.** « Demandé » vient de la configuration du moteur. « Observé » vient d'une trace d'exécution du fournisseur. Ne présentez jamais le premier comme le second.

## Limites

- **FAIT.** Le routage actif dépend du registre vivant ; la graine ne sert qu'aux nouvelles installations.
- **FAIT.** Les scripts PowerShell n'ont pas été appliqués au profil Windows réel ; l'application réelle se fait lors de la prochaine mise à jour du profil. `verify-staged-profile.ps1` exige la CLI `codex` dans le PATH.
- **FAIT.** Le dépôt privé `agent-workspace` n'est pas vide : il porte 4 branches `p21/*` (défaut `p21/candidate-snapshot`, historique réécrit à partir de `25f390c`, SHA différents de l'historique local). Le diagnostic « dépôt vide » du 5 décembre venait d'un test sur `main`, branche inexistante ; il est retiré. L'historique local ancien (fixture de test `6d07fd4`) n'est pas publié ; le contrôle de secrets n'a pas été contourné.
- **FAIT.** Le HEAD vivant reste l'historique local (`fdc9882` puis `14d9aaf`) ; il diffère de la base publiée par ses SHA et par une fixture de test.
- **HYPOTHÈSE.** La disponibilité peut varier selon la version de la CLI et l'abonnement. Confirmez-la pour chaque agent avant migration.
- **NOT MEASURED.** Impact sur les quotas, la latence et la qualité des résultats.
