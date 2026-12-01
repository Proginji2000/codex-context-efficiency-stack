# P21-FIX-01 — bilan final (2026-12-01)

STATUS : **PASS** pour le périmètre d'acceptation (lecture seule de ressources personnelles non sensibles). Les capacités hors lecture restent à qualifier.

## Faits (preuves)
- Installation Windows PASS (rapportée par Quentin) : 4 empreintes SHA-256 conformes, commit local `0f2bb99`, `Provider.ps1` SHA-256 `086a04a43fd28107cb18a964d74659ef952aff2c7cdd0573ac2e617841aa48c9` (identique au dépôt), catalogue de 4 ressources, battement version 2, identité `DESKTOP-D972RME\Quentin`, `elevated=false`, mode `prod`. WSL personnelle : Ubuntu, utilisateur `quentin`.
- Acceptation `scripts/resources/acceptance.sh`, phase 1 (`--no-wait`) : 15 OK / 0 FAIL. Phase 2 (`--phase2`) : 8 OK / 0 FAIL.
- Un seul défaut bloquant (P1) démontré, corrigé : voir ci-dessous. Un défaut de test (P3) corrigé.

## Défauts rencontrés
| Id | Sévérité | Défaut | Preuve | Correction |
|---|---|---|---|---|
| D1 | P1 | Fournisseur non élevé sans `READ_CONTROL` sur `C:\ProgramData\P21` (propriétaire Administrateurs, ACL protégée) : `Get-Acl` échoue, contrôle d'écriture agent échoue fermé, refus `catalog-writable-by-agent` pour toute ressource | 3 refus au journal fournisseur ; `Get-Acl` refusé sous Quentin avant correction, réussi après ; diagnostic sous `p21-exec` : `risk: []` | Opérateur : `icacls C:\ProgramData\P21 /grant "<PC>\Quentin:(RC)"` (non hérité, ce dossier seulement). Aucun droit de `p21-exec` modifié ; ni réinstallation ni redémarrage. Contrat des futures installations : `Install-Provider.ps1` vérifie l'ACE (installation et `-VerifyOnly`), `Test-Install.ps1` la couvre ; rollback documenté |
| D2 | P3 | `acceptance.sh` : `grep` en regex basique ne trouvait pas l'identité JSON échappée (`\\`) → faux FAIL | le journal fournisseur contenait bien `DESKTOP-D972RME\\Quentin` | `grep -F` ; contrôle exécuté et PASS |

Observation P3 (backlog) : le motif de refus du fournisseur n'indique pas le chemin fautif (`acl-unreadable` et `writable-by-agent` donnent le même motif). Corriger modifie `Provider.ps1` donc son empreinte : à grouper avec une prochaine version.

## Capacités validées en exploitation
- État du fournisseur : actif, mode `prod`, non élevé, identité propriétaire.
- `list` : ressources en `ok`, droit `read` seul ; aucun droit `exec` ; aucun chemin personnel exposé.
- `get` Windows et `get` WSL personnelle : SHA-256 local = annoncé = attendu.
- Refus : identifiant hors catalogue (code 4), identifiant de type chemin (code 2, jamais transmis), chemin hors racine (code 3, rien rapatrié).
- Révocation ciblée : `revoke-check` = `revoked`, `get` refusé (code 3, rien rapatrié), autre ressource toujours accessible.
- Journalisation : journal client (accès, refus, révocation) et journal fournisseur (lecture, identité du propriétaire, refus).
- Contrat READ_CONTROL : appliqué à la main, vérifié par `Get-Acl` non élevé et par le succès de la phase 1.

## À qualifier (non démontré en exploitation)
- Droit `write` / `put` (écriture vers le profil du propriétaire, `overwrite` explicite).
- Droit `exec` : non implémenté (refus par conception).
- Limites de taille (`too-large`) et `--force` en production.
- Reprise après fermeture de session, redémarrage du PC, veille ; comportement hors session du propriétaire.
- Retour arrière réel (`Uninstall-Provider.ps1`, `-Rollback`, `-RestoreFrom`) : jamais exécuté.
- Ressources sensibles : exclues du périmètre ; aucune donnée sensible ne doit passer par ce canal.
- PC professionnel : désactivé, aucune installation.
- Charge, requêtes concurrentes, latence au-delà de ~60 s.
- Test unitaire `racine workspace : refus Delete absent avant installation` : obsolète depuis l'installation (le refus est posé), à adapter (18/19 sous `p21-exec`).

## Limites
- Statut des tickets GitHub #139 et #140 : tenu par ChatGPT, non vérifié ici.
- Aucun changement moteur, broker, SQLite, F02, Supermemory ni autres VM.
