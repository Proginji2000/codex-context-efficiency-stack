# Contrat de délégation V6

## Objet et périmètre

**FAIT** — La demande décrit l'incident Emerald Extended du 03/12/2026 : aucun job moteur ni run Codex pendant plusieurs heures. Elle rapporte quatre sous-agents natifs Claude et une limite de quota Claude atteinte. Ces éléments sont des faits rapportés ; ce contrat ne les vérifie pas indépendamment.

**RECOMMANDATION** — Appliquer ce contrat au coordinateur et aux workers, dans les limites des autorisations de la session. Une instruction supérieure ou un refus d'outil prévaut. Ce texte ne crée aucun accès et ne déclenche aucune publication.

Une mission est **substantielle** si elle comporte au moins deux lots indépendants, une écriture sur plusieurs fichiers, ou des tests, un audit ou une revue indépendante. Une question, une lecture ou une petite modification isolée peut être triviale. Ne pas fragmenter artificiellement une mission pour éviter le contrat.

## Responsabilités et démarrage

Le coordinateur classe la mission, découpe les lots, soumet le travail, intègre les résultats et tient la trace. Un seul writer possède chaque périmètre d'écriture. Les workers exécutent leur lot et rapportent les preuves, sans redéléguer.

Avant le premier travail non trivial d'une session longue, lire `engine_supervise`. Examiner `runtime.stale`, `availability` et les seuils exposés. Signaler un processus périmé. Ne pas supposer qu'un quota inconnu signifie une disponibilité ou une indisponibilité.

Si `AW_ENGINE_TASK` est défini ou si la consigne porte le suffixe `[aw-engine]`, exécuter directement le lot confié. Ne pas appeler `engine_submit` ni déléguer en cascade. Cette exception ne transforme pas le travail du worker en lot direct du coordinateur.

## Procédure du coordinateur

1. Classer la mission. Réserver le traitement direct par défaut aux actions triviales.
2. Pour une mission substantielle, découper les lots en tâches avec `key`, `prompt` et `dependsOn` seulement pour les vraies dépendances. Définir les périmètres, critères de vérification et propriétaires d'écriture.
3. Appeler `engine_advise` avec la demande complète. Ne pas lui laisser la responsabilité du découpage.
4. Avant toute exécution directe d'une mission substantielle, soumettre les tâches éligibles avec `engine_submit`. Ne pas attendre une seconde demande d'exécution. Respecter les dépendances et la concurrence réellement disponible.
5. Si l'avis `direct` indique `blocked`, `no-eligible-agent`, `runtime.stale` ou `needsDecomposition`, ne pas le traiter comme une permission d'exécuter. Selon le cas, vérifier le service par `POST /api/engine/route`, découper soi-même ou faire redémarrer le MCP uniquement avec l'autorisation nécessaire. Comparer les preuves pertinentes. Si l'état reste incertain, arrêter le lot et le signaler `BLOCKED`.
6. Donner la priorité Codex (`codex-dev`, `codex-sol`, `codex-review`) aux développements, tests, corrections, analyses et revues indépendantes compatibles. Ne pas forcer `provider` ou `agentId` sans demande explicite. L'éligibilité observée et le moteur décident du routage effectif.
7. Réserver Claude à la coordination, aux arbitrages, à l'intégration et à la publication, ainsi qu'aux opérations exigeant ses accès propres : connecteur Trello, broker GitHub, machines cibles ou blocs opérateur. Ces accès restent soumis à leurs autorisations propres.
8. Interdire les sous-agents natifs Claude (`Agent`) pour un lot substantiel lorsqu'un agent moteur est éligible. Si aucun agent moteur n'est éligible, ne les utiliser qu'avec une justification tracée et une autorisation applicable. Ils ne remplacent pas une soumission moteur et ne sont pas des runs moteur.
9. Si le quota Claude est inconnu ou proche de la limite de cinq heures, déléguer à Codex s'il est disponible et éligible. Sinon, déclarer `BLOCKED` ou attendre. Ne pas utiliser ce quota comme motif de travail direct ni contourner les limites.
10. Suivre les jobs et collecter les résultats et preuves réels. Vérifier les changements avant leur intégration. Ne pas présenter un travail direct comme délégué.

Une soumission impossible ne crée pas une permission implicite d'exécuter. Un lot substantiel direct doit relever d'un code autorisé ci-dessous, respecter les autres instructions et avoir une preuve. Les actions de coordination, d'intégration ou à accès propre restent soumises à ce contrôle lorsqu'elles constituent elles-mêmes un lot substantiel.

## Traçabilité obligatoire

Pour chaque lot substantiel exécuté directement par le coordinateur, inclure dans le rapport final la ligne :

```text
DIRECT-LOT: <lot> | code: TRIVIAL|ACCES-PROPRE|SECURITE-INTEGRATION|AUCUN-AGENT-ELIGIBLE|DEMANDE-EXPLICITE | preuve: <sortie advise/route ou refus moteur> | alternative écartée: <raison>
```

Choisir un seul code. `TRIVIAL` ne rend pas triviale une mission substantielle : l'utiliser uniquement si le lot isolé est effectivement trivial et sa classification est justifiée. Le code `AUCUN-AGENT-ELIGIBLE` ne lève pas une condition `BLOCKED`, une interdiction de travail direct ou un manque d'autorisation. Ne pas inclure de secret dans la preuve. Consigner la même ligne dans la mémoire projet, préfixée par `DECISION: `. Si la mémoire n'est pas accessible ou autorisée, conserver la trace dans le rapport et signaler la capture manquante. Un lot sans trace requise est une non-conformité.

Le bilan final indique : jobs et runs soumis avec leurs identifiants et états, fournisseur observé ou `inconnu`, sous-agents natifs utilisés, et lots directs avec leurs codes. Distinguer une configuration de modèle d'un fournisseur réellement observé. Un job soumis ne prouve ni son exécution ni l'acceptation de son résultat.

## STOP et reprise

Arrêter le lot si une autorisation manque, si le périmètre est incertain, si un secret risque d'être exposé ou si des écritures concurrentes entrent en conflit. Signaler l'état, les preuves, les travaux achevés et la prochaine action sûre. Ne pas redémarrer un service, publier ou modifier une instruction globale sans autorisation explicite.

## Limite du contrôle

`scripts/check-delegation-contract.sh` vérifie des marqueurs dans chaque fichier fourni. Il ne prouve ni le sens, ni l'application effective, ni la disponibilité du moteur. Une relecture humaine et les traces de jobs restent nécessaires.
