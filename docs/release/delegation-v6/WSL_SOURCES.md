# Sources WSL et workers moteur

## Faits fournis et limites

- **FAIT — source : demande du 03/12/2026.** Les workers moteur tournent sur VM9501 dans des worktrees isolés sous `~/.local/share/agent-workspace/workspaces`. Ils n'utilisent pas les machines cibles.
- **FAIT — source : même demande.** Quentin livre les projets personnels dans `C:\P21Workspace\import` sous forme de bundle Git ou de tar avec `SHA256SUMS.txt`. `p21-import` les place dans `~/projects` de la distribution `p21-ubuntu`, compte `p21-exec`. `p21-export` les ramène dans `C:\P21Workspace\export`.
- **FAIT — source : même demande.** Aucun serveur SSH, portproxy, `git push` ou `gh` depuis le PC ou WSL n'est autorisé dans ce flux. GitHub passe par le broker de VM9501.
- **HYPOTHÈSE.** Un transfert de fichier déjà autorisé entre la zone d'export et VM9501 peut exister. Sa disponibilité, son sens, ses droits et son intégrité ne sont pas établis ici. Les mécanismes de transfert et la capacité effective d'importer un bundle sur VM9501 ne sont pas vérifiés.

## Flux minimal recommandé

1. **RECOMMANDATION.** Préparer le bundle et `SHA256SUMS.txt` par le flux existant autorisé. Écarter les secrets et données non nécessaires au lot.
2. **RECOMMANDATION.** Si un transfert de fichier existant est autorisé vers VM9501, le faire effectuer par l'acteur autorisé. Sinon, arrêter : demander le mécanisme autorisé ou la livraison locale par Quentin. Ne créer aucun nouvel accès.
3. **RECOMMANDATION.** Sur VM9501, vérifier le SHA-256 du bundle reçu contre `SHA256SUMS.txt` transmis de façon fiable. Vérifier le bundle Git et la référence attendue avant import. Un échec arrête l'import. Un hash seul ne prouve pas l'origine si le bundle et le fichier de sommes peuvent être remplacés ensemble.
4. **RECOMMANDATION.** Importer le bundle vérifié dans un dépôt de travail autorisé sur VM9501. Soumettre ensuite un lot moteur avec un worktree worker isolé, un périmètre et une référence de base explicites.
5. **RECOMMANDATION.** Faire produire un bundle ou patch de retour par le worker. Le coordinateur vérifie la provenance, la base, le diff et les tests, puis accepte ou refuse l'intégration. Utiliser uniquement le transfert de retour déjà autorisé ; sinon, arrêter et signaler le blocage.

## Cas insuffisants et risques

- **FAIT — source : périmètre demandé.** Les tests Windows ou GPU peuvent nécessiter la machine cible. Un worktree VM9501 seul ne prouve pas leur réussite.
- **RECOMMANDATION.** Si ces tests sont nécessaires et autorisés, le coordinateur Claude les exécute via `ssh pc-principal` selon les accès existants. Ne donner aucun accès aux workers. Sinon, signaler les tests `NOT MEASURED` ou `BLOCKED` selon leur caractère requis.
- **HYPOTHÈSE.** Le bundle peut ne pas contenir les dépendances, fichiers non suivis, sous-modules ou données nécessaires. Vérifier le périmètre et les références sans supposer leur présence.
- **RECOMMANDATION.** Éviter les écrasements et divergences : vérifier la base avant application et conserver le travail local existant. Ne pas appliquer automatiquement un retour.
- **RECOMMANDATION.** Limiter l'exposition des sources et des résultats au périmètre autorisé. Ne pas créer de montage réseau, de clé partagée ou d'agent forwarding. Ne pas élargir les droits pour résoudre un blocage.
