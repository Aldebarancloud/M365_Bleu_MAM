# 05 — Mise en service et retour arrière

Déploiement par étapes, avec une décision GO / NO GO avant toute activation.

![Cycle de déploiement, recette et retour arrière](images/cycle-mise-en-service.png)

## Séquence

| Étape | Action | Avec le dépôt |
| --- | --- | --- |
| 1. Préparer | Licences, comptes d'urgence, MFA, fenêtre de changement ; documenter les affectations et exceptions existantes | `Test-MamTenant.ps1` (lecture seule) ; `Export-MamConfig.ps1` pour sauvegarder les APP et règles CA existantes |
| 2. Simuler | Voir ce qui serait créé, sans rien écrire | Run workflow : `mode = simulation` |
| 3. Déployer en observation | Groupes, APP et règles CA en Rapport uniquement | Run workflow : `mode = application`, `ca_state = ReportOnly` |
| 4. Observer | Réception des APP, journaux de connexion, What If. Sept jours proposés, à ajuster ; ce n'est pas un GO automatique | Rapport du workflow en artefact |
| 5. Basculer le socle | Désactiver les paramètres de sécurité par défaut dans la fenêtre approuvée, puis activer aussitôt le socle CA | CA-MAM-01 et CA-MAM-03 couvrent la MFA et l'authentification héritée |
| 6. Activer et tester | Activer, puis rejouer les tests positifs et négatifs sur iOS et Android avec de nouvelles sessions | Run workflow : `ca_state = Enabled`, `update_existing = true` |
| 7. Étendre | GO après recette et accord sécurité / RUN : ajouter des vagues d'utilisateurs | Membres de `GRP-MAM-Utilisateurs` |

> **Attention à l'activation.** Le workflow applique **le même état à toutes les règles** de la branche. CA-MAM-01 (MFA) et CA-MAM-03 (authentification héritée) visent **tous les utilisateurs**, pas seulement le pilote. Pour activer règle par règle, utilisez la console Entra.

## Retour arrière

| Situation | Geste |
| --- | --- |
| Règle CA bloquante en incident | Relancer le workflow avec `ca_state = ReportOnly` et `update_existing = true`, ou passer la règle en Rapport uniquement / Désactivée dans la console. Conserver le socle MFA |
| APP inadaptée | Corriger le fichier JSON et redéployer avec `update_existing = true` ; vérifier la propagation (check-in des applications) |
| Restaurer l'état antérieur | Redéployer l'export réalisé à l'étape 1 (`Deploy-Mam.ps1 -ProfileName <export>`) |

`update_existing = true` réapplique **toute** la configuration de la branche aux objets existants (APP et règles CA).

---
[← Configuration déployée](04-configuration.md) · [Sommaire](README.md) · [Recette →](06-recette.md)
