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

## Limites

- **FAIT.** Le lot couvre la documentation et les modèles TOML locaux. Le routage actif, l’abonnement et la planification restent à vérifier.
- **FAIT.** L’installateur global actuel ne copie pas `sol61-legacy-high.toml`.
  Les deux vérificateurs PowerShell attendent encore les anciens modèles pour Sol et Astra.
  Alignez ces scripts avant de qualifier le déploiement. [Installateur](../scripts/update-codex-global.ps1), [vérificateur global](../scripts/verify-stack.ps1), [vérificateur du profil isolé](../scripts/verify-staged-profile.ps1).
- **HYPOTHÈSE.** La disponibilité peut varier selon la version de la CLI et l’abonnement. Confirmez-la pour chaque agent avant migration.
- **NOT MEASURED.** Impact sur les quotas, la latence et la qualité des résultats.
