# 06 — Recette

À exécuter sur iOS et Android avec des comptes licenciés et membres de `GRP-MAM-Utilisateurs`. Aucune réussite n'est présumée. Copiez ce tableau dans votre cahier de recette.

| ID | Test | Résultat attendu | Phase | iOS | Android |
| --- | --- | --- | --- | :-: | :-: |
| T01 | Broker absent / connexion | Invitation à installer le broker ; Portail d'entreprise Android installé sans MDM | CA active | | |
| T02 | Connexion + PIN | APP reçue ; PIN ou biométrie selon les paramètres | APP | | |
| T03 | Identité et état MAM | Appareil « Entra registered » ; MDM : aucun ; rapport APP correct | APP / CA | | |
| T04 | Professionnel vers Notes / WhatsApp | Collage refusé ; compte personnel intact | APP | | |
| T05 | Professionnel vers Word / Teams | Transfert autorisé dans le contexte professionnel protégé | APP | | |
| T06 | Pièce jointe vers Fichiers / Drive | Refus ; OneDrive et SharePoint professionnels autorisés | APP | | |
| T07 | Lien depuis Outlook | Ouverture dans Edge, contexte professionnel | APP | | |
| T08 | Capture et partage d'écran | Bloqués selon la plateforme et le SDK ; tester Teams iOS | APP | | |
| T09 | Mail natif / Gmail | Refus effectif avec CA-MAM-02 et CA-MAM-03 actives ; journal détaillé | CA active | | |
| T10 | Safari / Chrome face à Edge | Refus des clients non éligibles ; Edge professionnel accepté | CA active | | |
| T11 | Impression / contacts natifs | Autorisés dans la configuration du dépôt ; résultat conforme à la cible arbitrée | APP | | |
| T12 | OS / intégrité / hors connexion | Blocage ou remédiation conformes aux conditions (iOS 18.0, 1 440 min, 90 jours) | APP | | |
| T13 | Effacement sélectif | Statut confirmé ; données professionnelles retirées, personnelles intactes | APP | | |
| T14 | Corporate / accès de secours | Pas de blocage inattendu ; comptes brise-glace fonctionnels | CA active | | |
| T15 | Compte personnel / brouillon | Frontières multi-identité respectées ; données non reconnues comme professionnelles identifiées | APP | | |

Pour chaque test : statut OK / KO / N.A., version de l'OS et de l'application, compte, date UTC, référence de capture ou ID de corrélation.

Pour le hors connexion, utiliser une APP de recette avec un délai réduit ou attendre le délai configuré ; un test raccourci ne prouve pas le délai réel.

---
[← Mise en service](05-mise-en-service.md) · [Sommaire](README.md) · [Exploitation et Bleu →](07-exploitation-et-bleu.md)
