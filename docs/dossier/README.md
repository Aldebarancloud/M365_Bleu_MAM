# Dossier d'architecture MAM BYOD

Ce dossier explique **ce que le dépôt déploie et pourquoi** : protéger les données professionnelles sur des téléphones personnels (BYOD) avec Microsoft Intune MAM, sans inscrire les appareils.

> **Décision d'architecture.** MAM sans inscription MDM pour les usages mobiles courants. Microsoft Entra ID contrôle l'accès aux ressources ; Microsoft Intune applique les protections dans les applications compatibles. Les téléphones restent personnels.

Le code fait foi : la page [04 — Configuration déployée](04-configuration.md) est générée à partir des fichiers `config/` de la branche, et le CI vérifie qu'elle est à jour.

| Page | Contenu |
| --- | --- |
| [01 — Architecture](01-architecture.md) | Architecture cible (HLD), évaluation de l'accès (LLD), flux et dépendances |
| [02 — Capacités et limites](02-capacites-et-limites.md) | Ce que le MAM protège, ce qu'il ne fait pas, segmentation |
| [03 — Prérequis](03-prerequis.md) | Licences, rôles, groupes, comptes d'urgence, applications ciblées |
| [04 — Configuration déployée](04-configuration.md) | Valeurs exactes des stratégies de protection et des règles d'accès conditionnel (page générée) |
| [05 — Mise en service](05-mise-en-service.md) | Déploiement par étapes avec le bouton Run workflow, activation et retour arrière |
| [06 — Recette](06-recette.md) | Matrice de tests iOS et Android |
| [07 — Exploitation et Bleu](07-exploitation-et-bleu.md) | Gestes RUN, incidents, points à confirmer sur Bleu |
| [Références](references.md) | Documentation Microsoft Learn |

Les schémas propres au dépôt (fonctionnement, déploiement Graph, accès BYOD) sont dans [`docs/architecture`](../architecture).

## Vocabulaire

| Terme | Sens |
| --- | --- |
| MAM | Mobile Application Management : protection des données dans les applications, sans gérer le téléphone |
| MDM | Mobile Device Management : gestion complète du téléphone (non utilisée ici) |
| APP | App Protection Policy : stratégie de protection des applications Intune |
| CA | Conditional Access : règle d'accès conditionnel Microsoft Entra |
| Broker | Application qui enregistre le téléphone dans Entra ID : Authenticator sur iOS, Portail d'entreprise sur Android |
| Brise-glace | Compte d'urgence exclu des règles bloquantes, pour ne jamais perdre l'accès au tenant |
| Rapport uniquement | Mode simulation d'une règle CA : elle est évaluée et journalisée, mais rien n'est bloqué |
| OIDC | OpenID Connect : fédération d'identité entre GitHub et Entra ID, sans secret stocké |
