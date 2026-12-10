<!-- Page générée par docs/build_docs.py à partir de config/ : ne pas modifier à la main. -->

# 04 — Configuration déployée

Profil **`best-practice`** : Bonnes pratiques MAM BYOD : iOS et Android autorisés sous protection des applications (niveau 2), MFA, ActiveSync et authentification héritée bloqués, plateformes non prises en charge bloquées.

Toutes les valeurs ci-dessous sont lues dans les fichiers JSON de cette branche. La colonne « Durcissement possible » liste des options **non appliquées** par défaut, à arbitrer avec la sécurité.

## Groupes

| Groupe | Créé par le script | Rôle |
| --- | --- | --- |
| `GRP-MAM-Utilisateurs` | oui, s’il est absent | Utilisateurs couverts par la protection des applications (démarrer par un pilote) |
| `GRP-CA-Exclusions-AuthHeritee` | oui, s’il est absent | Exclusions temporaires du blocage ActiveSync / authentification héritée |
| `GRP-BreakGlass` | non : doit exister | Comptes d’urgence, ajoutés aux exclusions de chaque règle d’accès conditionnel |

## Protection des applications

### APP-iOS-BYOD-Niveau2 — iOS

MAM iOS BYOD — cadre de protection des données Microsoft, niveau 2 (protection renforcée des données d'entreprise).

- Fichier : [`config/app-protection/APP-iOS-BYOD-Niveau2.json`](../../config/app-protection/APP-iOS-BYOD-Niveau2.json)
- Affectée à : `GRP-MAM-Utilisateurs`
- Applications ciblées (10) : Outlook, Teams, Word, Excel, PowerPoint, OneDrive, SharePoint, Edge, OneNote, Microsoft 365 (Office)

| Paramètre | Valeur déployée | Durcissement possible |
| --- | --- | --- |
| Type de gestion ciblé | Tous les types (non filtré) | Filtrer par type de gestion si une stratégie Corporate distincte existe |
| Sauvegarde des données d’organisation | Bloquée | — |
| Envoyer les données d’organisation à d’autres applications | Applications gérées par la stratégie avec filtrage Ouvrir dans / Partager | Vérifier les exemptions |
| Enregistrer des copies des données d’organisation | Bloqué, sauf OneDrive Entreprise et SharePoint | Exclure le stockage local |
| Recevoir des données d’autres applications | Toutes les applications | Arbitrer les imports non gérés |
| Couper, copier, coller vers d’autres applications | Applications gérées par la stratégie, avec Coller dans | — |
| Synchronisation avec les contacts natifs | Autorisée | Bloquer sur BYOD sensible, après validation des usages |
| Impression | Autorisée | Bloquer sauf besoin approuvé |
| Transfert du contenu web | Microsoft Edge | — |
| Notifications | Données d’organisation masquées | — |
| Capture d’écran | Bloquée | — |
| Genmoji | Autorisé | Bloquer si données sensibles |
| Outils de rédaction | Autorisés | Bloquer si données sensibles |
| Claviers tiers | Autorisés | Étudier le blocage |
| Chiffrement des données d’organisation | Exigé (appareil verrouillé) | — |
| Code PIN d’accès | Exigé, numérique, 4 caractères minimum, PIN simple autorisé | 6 chiffres non simples si exigence RSSI |
| Tentatives de PIN avant réinitialisation | 5 | — |
| Renouvellement du PIN | jamais | — |
| PIN d’application désactivé si un PIN appareil existe | Non | — |
| Empreinte digitale | Autorisée | — |
| Face ID | Autorisé | — |
| PIN exigé à la place de la biométrie après | 30 min | — |
| Identifiants professionnels à la place du PIN | Non | — |
| Revérifier les conditions d’accès après | 30 min d’inactivité | — |
| Hors connexion : bloquer l’accès après | 1 440 min | — |
| Hors connexion : effacer les données après | 90 jours | — |
| Compte désactivé | Accès bloqué | — |
| Appareils jailbreakés ou rootés | Accès bloqué | — |
| Version minimale de l’OS | 18.0 : accès bloqué | Recaler sur le support éditeur et le parc |

### APP-Android-BYOD-Niveau2 — Android

MAM Android BYOD — cadre de protection des données Microsoft, niveau 2 (protection renforcée des données d'entreprise).

- Fichier : [`config/app-protection/APP-Android-BYOD-Niveau2.json`](../../config/app-protection/APP-Android-BYOD-Niveau2.json)
- Affectée à : `GRP-MAM-Utilisateurs`
- Applications ciblées (10) : Outlook, Teams, Word, Excel, PowerPoint, OneDrive, SharePoint, Edge, OneNote, Microsoft 365 (Office)

| Paramètre | Valeur déployée | Durcissement possible |
| --- | --- | --- |
| Type de gestion ciblé | Tous les types (non filtré) | Filtrer par type de gestion si une stratégie Corporate distincte existe |
| Sauvegarde des données d’organisation | Bloquée | — |
| Envoyer les données d’organisation à d’autres applications | Applications gérées par la stratégie | Vérifier les exemptions |
| Enregistrer des copies des données d’organisation | Bloqué, sauf OneDrive Entreprise et SharePoint | Exclure le stockage local |
| Recevoir des données d’autres applications | Toutes les applications | Arbitrer les imports non gérés |
| Couper, copier, coller vers d’autres applications | Applications gérées par la stratégie, avec Coller dans | — |
| Synchronisation avec les contacts natifs | Autorisée | Bloquer sur BYOD sensible, après validation des usages |
| Impression | Autorisée | Bloquer sauf besoin approuvé |
| Transfert du contenu web | Microsoft Edge | — |
| Notifications | Données d’organisation masquées | — |
| Capture d’écran et Google Assistant | Bloqués | — |
| Claviers approuvés | Non requis | Évaluer une liste de claviers approuvés |
| Chiffrement des données d’organisation | Exigé | — |
| Chiffrement sur appareils inscrits | Exigé | — |
| Code PIN d’accès | Exigé, numérique, 4 caractères minimum, PIN simple autorisé | 6 chiffres non simples si exigence RSSI |
| Tentatives de PIN avant réinitialisation | 5 | — |
| Renouvellement du PIN | jamais | — |
| PIN d’application désactivé si un PIN appareil existe | Non | — |
| Empreinte digitale | Autorisée | — |
| Biométrie à la place du PIN | Autorisée | — |
| Biométrie de classe 3 | Non requise | Arbitrer selon le risque et le parc |
| PIN exigé à la place de la biométrie après | 30 min | — |
| Identifiants professionnels à la place du PIN | Non | — |
| Revérifier les conditions d’accès après | 30 min d’inactivité | — |
| Hors connexion : bloquer l’accès après | 1 440 min | — |
| Hors connexion : effacer les données après | 90 jours | — |
| Compte désactivé | Accès bloqué | — |
| Appareils jailbreakés ou rootés | Accès bloqué | — |
| Verdict d’intégrité Play | Intégrité de base et de l’appareil : accès bloqué | Valider la compatibilité du parc |
| Attestation Samsung Knox | Accès bloqué sur les appareils pris en charge | Tester les Samsung éligibles et les autres OEM |

## Accès conditionnel

Le script ajoute le groupe brise-glace aux exclusions de chaque règle et refuse de créer une règle sans lui. L’état est imposé au déploiement par `-ConditionalAccessState` (ou `ca_state` dans le workflow), `ReportOnly` par défaut.

| Règle | Conditions | Contrôle | État dans le fichier | Points de revue |
| --- | --- | --- | --- | --- |
| **CA-MAM-01** Tous les utilisateurs : exiger la MFA | tous les utilisateurs ; toutes les ressources ; tous les clients | exiger la MFA | Rapport uniquement | Socle MFA du tenant. Vérifier les comptes de service et les invités avant activation. |
| **CA-MAM-02** Mobiles (iOS et Android) : exiger une stratégie de protection des applications | `GRP-MAM-Utilisateurs` ; Office 365 ; plateformes : iOS, Android ; applications mobiles et clients de bureau, navigateur | exiger une stratégie de protection des applications | Rapport uniquement | Cœur du MAM. Périmètre retenu : Office 365 ; l’extension à toutes les ressources sera évaluée dans un lab Intune. |
| **CA-MAM-03** Bloquer Exchange ActiveSync et l'authentification héritée | tous les utilisateurs sauf `GRP-CA-Exclusions-AuthHeritee` ; toutes les ressources ; Exchange ActiveSync, autres clients (authentification héritée) | bloquer | Rapport uniquement | Bloque le mail natif en ActiveSync et l’authentification héritée. Vider le groupe d’exclusion avant activation. |
| **CA-MAM-04** Plateformes non prises en charge : bloquer | `GRP-MAM-Utilisateurs` ; toutes les ressources ; plateformes : toutes sauf iOS, Android, Windows, macOS, Linux ; tous les clients | bloquer | Rapport uniquement | Tester les faux positifs et l’accès de secours. |

### Socle de sécurité du tenant

| Contrôle | Couverture par le dépôt |
| --- | --- |
| MFA pour tous (CA-BASE-MFA) | Couvert par CA-MAM-01 |
| Authentification héritée (CA-BASE-LEGACY) | Couvert par CA-MAM-03, à l’échelle du tenant |
| MFA renforcée des administrateurs (CA-BASE-ADMIN) | Hors dépôt : à créer séparément, authentification résistante au phishing à privilégier |
| Flux device code (CA-BASE-DEVICECODE) | Hors dépôt : à bloquer si aucun usage approuvé |

> **Report-only: Failure** pour l’exigence de protection des applications n’annonce pas forcément un futur blocage : le contrôle n’est pas appliqué en simulation. Le contrôle historique *Require approved client app* est en lecture seule depuis le 30/06/2026 ; le dépôt n’utilise que *Require app protection policy*.

## Restrictions d’inscription

Aucune sur cette branche : les deux plateformes sont autorisées.

---
[← Prérequis](03-prerequis.md) · [Sommaire](README.md) · [Mise en service →](05-mise-en-service.md)
