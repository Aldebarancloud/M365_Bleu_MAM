# Schémas d'architecture

| Fichier | Contenu |
| --- | --- |
| `architecture-depot.drawio` / `.svg` | Fonctionnement du dépôt : branches et scénarios, bouton Run workflow, CI, tenants de recette et de production |
| `architecture-deploiement.drawio` / `.svg` | Déploiement automatisé : GitHub Actions ou poste d'administration → Entra ID → Microsoft Graph → tenant |
| `architecture-acces-byod.drawio` / `.svg` | Flux d'accès d'un appareil personnel selon le scénario de la branche |

Les fichiers `.drawio` s'ouvrent dans draw.io (app.diagrams.net, application de bureau ou extension VS Code) ; les icônes Microsoft y sont intégrées.
Les `.svg` sont les aperçus affichés dans le README.

Pour régénérer les schémas après une modification de `build_diagrams.py` ou du profil :

```bash
python3 docs/architecture/build_diagrams.py
```

Le CI vérifie que les schémas commités correspondent au profil de la branche, et le script échoue si une étiquette de flèche chevauche la bordure d'un cadre.
