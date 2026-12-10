# 02 — Capacités et limites

## Ce que le MAM permet

Sous réserve de la prise en charge par les applications, du SDK Intune et de la stratégie effective.

| Capacité | Effet attendu | iOS | Android |
| --- | --- | :-: | :-: |
| PIN / biométrie | Protège le contexte professionnel ; nouvelle demande selon la temporisation | Oui | Oui |
| Copier / coller | Sortie vers une application non protégée bloquée ; transfert entre applications protégées selon les règles | Oui | Oui |
| Enregistrer / partager | Destinations limitées (OneDrive Entreprise, SharePoint) | Oui | Oui |
| Filtrage du menu Partager | Filtre Ouvrir dans / Partager des applications compatibles | Oui | Non¹ |
| Sauvegarde | Blocage de la sauvegarde des données professionnelles | Oui | Oui |
| Liens web | Ouverture dans Edge avec le contexte professionnel | Oui | Oui |
| Notifications | Masquage du contenu professionnel | Oui | Oui |
| Captures / enregistrement | Blocage selon le SDK ; iOS inclut partage et recopie d'écran pris en charge ; Android inclut Google Assistant | Oui | Oui |
| Impression | Blocage possible, selon les usages autorisés | Oui | Oui |
| Chiffrement | Protection des données d'organisation dans les applications compatibles | Oui | Oui |
| Lancement conditionnel | Blocage ou effacement selon l'OS, l'intégrité, le compte, la durée hors connexion | Oui | Oui |
| Effacement sélectif | Retrait des données professionnelles des applications ciblées, sans réinitialiser le téléphone | Oui | Oui |
| Identité de l'appareil | Objet Entra « registered » via le broker, distinct de l'inventaire MDM | Oui | Oui |

¹ Android ne propose pas le même filtrage d'interface ; les règles de transfert de données restent appliquées. Aucune protection logicielle n'empêche de photographier l'écran avec un autre appareil.

## Frontière de responsabilité

Le MAM protège des données dans des applications ; le MDM administre le téléphone.

| Limite | Conséquence | Mesure |
| --- | --- | --- |
| Gestion du terminal | Pas de configuration Wi-Fi/VPN, de certificats, d'inventaire matériel ni de PIN global imposé | MDM si ces fonctions sont nécessaires |
| Conformité appareil | Un BYOD non inscrit ne satisfait pas « appareil conforme » | Utiliser les APP et le lancement conditionnel ; séparer les stratégies Corporate |
| Clients non compatibles | Mail natif, Gmail, Safari, Chrome ne sont pas protégés comme Outlook et Edge | CA-MAM-02 et CA-MAM-03 ; tester chaque chemin en recette |
| Comptes personnels | Coexistence possible dans les applications multi-identité | Isolation des contextes ; vérifier en recette (T15) |
| Données hors contexte | Nouveaux documents non reconnus comme professionnels, destinations exemptées, partage externe | Recette dédiée ; compléter par Purview, gouvernance et sensibilisation |
| Perte / vol | Pas d'effacement complet ; téléphone parfois hors ligne | Révoquer les sessions, demander l'effacement sélectif et suivre son statut |
| Photo externe | Un autre appareil peut photographier l'écran | Risque résiduel ; classification et restriction selon la sensibilité |
| Applications / licences | Une application ou un utilisateur non éligible échoue au contrôle APP | Valider le SDK, la licence et les affectations avant activation |

## Segmentation proposée

| Profil | Protection |
| --- | --- |
| BYOD non géré | APP niveau 2 + règle CA exigeant l'APP ; aucune exigence de conformité MDM (ce dépôt) |
| Corporate géré | MDM + conformité + APP selon le risque ; règles CA conçues séparément |
| Population sensible | APP renforcée ou MDM obligatoire ; accès interdit si le risque BYOD est inacceptable |

---
[← Architecture](01-architecture.md) · [Sommaire](README.md) · [Prérequis →](03-prerequis.md)
