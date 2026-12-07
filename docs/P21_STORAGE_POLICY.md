# P21 — politique de maintenance du stockage (proposition)

Statut : **PROPOSITION**, 2026-12-07. Rien n'est déployé. Aucun nettoyage automatique.

## Principes

1. Mesurer avant d'agir. Ne pas additionner un disque invité et son volume hôte.
2. La supervision lit et alerte. Elle ne supprime rien.
3. Toute suppression passe par un lot nommé, chiffré et autorisé.
4. Dans le doute, la donnée est conservée.

## Seuils (à ajuster après un mois de mesures)

| Volume | Alerte | STOP pour les travaux lourds |
|---|---|---|
| VM9501 `/` (61 Gio) | libre < 15 Gio ou inodes > 70 % | libre < 8 Gio ou inodes > 85 % |
| Pools thin Proxmox, données | > 70 % | > 85 % |
| Pools thin Proxmox, métadonnées | > 60 % | > 75 % |
| Racine hôte et `backup-ssd` | > 70 % | > 85 % |
| PC C: | libre < 200 Gio | libre < 100 Gio |
| WSL `ext4.vhdx` | > 60 Gio | selon le seuil de C: |

## Préflight avant mission

- Relever l'espace libre des volumes que la mission écrit.
- Mission de build, d'image ou de VM : exiger libre ≥ 2 × le volume attendu + la réserve STOP.
- Sous le seuil STOP : déclarer `BLOCKED`. Ne pas nettoyer pour passer.

## Fin de mission

- Lister les artefacts créés : chemin, taille, classe, date d'expiration.
- Supprimer seulement les fichiers temporaires créés par la mission elle-même, si l'autorisation de la mission le couvre et s'ils ne contiennent aucune preuve ni travail non publié.
- Worktree : retrait seulement s'il est propre et si ses commits sont publiés ou intégrés.

## Rétention

| Objet | Conserver | Ensuite |
|---|---|---|
| Caches reproductibles | tant que < 3 Gio par machine | candidat au lot trimestriel |
| Espaces temporaires de session | 14 jours après la dernière session | candidat, après contrôle Git |
| Sauvegardes de déploiement | 2 dernières et au moins 30 jours | candidat |
| Répertoires de build | jusqu'à la livraison vérifiée + 7 jours | candidat |
| Images et ISO produites | version courante et précédente qualifiée | candidat |
| VM et exports de test | jusqu'au verdict de qualification | candidat, via l'hyperviseur |
| Snapshots Proxmox / Hyper-V (points de retour, pas des sauvegardes) | motif et date d'expiration obligatoires, 30 jours par défaut | revue |
| Sauvegardes Proxmox | selon décision P00/P05 (non fixée) | — |
| Preuves de qualification | jusqu'à la clôture du chantier + 90 jours, hors `/tmp` et `/var/tmp` | archive |
| journald | `SystemMaxUse=500M` (non appliqué) | rotation |

## Classes

- **Reproductible** : régénérable avec les sources disponibles.
- **À confirmer** : probablement obsolète ; usage ou publication non prouvés.
- **Actif** : utilisé par un service ou un chantier ouvert.
- **Critique** : base, secrets, sauvegardes, commits non publiés, preuves. Jamais dans un lot automatique.

## Intégration P21 proposée (non réalisée)

1. Étendre `scripts/p21-healthcheck.py` (branche `p21/health-01`, non fusionnée) avec les seuils ci-dessus : sortie JSON, lecture seule, sans modèle.
2. Exécution quotidienne sur VM9501 et hebdomadaire pour l'hôte et le PC. Alerte uniquement sur changement d'état.
3. Revue mensuelle des candidats. Lot de nettoyage soumis à validation.
4. Chaque élément demande une autorisation de déploiement.


**Mise à jour 07/12 :** la sonde est écrite (`scripts/p21-storage-check.py`, voir `P21_STORAGE_CHECK.md`). Elle remplace l'extension du healthcheck proposée au point 1. Elle n'est pas déployée.
