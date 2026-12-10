# Lancer le déploiement depuis GitHub

Le workflow `deploy-mam.yml` s'authentifie auprès d'Entra ID par **fédération d'identité** : GitHub émet un jeton OIDC pour le run, et Entra l'échange contre un jeton Graph. Aucun secret n'est stocké dans le dépôt. Un secret client reste possible en repli.

Les étapes 1 à 3 sont à faire **une fois par tenant**, par exemple `recette` et `production`.

## 1. Inscription d'application dans le tenant cible

Ouvrez le centre d'administration Entra (sur Bleu : `https://entra.sovcloud.fr`), puis **Inscriptions d'applications** › **Nouvelle inscription** :

- Nom : `GH-MAM-Deploy`
- Types de comptes : ce répertoire uniquement
- Pas d'URI de redirection

Ensuite, dans **Autorisations de l'API** › **Microsoft Graph** › **Autorisations d'application** :

| Permission | Usage |
| --- | --- |
| `DeviceManagementApps.ReadWrite.All` | Stratégies de protection des applications |
| `DeviceManagementServiceConfig.ReadWrite.All` | Restrictions d'inscription, état d'Intune |
| `Policy.ReadWrite.ConditionalAccess` | Règles d'accès conditionnel |
| `Policy.Read.All` | Lecture des règles existantes |
| `Application.Read.All` | Résolution des applications des règles |
| `Group.ReadWrite.All` | Création des groupes cible et d'exclusion |
| `User.Read.All` | Résolution des comptes d'urgence |

Accordez le **consentement administrateur**. Ces droits permettent de modifier l'accès conditionnel du tenant : limitez qui peut lancer le workflow (étape 3).

## 2. Identifiant fédéré GitHub

Dans l'application, ouvrez **Certificats et secrets** › **Informations d'identification fédérées** › **Ajouter**, puis choisissez le scénario *GitHub Actions* (ou *Autre émetteur*) :

| Champ | Valeur |
| --- | --- |
| Émetteur | `https://token.actions.githubusercontent.com` |
| Type d'entité | Environnement |
| Environnement | `recette` (ou `production`) |
| Audience | `api://AzureADTokenExchange` |

Sujet attendu : `repo:<organisation>/<dépôt>:environment:<environnement>`. Les dépôts créés depuis le 15 juillet 2026 peuvent utiliser un format qui contient des identifiants numériques. Le workflow affiche la valeur exacte reçue (`Jeton GitHub : sub = …`) : en cas d'erreur `AADSTS70021`, copiez-la dans l'identifiant fédéré.

> Si le cloud cible n'accepte pas l'émetteur GitHub, créez un **secret client** et enregistrez-le comme secret d'environnement `MAM_CLIENT_SECRET`. Le workflow passe alors automatiquement à l'authentification par secret.

## 3. Environnements GitHub

Dans le dépôt, ouvrez **Settings** › **Environments** › **New environment** et créez un environnement par tenant, avec ces variables (*Environment variables*) :

| Variable | Valeur |
| --- | --- |
| `MAM_TENANT_ID` | ID du tenant |
| `MAM_CLIENT_ID` | ID d'application de `GH-MAM-Deploy` |
| `MAM_CLOUD` | `Global` (Microsoft 365 public) ou `Bleu` (environnement Graph PowerShell `BleuCloud`) |
| `MAM_PROFILE` | facultatif : nom d'un profil de `config/profiles` (par défaut, celui de la branche) |

Recommandé pour `production` : **Required reviewers** (approbation avant chaque run) et **Deployment branches** limitées aux branches de scénario.

## 4. Lancer

Onglet **Actions** › **Déployer MAM sur un tenant** › **Run workflow** :

1. Dans **Use workflow from**, choisissez la branche du scénario : `main` (iOS et Android), `ios-uniquement` ou `android-uniquement`.
2. Lancez d'abord en **simulation** : le résumé du run liste ce qui serait créé.
3. Relancez en **application** avec `ReportOnly`.
4. Après analyse des journaux de connexion (onglet *Rapport uniquement*), relancez en **application** avec `Enabled` et *Réappliquer l'existant* coché pour activer les règles.
