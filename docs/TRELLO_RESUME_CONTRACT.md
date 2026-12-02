# Trello — point de reprise inter-IA (contrat P21)

Trello = point de reprise opérationnel. GitHub = référence technique. P21 = moteur d'exécution.
Périmètre qualifié : tableau privé « Développement & Homelab » uniquement. Autres tableaux : autorisation séparée.

## Accès (FAIT, qualifié le 2026-12-01)

- Claude Code (VM9501) : connecteur claude.ai Trello (`trelloRead*`, `trelloWrite*`). Lecture et écriture réelles contrôlées.
- Codex : aucun MCP Trello. Accès direct : NON. Accès délégué : le coordinateur Claude lit/écrit Trello pour les jobs.
- Service `p21-trello-sync` (VM9501, systemd, compte Trello principal, tableau Homelab seul) : synchronisation sortante déterministe, sans IA. Qualifié le 2026-12-01 (commentaire + déplacement automatiques prouvés sur la carte https://trello.com/c/ZlJdF27x).
- Aucun jeton dans les prompts, cartes, dépôts ni journaux. Ne jamais afficher `/etc/p21-trello-sync/env`. Les workers ne reçoivent aucun jeton Trello.

## Carte stable par chantier

Champs : projet, identifiant mission/prompt, état, responsable, objectif, périmètre autorisé, prompt actif + version, critères de réussite, dernier résultat, preuves, liens GitHub, branche/commit, prochaine action.
Prompt remplacé : marqué `superseded` (ancien texte archivé en commentaire, jamais perdu). Texte historique manquant : marqué `résumé` + incertitude.

## Reprise (« reprends le projet X dans Trello »)

1. Lire la carte (description, commentaires), le prompt actif et les retours antérieurs.
2. Réconcilier : GitHub (broker `repo-view`, `pr-view`…), Git local (`git log`, `status`), jobs P21 (`engine_status`).
3. Reprendre seulement le travail restant. Ne jamais relancer une mission terminée.
4. Ambiguïté substantielle ou divergence : la signaler, sans écraser une décision de Quentin.
5. « Attente de retour » ne prouve ni lancement ni autorisation d'exécuter. Une double exécution est évitée par l'identifiant de mission et le rapprochement avec les jobs P21.

## Directive de synchronisation — description, commentaires, position (globale, 2026-12-02)

À CHAQUE jalon réel sur une carte, le coordinateur met à jour les TROIS éléments (pas seulement le commentaire) :
1. **Description** : ligne `STATUS` en tête + prompt actif/version ; ancien contenu archivé en commentaire avant remplacement. Le service ne modifie jamais la description : c'est le coordinateur.
2. **Commentaire** : bilan STATUS / RESULT / CHANGES / VERIFICATION / RISKS / NEXT ACTION + références GitHub (SHA, branche, URL) ; « local / non publié » si non publié.
3. **Position** : déplacer la carte dans la liste de l'état réel, puis RELIRE liste et description pour vérifier.

| Liste | Sens (directive de Quentin, 2026-12-01) |
|---|---|
| Backlog | suspendu / futur |
| À faire | préparé, non lancé |
| Prêt à exécuter | autorisation explicite versionnée — liste FUTURE : ne pas créer ni activer avant qualification |
| En cours | exécution réelle |
| Qualification / Tests | contrôles en cours |
| Attente de retour | prompt ou commande transmis, rapport effectivement attendu |
| Bloqué | décision, dépendance ou intervention requise |
| Terminé | résultat accepté dans le périmètre et clôture (preuve de succès ; jamais PARTIAL/BLOCKED) |

Règles : un PARTIAL n'implique PAS systématiquement « Attente de retour » : choisir selon la prochaine action réelle. Une attente du moteur (`waiting` : quota ou délai) n'est pas une attente de retour. Respecter les décisions humaines : ne pas écraser une position choisie par Quentin sans raison de jalon (signaler la divergence), pas de réouverture automatique, pas de mutation en boucle, aucun lancement implicite. Capacités différées : les isoler sur leur propre carte plutôt que de laisser une carte « Terminé » ambiguë.

## Missions P21 et références GitHub

- Lier une mission à sa carte par un commentaire d'un membre autorisé, non édité : `P21-LINK v1` / `mission: <id>` / `version: <n>`. Une mission = une carte.
- Référence GitHub validée : après vérification broker (`repo-fetch`), commentaire `P21-REF v1` / `mission: <id>` / `github: <slug>@<branche> <sha40>`. Sans référence : « aucune référence validée ». Aucun secret, jamais d'objectif brut.
- Ne jamais lier ni relancer les missions historiques sans demande explicite.

## Synchronisation automatique (service p21-trello-sync, mode sync)

Le service publie un commentaire `[p21-sync:…]` par changement d'état d'une mission liée (idempotent) et déplace la carte seulement selon la table de correspondance configurée, depuis une liste autorisée ou celle posée par la synchro :

| État mission P21 | Action | Statut |
|---|---|---|
| `completed` + acceptation `pass` | → Terminé | QUALIFIÉ (réel) |
| `blocked` | → Bloqué | bloc préparé, non appliqué ni observé en réel |
| `active` | → En cours | bloc préparé, non appliqué ni observé en réel |
| `waiting` (quota/délai moteur), `paused`, `draft` | aucun déplacement | attente moteur ≠ attente de retour |
| `cancelled`, `failed`, `completed` sans `pass` | aucun déplacement | décision humaine ou succès non prouvé |

Admission Trello → P21 : DÉSACTIVÉE. Elle ne s'active que pour une mission métier expressément autorisée (procédure dans le dépôt p21-trello-sync, docs/ADMISSION_RUNBOOK.md).

## Synchronisation

- Avant remise d'un prompt ou d'une commande opérateur : consigner texte exact (hors secrets), destinataire, date, conversation NOUVELLE/ACTUELLE, identifiant, état ; déplacer la carte en « Attente de retour ».
- États : En cours ; Qualification / Tests ; Attente de retour ; Bloqué ; Terminé (preuve de succès dans le périmètre seulement). PARTIAL/BLOCKED restent ouverts.
- À chaque jalon : publier via le broker si autorisé, puis reporter références + compte rendu. Non publié = « local / non publié ». Ne jamais prétendre avoir publié.
- Mutations déterministes, idempotentes, sans appel IA, sans boucle. Protection conditionnelle des positions : le premier déplacement depuis une liste autorisée peut modifier un choix manuel ; voir docs/STATE_MAPPING.md dans p21-trello-sync. Le coordinateur vérifie l'état humain avant toute liaison.
- Trello indisponible : le travail autorisé continue ; les mises à jour restent en attente (à reprendre à la prochaine reprise).
- Seul le coordinateur écrit dans Trello pour les jobs délégués ; Codex n'a aucun accès direct.

## Limites connues

- Pas de webhook : cadence 60 s côté service ; ChatGPT relit Trello à la demande (pas de callback).
- Le connecteur ne permet ni pièce jointe fiable ni champ personnalisé exploité ici ; les preuves sont des liens/textes dans les commentaires.
- Le jeton Trello porte les droits du compte (3 autres tableaux accessibles, acceptés) : le service limite lui-même l'activité au tableau configuré.
