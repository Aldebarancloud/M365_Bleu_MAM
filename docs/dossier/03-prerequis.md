# 03 — Prérequis

## Licences

| Droit / offre | Exigence |
| --- | --- |
| MAM sans MDM | Droit Intune attribué à l'utilisateur. Aucune inscription du téléphone ; pas d'achat séparé d'Intune Plan 1 si le droit est déjà inclus dans la suite |
| Accès conditionnel | Microsoft Entra ID P1 ou P2 pour les utilisateurs soumis aux règles, y compris les règles globales (CA-MAM-01, CA-MAM-03) |
| Microsoft 365 E3 / E5 / Business Premium | Incluent Intune et Entra ID P1 ou plus sur le cloud public |
| Office 365 E3 / E5 seuls | Ne pas confondre avec Microsoft 365 : vérifier Intune et Entra ID, compléter si absents (EMS E3/E5 ou licences séparées) |
| Services Microsoft 365 | Garder les droits Exchange Online, Teams, SharePoint, OneDrive et applications Office mobiles : Intune seul ne les licencie pas |
| Bleu | Confirmer les offres souscrites et la disponibilité des fonctionnalités dans le catalogue Bleu ; ne pas transposer les inclusions du cloud public |

## Préparer le tenant

| Domaine | Exigence |
| --- | --- |
| Applications broker | iOS : Microsoft Authenticator. Android : Portail d'entreprise installé, **sans** inscription MDM |
| Rôles humains | Administrateur Intune (ou gestionnaire d'applications), administrateur de l'accès conditionnel |
| Automatisation | Application Entra `GH-MAM-Deploy` avec les permissions Graph d'application et le consentement administrateur : voir [github-actions.md](../github-actions.md) |
| Comptes d'urgence | Deux comptes cloud-only testés, membres de `GRP-BreakGlass`, **créé avant le premier déploiement**. Le script ne le crée pas et refuse toute règle CA sans cette exclusion |
| Groupes | `GRP-MAM-Utilisateurs` et `GRP-CA-Exclusions-AuthHeritee` sont créés par le script s'ils manquent. Le premier est vide : on y ajoute le pilote |
| Identités | Comptes actifs, MFA opérationnelle, enregistrement d'appareils Entra autorisé |
| Versions | Valider les versions d'OS et d'applications prises en charge ; iOS 18.0 est le seuil du dépôt |
| Intune | `scripts/Test-MamTenant.ps1` vérifie en lecture seule qu'Intune et l'accès conditionnel répondent sur le tenant |

## Ciblage des stratégies APP

- Chaque stratégie cible **10 applications Microsoft** : Outlook, Teams, Word, Excel, PowerPoint, OneDrive, SharePoint, Edge, OneNote et Microsoft 365.
- Tous les types de gestion sont visés (pas de filtre) ; les stratégies sont affectées à `GRP-MAM-Utilisateurs`, jamais à « tous les utilisateurs ».
- Pour ajouter une application compatible, modifiez `targetApps` dans `config/app-protection/`, puis redéployez avec `update_existing`.

> **Point de contrôle.** Créer une APP, l'affecter à un groupe, la voir reçue par une application et constater la protection sont quatre étapes distinctes, à vérifier une par une.

---
[← Capacités et limites](02-capacites-et-limites.md) · [Sommaire](README.md) · [Configuration déployée →](04-configuration.md)
