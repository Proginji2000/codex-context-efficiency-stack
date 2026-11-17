# Exemples avant/après — standard de rédaction technique

Voir [TECHNICAL_WRITING_STANDARD.md](TECHNICAL_WRITING_STANDARD.md).
Exemples illustratifs ; aucun gain de tokens n'est revendiqué (`NOT MEASURED`).

## 1. Demande simple (N0)

**Avant**

> Je pense qu'il serait peut-être bon que je regarde un peu le fichier de
> config pour voir si le timeout est bien réglé comme il faut, et ensuite je
> te dirai ce que j'en pense.

**Après**

> Le timeout est à 30 s dans `config.toml` (FAIT : ligne 12). C'est cohérent
> avec le défaut documenté. Aucune modification nécessaire.

Aucune rubrique imposée : la réponse reste conversationnelle.

## 2. Mission multi-agent (brief N2)

**Avant**

> Regarde le module d'export, corrige les problèmes que tu trouves, fais
> attention aux tests, et si tu as besoin d'aide demande à quelqu'un.

**Après**

```
TASK: corriger l'échec de test_export_csv.
OBJECTIVE: le test passe sans modifier son contenu.
SCOPE: src/export/csv.py uniquement (un writer).
PROCEDURE:
  1. Reproduire l'échec avec le test ciblé.
  2. Corriger la cause dans le périmètre.
  3. Relancer le test ciblé.
CONSTRAINTS: aucune nouvelle dépendance ; ne pas déléguer.
STOP CONDITIONS: fichier hors périmètre à modifier ; secret rencontré.
VERIFICATION: sortie du test ciblé (≈ 4000 octets max).
REPORT: STATUS / RESULT / CHANGES / VERIFICATION / RISKS / NEXT ACTION.
```

## 3. Rapport technique (N2)

**Avant**

> Tout a l'air bon, j'ai lancé les tests et ça passe, ça devrait réduire
> beaucoup la consommation de tokens.

**Après**

```
STATUS: PARTIAL
RESULT: standard intégré ; 37 contrôles statiques PASS.
CHANGES: 3 fichiers modifiés, 3 créés (commit local).
VERIFICATION: `python3 scripts/Test-TechnicalWritingStandard.py` → PASS.
RISKS: HYPOTHÈSE — l'ajout d'environ 1,4 Ko aux instructions n'est pas
  compensé par un gain mesuré.
NEXT ACTION: mesurer les tokens sur des exécutions comparables.
Économie de tokens ou de quota : NOT MEASURED.
```
