# Trello — point de reprise inter-IA (contrat P21)

Trello = point de reprise opérationnel. GitHub = référence technique. P21 = moteur d'exécution.
Périmètre qualifié : tableau privé « Développement & Homelab » uniquement. Autres tableaux : autorisation séparée.

## Accès (FAIT, qualifié le 2026-12-01)

- Claude Code (VM9501) : connecteur claude.ai Trello (`trelloRead*`, `trelloWrite*`). Lecture et écriture réelles contrôlées.
- Codex : aucun MCP Trello (`codex mcp list` : aw-engine, aw-memory, aw-memory-v18). Accès direct : NON. Accès délégué : le coordinateur Claude lit/écrit Trello pour les jobs.
- Aucun jeton dans les prompts, cartes, dépôts ni journaux. Les workers ne reçoivent aucun jeton Trello.

## Carte stable par chantier

Champs : projet, identifiant mission/prompt, état, responsable, objectif, périmètre autorisé, prompt actif + version, critères de réussite, dernier résultat, preuves, liens GitHub, branche/commit, prochaine action.
Prompt remplacé : marqué `superseded`. Texte historique manquant : marqué `résumé` + incertitude.

## Reprise (« reprends le projet X dans Trello »)

1. Lire la carte (description, commentaires), le prompt actif et les retours antérieurs.
2. Réconcilier : GitHub (broker `repo-view`, `pr-view`…), Git local (`git log`, `status`), jobs P21 (`engine_status`).
3. Reprendre seulement le travail restant. Ne jamais relancer une mission terminée.
4. Ambiguïté substantielle ou divergence : la signaler, sans écraser une décision de Quentin.
5. « Attente de retour » ne prouve ni lancement ni autorisation d'exécuter. Une double exécution est évitée par l'identifiant de mission et le rapprochement avec les jobs P21.

## Synchronisation

- Avant remise d'un prompt ou d'une commande opérateur : consigner texte exact (hors secrets), destinataire, date, conversation NOUVELLE/ACTUELLE, identifiant, état.
- États : En cours ; Qualification / Tests ; Attente de retour ; Bloqué ; Terminé (preuve de succès dans le périmètre seulement). PARTIAL/BLOCKED restent ouverts.
- À chaque jalon : publier via le broker si autorisé, puis reporter références + compte rendu (STATUS / RESULT / CHANGES / VERIFICATION / RISKS / NEXT ACTION).
- Non publié = écrire « local / non publié ». Ne jamais prétendre avoir publié.
- Mutations déterministes, idempotentes, sans appel IA, sans boucle. Interventions manuelles de Quentin préservées.
- Trello indisponible : le travail autorisé continue ; les mises à jour restent en attente (à reprendre à la prochaine reprise).
- Seul le coordinateur écrit dans Trello pour les jobs délégués.

## Limites connues

- Pas de webhook ni de synchronisation automatique : les mises à jour sont faites par le coordinateur à la reprise et aux jalons.
- Le connecteur ne permet ni pièce jointe fiable ni champ personnalisé exploité ici ; les preuves sont des liens/textes dans les commentaires.
- Le connecteur Trello Claude est lié au compte de Quentin : droits = ceux du compte ; ne s'étend pas aux autres tableaux sans autorisation.
