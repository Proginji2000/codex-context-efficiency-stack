# Contrat de maintenance GitHub P21 (v1, 2026-12-02)

Chantier P21-GITHUB-PERSIST-01. Ce document est la référence versionnée ; CLAUDE.md, AGENTS.md et TRELLO_RESUME y renvoient.

## Règles (FAIT = vérifié le 2026-12-02)

1. Depuis les machines P21, GitHub passe uniquement par le broker `sudo -n -u gh-broker /usr/local/libexec/aw-gh <verbe>`. Jamais `gh`, `git push` direct ni lecture des identifiants.
2. Dans P21, seul le coordinateur Claude publie. Les workers (Codex ou Claude délégués) ne touchent pas GitHub. Les interventions GitHub de l'opérateur ou de ChatGPT via son connecteur restent possibles sur autorisation explicite, sans contournement des protections ni du contrôle de secrets. Réconcilier ensuite les références distantes avec le workspace local.
3. Branches de travail `p21/*` ; fast-forward seulement ; pas de force-push, pas de fusion par le broker.
4. Avant toute publication : `push --dry-run`, puis `push`, puis relecture distante (`repo-fetch SLUG BRANCHE`) comparant le SHA.
5. Le contrôle de secrets du broker (code 6) n'est jamais contourné. Un dépôt bloqué par ce contrôle reste non publié (voir agent-workspace).
6. Le broker n'a pas de verbe d'édition de corps d'issue ni de fusion : un corps d'issue ne se met à jour que par l'opérateur ou ChatGPT ; le coordinateur ajoute un commentaire (`issue-comment`, dry-run d'abord).
7. Une consolidation de branches passe par une PR. `pr-create` ne dispose pas de dry-run : vérifier préalablement le dépôt, les branches source et cible, le diff, les contrôles de confidentialité et l'autorisation de création ; relire la PR après création. Fusion et changement de branche par défaut uniquement sur autorisation explicite, sans contournement des protections.
8. Distinguer trois états dans tout rapport : branche publiée / intégration acceptée / déploiement. « local / non publié » sinon.
9. Aucune publication des lots RW R3.1 A–D ni du moteur agent-workspace sans décision explicite de Quentin.
10. Revue régulière des modèles (P21-MODELS-01, 2026-12-05) : chaque lundi à 9 h, comparer catalogue fournisseur, disponibilité effective (discovery + models_cache), mapping des rôles, obsolescences ; alerte seulement sur changement pertinent. Migration contrôlée agent par agent, avec sauvegarde et secours explicite (aucun downgrade silencieux, aucune mise à jour automatique aveugle, aucune bascule vers une API payante, quotas 40/60/95 inchangés). Distinguer modèle demandé et modèle observé (UNKNOWN si non exposé). Détail et tableau avant/après : `docs/P21_MODELS_01.md`.

## Index des versions de référence (état relevé le 2026-12-02 après consolidation)

L'issue [#139](https://github.com/Proginji2000/codex-context-efficiency-stack/issues/139) porte le jalon courant ; cet index est un instantané daté, à rapprocher des branches distantes et des versions réellement déployées à chaque reprise.

| Dépôt / objet | Référence | État |
|---|---|---|
| p21-trello-sync (déployé) | release 87d388226407 (`/opt/p21-trello-sync/current`) | service actif, mode sync, admission désactivée |
| p21-trello-sync (référence distante) | `p21/initial` @ 51c171a | PR #1 fusionnée ; code déployé inchangé, documentation à jour ; nom historique conservé |
| agent-workspace (service vivant) | checkout détaché (fdc9882 au 2026-12-06) | dépôt distant privé non vide (id 1479105152, défaut `p21/candidate-snapshot`, 4+1 branches `p21/*`, historique réécrit propre) ; l'historique local ancien reste non publié (secret scan, code 6) |
| stack de contrat | `main` (PR #144, merge 42e8ef0) | contrats intégrés ; PR #14 ouverte depuis octobre (non traitée ici) |
| emerald-extended | main aba29f6 ; `integration/ee-20261129` acd8c4b | aucune PR |
| rustified-windows (réel) | main c3d81a8c | outillage dans la branche `p21/tooling`, non publié |
| RW R3.1 A–D | `integration/r31` (local) | non publié par instruction ; aucune trace moteur (0 job, 0 run) |

## Décisions opérateur attendues

- p21-trello-sync : consolidation PASS (PR #1) ; pas de changement de branche par défaut nécessaire.
- agent-workspace : publier à partir de la base distante propre (`p21/delegation-engine-contract`), jamais l'historique local ancien ; le contrôle de secrets n'est pas contourné.
- RW R3.1 : décider de la publication.
- Corps de l'issue #139 : maintenu par l'opérateur/ChatGPT aux jalons (le broker ne l'édite pas) ; le coordinateur commente et signale l'édition requise.
