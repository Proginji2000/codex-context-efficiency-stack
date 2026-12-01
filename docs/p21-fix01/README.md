# P21-FIX-01 — clôture et passation (2026-12-01)

Documents de clôture du canal de ressources personnelles (Windows / WSL) et de passation vers le projet Émeraude. Copies datées des documents du code source ; le code vit dans un autre historique Git (ne pas mélanger).

- `FIX01_BILAN_FINAL.md` : bilan, défauts, capacités validées et à qualifier.
- `EMERALD_HANDOFF_P21.md` : passation vers Émeraude.
- `RESOURCES-P21-FIX01.md` : référence technique du canal (principe, fichiers, installation, acceptation, retour arrière, risques).

## Références
| Objet | Référence |
|---|---|
| Suivi P21 | `Proginji2000/codex-context-efficiency-stack` (privé, id 1357524681), issues #139 à #143 |
| Code source | `Proginji2000/agent-workspace` (privé, id 1479105152, créé le 2026-12-01 par le broker V5) |
| Branche source | `fix/p21-fix01-resources`, HEAD local `637f6e8aee078ee7f6a12e09c74163362c750fb0`, base `b8b9d34b` (absente de ce dépôt) |
| Publication du code | **non effectuée** : refus du broker (code 6, `anthropic_key` dans `test/engine-http.test.js`, chaîne synthétique de test introduite en `6d07fd4`, présente dans 46 commits). Décision en attente : voir ci-dessous |

## Vérifications avant publication du code (faits)
- Provenance : code original, premier commit 2026-11-13 ; auteurs : le propriétaire et les agents Codex/Claude ; aucun code tiers suivi (`node_modules` non suivi), aucun en-tête de copyright tiers.
- Licence : aucune déclarée ; `package.json` `private: true` ; dépôt privé.
- Historique complet (53 commits, 164 fichiers) : aucun secret réel ; correspondances = jeux d'essai synthétiques de tests de masquage ; aucun fichier sensible, aucun blob > 1 Mo. Signalés : IP privée `10.92.0.10` (script de déploiement) et e-mail d'auteur du propriétaire dans les métadonnées de commit.
