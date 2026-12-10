# 01 — Architecture

## Architecture logique cible (HLD)

Séparation des plans identité, protection et accès aux données.

![Architecture MAM sans inscription : flux logiques et frontières de protection](images/hld-mam-sans-inscription.png)

Principes de conception :

- L'enregistrement dans Microsoft Entra ID donne une identité à l'appareil. Il ne le rend **ni conforme, ni géré** par Intune MDM.
- Les stratégies de protection (APP) suivent l'identité professionnelle dans les applications ciblées. Les données personnelles ne sont pas placées sous gestion MAM.
- Les applications accèdent directement aux services Microsoft 365 : Intune n'est pas un proxy des flux métier.
- Les règles d'accès conditionnel s'appliquent aux demandes d'accès aux ressources ciblées, lorsqu'elles sont activées. Les contrôles APP s'appliquent dans l'application.

## Évaluation de l'accès et des APP (LLD)

Vue logique de décision, et non un diagramme réseau ou l'ordre exact des échanges de jetons.

![Accès à Microsoft 365, remédiation et mode Rapport uniquement](images/lld-evaluation-acces.png)

La traduction de cette logique en règles concrètes est décrite dans [04 — Configuration déployée](04-configuration.md) et illustrée par le schéma [accès BYOD](../architecture/architecture-acces-byod.svg).

## Flux et dépendances

| Flux | Rôle / contrôle |
| --- | --- |
| Application → broker / Entra ID | Authentification moderne, MFA selon les règles CA, enregistrement et identité de l'appareil |
| Application → Intune | Récupération de la stratégie APP, contrôles et check-in ; effacement sélectif traité côté application |
| Application → Microsoft 365 | Accès aux données métier si les contrôles d'accès sont satisfaits ; HTTPS/TLS |
| Entra ID / Intune → RUN | Journaux de connexion, état des APP, statut des demandes d'effacement |
| Dépôt → Microsoft Graph | Administration uniquement : création des groupes, APP, règles CA et restrictions d'inscription |

Points de terminaison d'administration utilisés par le dépôt :

| Cloud | Environnement Graph PowerShell | Graph | Authentification |
| --- | --- | --- | --- |
| Global | `Global` | `https://graph.microsoft.com` | `https://login.microsoftonline.com` |
| Bleu | `BleuCloud` | `https://graph.svc.sovcloud.fr` | `https://login.sovcloud-identity.fr` |

Sur Bleu, `Connect-MgGraph -Environment BleuCloud` exige une application inscrite dans le tenant (`-ClientId`) et le module Microsoft.Graph.Authentication 2.36.1 ou plus récent.

Pour un LLD réseau de production, confirmer sur les référentiels du fournisseur les URL et endpoints applicatifs du cloud cible, les proxys, le DNS, le TLS et les flux sortants.

---
[Sommaire](README.md) · [Capacités et limites →](02-capacites-et-limites.md)
