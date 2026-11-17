# Standard de rédaction technique (P1.7)

Référence compacte, chargée **à la demande** (aucune injection systématique).
Inspiration : ASD-STE100 (vocabulaire et phrases contrôlés) et S1000D
(modules de données structurés). Visée : ~80 % de rigueur, ~20 % de souplesse.
Aucune conformité officielle n'est revendiquée.

## Principes

1. Écrire en français, phrases courtes (≈ 20 mots maximum), voix active.
2. Un terme = un sens. Garder la même terminologie dans tout le document
   (ex. « worker », « lane », « brief » ; ne pas alterner avec des synonymes).
3. Une étape de procédure = une action principale, à l'impératif.
4. Placer conditions et avertissements **avant** l'action concernée.
5. Distinguer **FAIT** (preuve citée), **HYPOTHÈSE** (incertitude) et
   **RECOMMANDATION** (avec motif).
6. Rapporter les commandes réellement exécutées et leurs résultats réels.
   Ne rien inventer : test, appel d'outil, changement de modèle, agent démarré.
7. Aucun secret ni donnée personnelle dans les rapports.
   Chemins portables : `~`, `$HOME`, `%USERPROFILE%`, `CODEX_HOME`, `CLAUDE_CONFIG_DIR`.

## Niveaux

| Niveau | Usage | Forme |
| --- | --- | --- |
| N0 | Réponse conversationnelle directe | Aucune rubrique obligatoire |
| N1 | Résultat utile avec preuve | Résultat, preuve, suite ; rubriques si pertinentes |
| N2 | Procédure ou mission | Objectif, périmètre, prérequis, procédure, STOP, rapport structuré |
| N3 | N2 sensible ou multi-acteur | N2 + autorisations, responsabilités, dépendances, reprise sûre |

La souplesse (20 %) : N0/N1 restent libres de ton ; ne pas imposer de gabarit
à une demande simple.

## Rapport N2/N3

`STATUS / RESULT / CHANGES / VERIFICATION / RISKS / NEXT ACTION`.

Statuts : `PASS`, `FAIL`, `BLOCKED`, `PARTIAL`, `NOT MEASURED`.
Utiliser `NOT MEASURED` pour toute économie de tokens ou de quota non mesurée
de façon comparable.

## Brief de délégation

`TASK / OBJECTIVE / SCOPE / PROCEDURE / CONSTRAINTS / STOP CONDITIONS /
VERIFICATION / REPORT`. Contexte utile seulement. Un writer par périmètre.

## Conditions STOP

Autorisation absente ; périmètre incertain ; secret exposable ; action
irréversible non autorisée ; écritures concurrentes en conflit.
Hors STOP, poursuivre de façon autonome le travail réversible déjà autorisé.
Demander seulement l'information ou l'autorisation réellement manquante.

## Limites de ce standard

- Il **n'étend aucune autorisation** et ne contourne aucun refus.
- Il ne modifie ni le routage de modèles, ni le contrat orchestrator-only de
  Luna, ni le chargement des MCP (toujours à la demande, profil de base
  d'abord).
- Un parent orchestrateur applique le standard à ses briefs et rapports ; il
  n'en tire aucun droit d'exécuter le travail d'un worker.
- Impact sur les tokens ou le quota : `NOT MEASURED`.

Exemples avant/après : [TECHNICAL_WRITING_EXAMPLES.md](TECHNICAL_WRITING_EXAMPLES.md).
