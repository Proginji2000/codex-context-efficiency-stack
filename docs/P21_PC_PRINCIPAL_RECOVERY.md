# P21-DR-01 — reconstruction du PC principal après réinstallation Windows

Date : 2026-12-09. **PARTIAL / RESET NOT READY** pour le périmètre P21. Référence GitHub privée, sans archive locale obligatoire. Ce document consigne les preuves disponibles et les opérations à rendre reproductibles ; ce n'est pas une image Windows ni une procédure de restauration intégrale validée.

## Principe

Le PC principal est un poste d'exécution Windows/WSL, pas l'hôte du moteur IA. VM9501 (Agent Workspace, Claude/Codex et orchestration), VM9502 (Supermemory) et l'hôte Proxmox restent indépendants de la réinstallation Windows. Une interruption de l'accès Windows est attendue. Ne pas redémarrer les VM pour reconstruire le PC.

Toutes les sources, configurations reproductibles non sensibles, scripts et instructions nécessaires doivent être présentes sur GitHub **privé**, avec une référence vérifiée. Aucune sauvegarde locale nouvelle imposée. Les identifiants, clés privées, jetons, secrets Tailscale, données personnelles et fichiers chiffrés EFS ne sont jamais publiés en clair, même dans un dépôt privé ; prévoir leur régénération, réauthentification ou conservation dans un coffre autorisé. Si une donnée unique non reproductible est nécessaire, ne pas annoncer RESET READY avant décision explicite sur son devenir. Les outils réinstallables (CLI, SDK, caches et images générées) ne sont pas des sources à archiver.

## Références distantes vérifiées le 09/12 (instantanés, pas état du PC)

| Objet | Référence GitHub | Limite |
|---|---|---|
| Homelab | [pc-secondaire-homelab/main](https://github.com/Proginji2000/pc-secondaire-homelab/tree/main) ; [runbook VM9501](https://github.com/Proginji2000/pc-secondaire-homelab/blob/main/docs/runbooks/vm9501-p21.md) | Documentation réseau historique ; ne pas en déduire une configuration actuelle intégrale. |
| Stack P21 | [codex-context-efficiency-stack/main](https://github.com/Proginji2000/codex-context-efficiency-stack/tree/main) | Contient modèles, CLI, scripts génériques et contrat de publication ; pas un bootstrap Windows P21 complet. |
| FIX-01 | [docs/p21-fix01 @90a75c9](https://github.com/Proginji2000/codex-context-efficiency-stack/tree/90a75c90630cc8bb34cd43ab7e2aaea1328aaa61/docs/p21-fix01) | Bilan et installation documentés ; scripts sources exacts à retrouver/publier, voir ci-dessous. |
| Moteur | [agent-workspace @731cc17](https://github.com/Proginji2000/agent-workspace/tree/731cc17442f93e4ad241c476d59bc71c96d94860) | Branche canonique p21/candidate-snapshot ; pas la garantie du HEAD vivant ; candidat modèles distinct @40c888398beac2fd4f9a6a267880f54cdcbc8495. |
| Stockage / Homelab | [p21/homelab-utility-20261207 @c7e8225](https://github.com/Proginji2000/codex-context-efficiency-stack/tree/c7e8225d1baa89ffbcb0553d7197fffed629547c) | Scripts d'audit/nettoyage, pas de kit de réinstallation. |
| Suivi | [issue P21 #139](https://github.com/Proginji2000/codex-context-efficiency-stack/issues/139) | Réconcilier avec derniers commentaires et environnement effectivement déployé. |

## Baseline Windows observée le 09/12

- Hôte DESKTOP-D972RME ; identité opérateur Quentin. Identité technique distante p21-exec non administrateur. Les SID changent après réinstallation : recréer les ACL par identités résolues sur le nouveau système, ne pas réutiliser les anciens SID locaux.
- OpenSSH Windows : service sshd automatique ; écoute IPv4 exclusivement sur l'adresse Tailscale du PC (100.97.164.109 au relevé). Configuration effective : port 22, addressfamily inet, pubkeyauthentication yes, passwordauthentication no. **Ce ne sont pas toutes les directives** : conserver les restrictions d'accès et les règles Match/AuthorizedKeysFile réellement installées. Journal historique : clé autorisée dans C:\ProgramData\ssh\p21_windows_authorized_keys.
- VM9501 : 100.69.129.65 au relevé. Alias pc-principal sous codex-qualif, utilisateur p21-exec, port 22, IdentityFile ~/.ssh/id_ed25519_p21_windows (clé privée conservée sur VM9501, jamais dans GitHub). Hôtes/IP Tailscale peuvent changer après réinscription ; vérifier valeurs réelles, mettre à jour l'alias et la politique d'accès en conséquence.
- Dernière preuve opérateur : connexion par alias depuis codex-qualif, commande hostname = DESKTOP-D972RME. Le test localhost TCP/22 échoue normalement avec l'écoute confinée.
- Incident 09/12 : sshd arrêté, code service 1067, événement signal 8 à 01:45:56. Cause racine inconnue ; un démarrage avant disponibilité Tailscale est plausible, non démontré. Récupération SCM configurée : redémarrages 5 s, 15 s, 60 s ; remise à zéro après 86400 s ; failureflag=1. Configuration relue et écoute confirmée. Récupération sur crash réel et persistance après reboot : NOT MEASURED.
- Docker Desktop désinstallé le 08/12 ; ne pas le réinstaller pour P21. Anciennes données Supermemory/Temporal : indépendantes de la configuration P21 actuelle ; utilité/migration du contenu ancien non démontrée.
- WSL Ubuntu personnelle et p21-ubuntu (compte technique distinct), Hyper-V pour qualifications Windows, ADB côté PC (C:\ProgramData\P21\platform-tools à préserver/recréer avec ACL). Aucun besoin de Docker Desktop démontré.
- Tâche P21-Reboot sur demande, SYSTEM, action fixe shutdown.exe /r /t 60 /d p:0:0 /c "P21 - redemarrage autorise", sans déclencheur. DACL : SYSTEM et Administrateurs contrôle total, p21-exec lecture/exécution uniquement ; recréer avec SID neuf, aucune définition modifiable par l'agent. Reboot réel via tâche non qualifié ; accord explicite à chaque utilisation.
- FIX-01 : P21-ResourceProvider sous Quentin non élevé, catalogue limité, lecture seule et révocation validées. Ne pas donner accès direct au profil personnel à p21-exec. Le démarrage de la tâche sans flash de console doit conserver le correctif historique conhost --headless, à retrouver dans la source réelle.

## Ordre de reconstruction (opérateur local après Windows propre)

1. Installer Windows, mises à jour/pilotes nécessaires, Git et outils de récupération GitHub. Réauthentifier GitHub depuis le poste propriétaire et récupérer les références privées. Ne pas construire de paquet contenant des secrets.
2. Installer Tailscale et réinscrire la machine dans le tailnet autorisé. Relever son IP, vérifier la politique d'accès existante et retirer l'ancien appareil uniquement après validation du remplacement. Ne pas désactiver les restrictions de VM9501.
3. Recréer p21-exec non administrateur, les dossiers P21 et les ACL à partir des futurs scripts source validés (pas de droit administrateur général, pas d'accès au profil utilisateur). Installer OpenSSH Server ; conserver le port fermé aux interfaces LAN/publiques et au trafic non autorisé. Avant d'activer sshd, reconstruire le sshd_config complet et le pare-feu depuis une référence revue, avec l'IP Tailscale effective et les restrictions de compte. Ne pas ouvrir 0.0.0.0:22. Installer uniquement la clé publique attendue sur le PC avec les permissions requises, pas la clé privée de VM9501.
4. Valider sshd -t et sshd -T, puis appliquer le script companion operator/P21_PC_SSH_RECOVERY.ps1 en contrôle d'abord et ensuite -Apply si conforme. Ce script ne provisionne pas OpenSSH ni les comptes ; il réapplique la récupération SCM sur une installation déjà durcie. Relever et faire approuver la nouvelle empreinte de clé d'hôte directement sur le PC ; mettre à jour known_hosts côté VM seulement après comparaison hors bande, jamais StrictHostKeyChecking=no.
5. Installer les dépendances Windows/WSL nécessaires aux projets, recréer p21-ubuntu sous la bonne identité, et restaurer ses projets depuis leurs références GitHub. Le profil Ubuntu de Quentin est distinct. Recréer les scripts FIX-01, le fournisseur, catalogue non sensible, tâche non élevée, ACL validées (dont READ_CONTROL non hérité pour Quentin sur C:\ProgramData\P21). Voir FIX-01 ci-dessus. Ne pas importer de secrets ni appliquer d'ACL en aveugle.
6. Recréer platform-tools depuis la source officielle et appliquer uniquement les permissions validées. Vérifier ADB uniquement avec un appareil explicitement autorisé. Réinstaller Hyper-V et les outils de qualification seulement selon les projets actifs ; les ISO, caches et builds reproductibles ne sont pas nécessaires sur GitHub.
7. Recréer P21-Reboot depuis le script revu, vérifier principal, action unique, absence de déclencheur, ACL lecture/exécution et impossibilité de modification par p21-exec. Aucun reboot de test sans accord séparé.
8. Vérifier depuis VM9501 (codex-admin, puis identité technique) :

    sudo -u codex-qualif -H ssh -G pc-principal
    sudo -u codex-qualif -H ssh -o BatchMode=yes -o ConnectTimeout=10 pc-principal hostname

   Vérifier également l'identité distante (whoami), le refus d'accès au profil propriétaire et aux actions hors périmètre, FIX-01 sur fixture, WSL technique et ADB si utiles. Aucun test payant ni requalification moteur globale.

## Éléments à rendre reproductibles avant RESET READY

Audit **sur l'installation réelle**, pas une reconstruction approximative. Le coordinateur P21 doit publier dans les dépôts privés autorisés les versions exactes ou templates reproductibles assainis, avec contrôle de secrets puis relecture distante. Les scripts exécutés en administrateur/SYSTEM doivent être protégés contre l'écriture par p21-exec. Les documents ne doivent pas contenir de valeurs de secrets. Aucune archive du disque C: demandée.

- [ ] Inventaire des scripts/versions/ACL des comptes et répertoires techniques Windows, OpenSSH (configuration complète assainie, règles pare-feu ciblées, politique Tailscale), procédure de reconstruction via bootstrap.
- [ ] Script exact de création P21-Reboot et contrôle de sa DACL par identités (nouveaux SID).
- [ ] Source FIX-01 exact : scripts/resources/{Provider.ps1,Install-Provider.ps1,Uninstall-Provider.ps1,Test-Provider.ps1,Test-Install.ps1}, catalogues modèles, aw-resource.mjs, acceptance.sh, correctifs READ_CONTROL et conhost --headless. Ces fichiers ne figurent pas dans les arbres distants agent-workspace @731cc17 et @40c88839 consultés le 09/12. Chercher dans le checkout vivant et les worktrees de VM9501 ; publier sur une base distante propre soumise au contrôle de secrets (pas de contournement du broker).
- [ ] Catalogue de ressources personnel recréable sans données sensibles, avec liste des ressources non reproductibles requises ou volontairement abandonnées.
- [ ] Manifestes WSL technique (paquets/version, projets/branches, scripts de provisioning), ADB, dépendances Rust/Android/PowerShell et Hyper-V réellement utilisées ; pas de copie des VHDX, caches ou installations.
- [ ] Inventaire des dépôts/worktrees de Windows et WSL contenant du travail non publié, fichiers non suivis nécessaires, livraisons de projets et preuves utiles. Publier uniquement dans le dépôt approprié, après contrôle de provenance/confidentialité et des secrets. Ne pas publier les ROM, clés de signature, données Follow/professionnelles ou autres données non autorisées. Distinguer composants source reconstruisibles et données non reproductibles.
- [ ] Réauthentification ou régénération sûre des clés/sessions nécessaires ; nouvelle clé d'hôte vérifiée ; mécanisme de récupération EFS/BitLocker s'il existe des données nécessaires (pas de clé dans GitHub).
- [ ] Procédure de bootstrap identifiée par SHA, revue statique et test minimal sur environnement Windows isolé si disponible. Contrôle SSH réel post-reconstruction à effectuer après reset. Ne pas prétendre avoir testé le reset réel.

**STOP** avant remise à zéro si un élément indispensable n'existe que sur le disque à effacer, si une source n'est pas publiable/reproductible, si le chemin d'administration alternatif est perdu ou si les secrets requis ne peuvent pas être renouvelés/retrouvés. Ne réinitialiser ni Windows ni Proxmox dans cette mission. Ne jamais contourner le contrôle de secrets du broker.

## État de cette livraison

Document publié par ChatGPT à la demande du propriétaire. La configuration connue provient des traces opérateur des 08–09/12 et des références GitHub relues. Pas de connexion directe au PC ni de lecture live des fichiers locaux depuis ChatGPT ; les cases non cochées restent ouvertes. Aucun service, compte, règle réseau, VM, ACL ou fichier du PC modifié. Pas de sauvegarde locale nouvelle, pas de publication de données privées brutes. Le coordinateur devra récupérer les sources exactes manquantes via les accès existants et réconcilier la branche distante avec le workspace local.
