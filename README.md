# M365_Bleu_MAM — iOS uniquement, Android bloqué

Déploiement automatisé par **Microsoft Graph** d'une configuration **MAM BYOD** (protection des applications Intune sans inscription des appareils) et de l'**accès conditionnel** associé, sur Microsoft 365 public ou sur **Bleu** (cloud de confiance).

## Branches

| Branche | Scénario | Profil |
| --- | --- | --- |
| `main` | Bonnes pratiques : **iOS et Android** autorisés sous protection des applications | `best-practice` |
| `ios-uniquement` | **iOS** autorisé, Android bloqué (accès et inscription) | `ios-uniquement` |
| `android-uniquement` | **Android** autorisé, iOS bloqué (accès et inscription) | `android-uniquement` |

Cette branche déploie le profil **`ios-uniquement`**.

## Documentation

Le **[dossier d'architecture](docs/dossier/README.md)** explique ce que le dépôt déploie et pourquoi :

| Page | Pour |
| --- | --- |
| [Architecture](docs/dossier/01-architecture.md) | comprendre les flux entre téléphone, Entra ID, Intune et Microsoft 365 |
| [Capacités et limites](docs/dossier/02-capacites-et-limites.md) | savoir ce que le MAM protège, et ce qu'il ne fait pas |
| [Prérequis](docs/dossier/03-prerequis.md) | préparer licences, rôles, groupes et comptes d'urgence |
| [Configuration déployée](docs/dossier/04-configuration.md) | lire chaque valeur des stratégies et des règles, générée depuis `config/` |
| [Mise en service](docs/dossier/05-mise-en-service.md) | dérouler simulation, observation, activation et retour arrière |
| [Recette](docs/dossier/06-recette.md) | tester iOS et Android (T01 à T15) |
| [Exploitation et Bleu](docs/dossier/07-exploitation-et-bleu.md) | gérer les incidents et valider Bleu |

## Ce qui est déployé

| Élément | Contenu |
| --- | --- |
| Plateformes autorisées | iOS |
| Groupes | `GRP-MAM-Utilisateurs` (cible, à alimenter par vagues), `GRP-CA-Exclusions-AuthHeritee` (exclusions temporaires) ; `GRP-BreakGlass` doit exister |
| Protection des applications | APP-iOS-BYOD-Niveau2 |
| Accès conditionnel | CA-MAM-01 MFA (tous) · CA-MAM-02 iOS : protection des applications exigée · CA-MAM-03 ActiveSync et authentification héritée bloqués · CA-MAM-04 plateformes non prises en charge bloquées · CA-MAM-05 Android bloqué |
| Plateforme bloquée | Android (CA-MAM-05, tous les utilisateurs sauf brise-glace) |
| Restrictions d'inscription | Android administrateur d'appareils et Android Enterprise bloqués |

Les stratégies de protection suivent le **cadre de protection des données Microsoft, niveau 2** :
- code PIN de 4 chiffres ; Face ID, Touch ID ou biométrie autorisés ;
- copier-coller limité aux applications gérées, collage entrant autorisé ;
- enregistrement limité à OneDrive et SharePoint, sauvegarde bloquée ;
- liens ouverts dans Edge, notifications masquées, **capture d'écran bloquée** ;
- appareils jailbreakés ou rootés bloqués, iOS 18.0 minimum ;
- Play Integrity (intégrité de base et de l'appareil) et Samsung Knox sur Android ;
- accès revérifié toutes les 30 minutes ; effacement après 90 jours hors connexion.

Tous les paramètres sont dans [`config/app-protection`](config/app-protection) et s'ajustent dans les fichiers JSON.

## Architecture

![Fonctionnement du dépôt](docs/architecture/architecture-depot.svg)

![Architecture de déploiement](docs/architecture/architecture-deploiement.svg)

![Flux d'accès BYOD](docs/architecture/architecture-acces-byod.svg)

Sources modifiables dans draw.io : [`docs/architecture/*.drawio`](docs/architecture), avec les icônes officielles Microsoft intégrées.

## Garde-fous

- **Simulation par défaut** : rien n'est écrit sans `-Apply` (ou le mode `application` du workflow).
- **Rapport uniquement** : les règles d'accès conditionnel sont créées en « Rapport uniquement », sauf demande explicite (`-ConditionalAccessState Enabled`).
- **Comptes d'urgence** : les groupes ou comptes `breakGlass` du profil sont ajoutés aux exclusions de **chaque** règle. Une règle est refusée si aucun n'est trouvé dans le tenant.
- **Intune indisponible** : si les API Intune répondent « non autorisé », les stratégies Intune sont ignorées. Une règle qui exige la protection des applications reste alors en rapport uniquement.
- **Idempotent** : un objet existant (même nom) n'est pas modifié, sauf avec `-UpdateExisting`.
- Les stratégies de protection ne sont jamais affectées à « tous les utilisateurs » : un groupe est obligatoire.

## Utilisation en ligne de commande

Prérequis : PowerShell 7.2 ou plus récent, et le module `Microsoft.Graph.Authentication` **2.36.1 ou plus récent** pour les modes `Existing` et `Interactive` (il intègre l'environnement `BleuCloud`).

```powershell
# 1. Vérifier le tenant (lecture seule)
./scripts/Test-MamTenant.ps1 -TenantId <tenant-id> -Cloud Bleu -Auth Existing

# 2. Simuler le déploiement depuis un poste déjà connecté à Graph
./scripts/Deploy-Mam.ps1 -ProfileName ios-uniquement -TenantId <tenant-id> -Cloud Bleu -Auth Existing

# 3. Appliquer (règles en rapport uniquement)
./scripts/Deploy-Mam.ps1 -ProfileName ios-uniquement -TenantId <tenant-id> -Cloud Bleu -Auth Existing -Apply
```

`-Cloud` : `Global` (Microsoft 365 public) ou `Bleu` (synonyme accepté : `BleuCloud`).

Sur Bleu, la session Graph s'ouvre avec l'environnement **`BleuCloud`** et une application inscrite dans le tenant : l'application Microsoft Graph PowerShell par défaut n'y est pas disponible.

```powershell
# Session réutilisée ensuite par -Auth Existing
Connect-MgGraph -Environment BleuCloud -TenantId <tenant-id> -ClientId <application-id>
```

En mode `Existing`, le script vérifie que la session ouverte vise bien le cloud demandé. En mode `Interactive` sur Bleu, `-ClientId` est obligatoire.

Modes d'authentification (`-Auth`) :
- `Existing` : session `Connect-MgGraph` déjà ouverte ;
- `Interactive` ;
- `ClientSecret` ;
- `FederatedGitHub` : GitHub Actions, sans secret ;
- `AccessToken`.

### Reprendre la configuration d'un autre tenant

```powershell
# Export en lecture seule (préfixes APP- et CA-)
./scripts/Export-MamConfig.ps1 -TenantId <tenant-source> -Cloud Global -Auth Interactive -OutputPath ./config/exports/source

# Compléter breakGlass dans le profil exporté, puis déployer
./scripts/Deploy-Mam.ps1 -ProfileName ./config/exports/source/profiles/export.json -TenantId <tenant-cible> -Cloud Bleu -Auth Existing
```

L'export remplace les identifiants de groupes et d'utilisateurs par des marqueurs `{{group:Nom}}` / `{{user:UPN}}`, qui sont résolus sur le tenant cible. Le dossier `config/exports/` est exclu du dépôt (`.gitignore`).

## Bouton « Run workflow » sur GitHub

Onglet **Actions** › **Déployer MAM sur un tenant** › **Run workflow**, puis choisissez :

| Champ | Valeurs |
| --- | --- |
| Use workflow from | branche du scénario : `main`, `ios-uniquement`, `android-uniquement` |
| Tenant cible | `recette`, `production` (environnements GitHub) |
| Mode | `simulation` (par défaut) ou `application` |
| État des règles | `ReportOnly` (par défaut), `Disabled`, `Enabled` |
| Réappliquer l'existant | non (par défaut) ou oui |

Les tests s'exécutent d'abord. Le déploiement se lance ensuite dans l'environnement GitHub choisi, avec une approbation possible avant l'exécution. Le rapport apparaît dans le résumé du run et en artefact.

Pour la mise en place (inscription d'application, permissions Graph, fédération d'identité, environnements), voir [docs/github-actions.md](docs/github-actions.md).

## Tests

```powershell
pwsh ./tests/Invoke-OfflineSmokeTest.ps1      # sans dépendance : faux tenant Graph en mémoire
Invoke-Pester ./tests                         # mêmes vérifications sous Pester (exécutées aussi par le CI)
```

Les vérifications dépendent du profil de la branche :
- chaque plateforme autorisée a sa stratégie de protection et la règle qui l'exige ;
- chaque plateforme non autorisée est bloquée à l'accès et à l'inscription ;
- toutes les règles sont en rapport uniquement et excluent les comptes d'urgence ;
- la configuration ne contient aucun identifiant de tenant ;
- un second passage n'écrit rien ;
- un export redéployé reproduit la même configuration.

## Points d'attention

- **Bleu** :
  - environnement Graph PowerShell : `BleuCloud` ;
  - Graph répond sur `https://graph.svc.sovcloud.fr` ;
  - l'authentification se fait sur `https://login.sovcloud-identity.fr` ;
  - la console Intune est `https://intune.sovcloud.fr`.

  Vérifiez avec `Test-MamTenant.ps1` qu'Intune est activé sur le tenant avant de déployer les stratégies de protection.
- Les stratégies de protection utilisent l'API Graph **beta** : c'est la seule qui expose la capture d'écran iOS, Genmoji et les Outils de rédaction.
- Les applications ciblées sont listées explicitement (10 par plateforme).
- Commencez par un pilote : `GRP-MAM-Utilisateurs` ne contient personne à la création.

## Arborescence

```
config/
  profiles/             profil de la branche
  app-protection/       stratégies de protection des applications
  conditional-access/   règles CA-MAM-*
  enrollment/           restrictions d'inscription (branches mono-plateforme)
scripts/                Deploy-Mam.ps1, Export-MamConfig.ps1, Test-MamTenant.ps1
src/MamDeploy/          module PowerShell (appels Graph, résolution, garde-fous, rapport)
tests/                  vérifications communes, faux tenant Graph, Pester, test hors ligne
.github/workflows/      deploy-mam.yml (bouton), ci.yml
docs/                   dossier/ (dossier d'architecture), github-actions.md, architecture/ (schémas draw.io et SVG)
```
