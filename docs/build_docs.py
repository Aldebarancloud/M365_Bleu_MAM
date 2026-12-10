#!/usr/bin/env python3
"""
Génère docs/dossier/04-configuration.md à partir de config/ : les valeurs documentées sont
exactement celles que la branche déploie.

    python3 docs/build_docs.py

Le CI échoue si la page commitée ne correspond plus aux fichiers JSON.
"""
import glob
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'docs', 'dossier', '04-configuration.md')


def load(rel):
    with open(os.path.join(ROOT, 'config', rel), encoding='utf-8') as f:
        return json.load(f)


def duration(v):
    m = re.fullmatch(r'P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?', v or '')
    if not m:
        return v
    d, h, mi, s = (int(x or 0) for x in m.groups())
    if d:
        return '%d jours' % d
    minutes = h * 60 + mi
    if minutes:
        return ('%d min' % minutes).replace('1440 min', '1 440 min')
    return 'jamais' if not s else '%d s' % s


def yes_blocked(v, f=False):
    return ('Bloquée' if v else 'Autorisée') if f else ('Bloqué' if v else 'Autorisé')


# ------------------------------------------------------------------ protection des applications
# (clé Graph, libellé, mise en forme, durcissement possible)
APP_ROWS = [
    ('targetedAppManagementLevels', 'Type de gestion ciblé', lambda d: {'unspecified': 'Tous les types (non filtré)'}.get(d['targetedAppManagementLevels'], d['targetedAppManagementLevels']), 'Filtrer par type de gestion si une stratégie Corporate distincte existe'),
    ('dataBackupBlocked', 'Sauvegarde des données d’organisation', lambda d: yes_blocked(d['dataBackupBlocked'], True), ''),
    ('allowedOutboundDataTransferDestinations', 'Envoyer les données d’organisation à d’autres applications',
     lambda d: {'managedApps': 'Applications gérées par la stratégie', 'allApps': 'Toutes les applications', 'none': 'Aucune'}[d['allowedOutboundDataTransferDestinations']]
     + (' avec filtrage Ouvrir dans / Partager' if d.get('filterOpenInToOnlyManagedApps') else ''), 'Vérifier les exemptions'),
    ('saveAsBlocked', 'Enregistrer des copies des données d’organisation',
     lambda d: ('Bloqué, sauf ' + ' et '.join({'oneDriveForBusiness': 'OneDrive Entreprise', 'sharePoint': 'SharePoint', 'localStorage': 'stockage local'}.get(x, x) for x in d.get('allowedDataStorageLocations', []))) if d['saveAsBlocked'] else 'Autorisé', 'Exclure le stockage local'),
    ('allowedInboundDataTransferSources', 'Recevoir des données d’autres applications',
     lambda d: {'allApps': 'Toutes les applications', 'managedApps': 'Applications gérées par la stratégie', 'none': 'Aucune'}[d['allowedInboundDataTransferSources']], 'Arbitrer les imports non gérés'),
    ('allowedOutboundClipboardSharingLevel', 'Couper, copier, coller vers d’autres applications',
     lambda d: {'managedAppsWithPasteIn': 'Applications gérées par la stratégie, avec Coller dans', 'managedApps': 'Applications gérées par la stratégie',
                'allApps': 'Toutes les applications', 'blocked': 'Bloqué'}[d['allowedOutboundClipboardSharingLevel']]
     + ('' if not d.get('allowedOutboundClipboardSharingExceptionLength') else ' (exception : %d caractères)' % d['allowedOutboundClipboardSharingExceptionLength']), ''),
    ('contactSyncBlocked', 'Synchronisation avec les contacts natifs', lambda d: yes_blocked(d['contactSyncBlocked'], True), 'Bloquer sur BYOD sensible, après validation des usages'),
    ('printBlocked', 'Impression', lambda d: yes_blocked(d['printBlocked'], True), 'Bloquer sauf besoin approuvé'),
    ('managedBrowser', 'Transfert du contenu web', lambda d: {'microsoftEdge': 'Microsoft Edge'}.get(d['managedBrowser'], d['managedBrowser']) if d.get('managedBrowserToOpenLinksRequired') else 'Non restreint', ''),
    ('notificationRestriction', 'Notifications', lambda d: {'blockOrganizationalData': 'Données d’organisation masquées', 'allow': 'Autorisées', 'block': 'Bloquées'}[d['notificationRestriction']], ''),
    ('screenCaptureConfigurationState', 'Capture d’écran', lambda d: {'blocked': 'Bloquée', 'notBlocked': 'Autorisée'}.get(d['screenCaptureConfigurationState'], d['screenCaptureConfigurationState']), ''),
    ('screenCaptureBlocked', 'Capture d’écran et Google Assistant', lambda d: 'Bloqués' if d['screenCaptureBlocked'] else 'Autorisés', ''),
    ('genmojiConfigurationState', 'Genmoji', lambda d: {'blocked': 'Bloqué', 'notBlocked': 'Autorisé'}.get(d['genmojiConfigurationState'], d['genmojiConfigurationState']), 'Bloquer si données sensibles'),
    ('writingToolsConfigurationState', 'Outils de rédaction', lambda d: {'blocked': 'Bloqués', 'notBlocked': 'Autorisés'}.get(d['writingToolsConfigurationState'], d['writingToolsConfigurationState']), 'Bloquer si données sensibles'),
    ('thirdPartyKeyboardsBlocked', 'Claviers tiers', lambda d: 'Bloqués' if d['thirdPartyKeyboardsBlocked'] else 'Autorisés', 'Étudier le blocage'),
    ('keyboardsRestricted', 'Claviers approuvés', lambda d: 'Exigés' if d['keyboardsRestricted'] else 'Non requis', 'Évaluer une liste de claviers approuvés'),
    ('appDataEncryptionType', 'Chiffrement des données d’organisation', lambda d: {'whenDeviceLocked': 'Exigé (appareil verrouillé)', 'useDeviceSettings': 'Paramètres de l’appareil'}.get(d['appDataEncryptionType'], d['appDataEncryptionType']), ''),
    ('encryptAppData', 'Chiffrement des données d’organisation', lambda d: 'Exigé' if d['encryptAppData'] else 'Non exigé', ''),
    ('disableAppEncryptionIfDeviceEncryptionIsEnabled', 'Chiffrement sur appareils inscrits', lambda d: 'Non exigé' if d['disableAppEncryptionIfDeviceEncryptionIsEnabled'] else 'Exigé', ''),
    ('pinRequired', 'Code PIN d’accès',
     lambda d: ('Exigé, %s, %d caractères minimum, PIN simple %s' % ({'numeric': 'numérique', 'alphanumericAndSymbol': 'alphanumérique'}.get(d['pinCharacterSet'], d['pinCharacterSet']),
                                                                    d['minimumPinLength'], 'bloqué' if d['simplePinBlocked'] else 'autorisé')) if d['pinRequired'] else 'Non exigé',
     '6 chiffres non simples si exigence RSSI'),
    ('maximumPinRetries', 'Tentatives de PIN avant réinitialisation', lambda d: str(d['maximumPinRetries']), ''),
    ('periodBeforePinReset', 'Renouvellement du PIN', lambda d: duration(d['periodBeforePinReset']), ''),
    ('disableAppPinIfDevicePinIsSet', 'PIN d’application désactivé si un PIN appareil existe', lambda d: 'Oui' if d['disableAppPinIfDevicePinIsSet'] else 'Non', ''),
    ('fingerprintBlocked', 'Empreinte digitale', lambda d: yes_blocked(d['fingerprintBlocked'], True), ''),
    ('faceIdBlocked', 'Face ID', lambda d: yes_blocked(d['faceIdBlocked']), ''),
    ('biometricAuthenticationBlocked', 'Biométrie à la place du PIN', lambda d: yes_blocked(d['biometricAuthenticationBlocked'], True), ''),
    ('requireClass3Biometrics', 'Biométrie de classe 3', lambda d: 'Exigée' if d['requireClass3Biometrics'] else 'Non requise', 'Arbitrer selon le risque et le parc'),
    ('pinRequiredInsteadOfBiometricTimeout', 'PIN exigé à la place de la biométrie après', lambda d: duration(d['pinRequiredInsteadOfBiometricTimeout']), ''),
    ('organizationalCredentialsRequired', 'Identifiants professionnels à la place du PIN', lambda d: 'Exigés' if d['organizationalCredentialsRequired'] else 'Non', ''),
    ('periodOnlineBeforeAccessCheck', 'Revérifier les conditions d’accès après', lambda d: duration(d['periodOnlineBeforeAccessCheck']) + ' d’inactivité', ''),
    ('periodOfflineBeforeAccessCheck', 'Hors connexion : bloquer l’accès après', lambda d: duration(d['periodOfflineBeforeAccessCheck']), ''),
    ('periodOfflineBeforeWipeIsEnforced', 'Hors connexion : effacer les données après', lambda d: duration(d['periodOfflineBeforeWipeIsEnforced']), ''),
    ('appActionIfUnableToAuthenticateUser', 'Compte désactivé', lambda d: {'block': 'Accès bloqué', 'wipe': 'Données effacées'}[d['appActionIfUnableToAuthenticateUser']], ''),
    ('deviceComplianceRequired', 'Appareils jailbreakés ou rootés',
     lambda d: ({'block': 'Accès bloqué', 'wipe': 'Données effacées'}[d.get('appActionIfDeviceComplianceRequired', 'block')]) if d['deviceComplianceRequired'] else 'Autorisés', ''),
    ('minimumRequiredOsVersion', 'Version minimale de l’OS', lambda d: d['minimumRequiredOsVersion'] + ' : accès bloqué', 'Recaler sur le support éditeur et le parc'),
    ('requiredAndroidSafetyNetDeviceAttestationType', 'Verdict d’intégrité Play',
     lambda d: {'basicIntegrityAndDeviceCertification': 'Intégrité de base et de l’appareil', 'basicIntegrity': 'Intégrité de base', 'none': 'Aucun'}[d['requiredAndroidSafetyNetDeviceAttestationType']]
     + (' : accès bloqué' if d.get('appActionIfAndroidSafetyNetDeviceAttestationFailed') == 'block' else ''), 'Valider la compatibilité du parc'),
    ('appActionIfSamsungKnoxAttestationRequired', 'Attestation Samsung Knox', lambda d: {'block': 'Accès bloqué sur les appareils pris en charge', 'wipe': 'Données effacées'}.get(d['appActionIfSamsungKnoxAttestationRequired'], 'Non exigée'), 'Tester les Samsung éligibles et les autres OEM'),
]
CONSUMED = {'@odata.type', 'displayName', 'description', 'targetApps', 'assignments', 'filterOpenInToOnlyManagedApps', 'allowedDataStorageLocations',
            'allowedOutboundClipboardSharingExceptionLength', 'managedBrowserToOpenLinksRequired', 'pinCharacterSet', 'minimumPinLength', 'simplePinBlocked',
            'appActionIfDeviceComplianceRequired', 'appActionIfAndroidSafetyNetDeviceAttestationFailed', 'disableProtectionOfManagedOutboundOpenInData'}
APP_NAMES = {
    'com.microsoft.Office.Outlook': 'Outlook', 'com.microsoft.office.outlook': 'Outlook', 'com.microsoft.skype.teams': 'Teams', 'com.microsoft.teams': 'Teams',
    'com.microsoft.Office.Word': 'Word', 'com.microsoft.office.word': 'Word', 'com.microsoft.Office.Excel': 'Excel', 'com.microsoft.office.excel': 'Excel',
    'com.microsoft.Office.Powerpoint': 'PowerPoint', 'com.microsoft.office.powerpoint': 'PowerPoint', 'com.microsoft.skydrive': 'OneDrive',
    'com.microsoft.sharepoint': 'SharePoint', 'com.microsoft.msedge': 'Edge', 'com.microsoft.emmx': 'Edge', 'com.microsoft.onenote': 'OneNote',
    'com.microsoft.office.onenote': 'OneNote', 'com.microsoft.officemobile': 'Microsoft 365 (Office)', 'com.microsoft.office.officehubrow': 'Microsoft 365 (Office)',
}


def app_section(rel):
    d = load(rel)
    plat = 'iOS' if 'ios' in d['@odata.type'].lower() else 'Android'
    out = ['### %s — %s' % (d['displayName'], plat), '', d.get('description', ''), '',
           '- Fichier : [`config/%s`](../../config/%s)' % (rel, rel),
           '- Affectée à : %s' % ', '.join('`%s`' % g for g in d['assignments']['include']),
           '- Applications ciblées (%d) : %s' % (len(d['targetApps']['apps']), ', '.join(APP_NAMES.get(a, a) for a in d['targetApps']['apps'])),
           '', '| Paramètre | Valeur déployée | Durcissement possible |', '| --- | --- | --- |']
    used = set(CONSUMED)
    for key, label, fmt, hint in APP_ROWS:
        if key in d:
            out.append('| %s | %s | %s |' % (label, fmt(d), hint or '—'))
            used.add(key)
    rest = sorted(k for k in d if k not in used)
    if rest:
        out += ['', 'Autres propriétés du fichier : ' + ', '.join('`%s` = `%s`' % (k, json.dumps(d[k], ensure_ascii=False)) for k in rest)]
    return out + ['']


# ------------------------------------------------------------------ accès conditionnel
PLAT = {'iOS': 'iOS', 'android': 'Android', 'windows': 'Windows', 'macOS': 'macOS', 'linux': 'Linux', 'all': 'toutes', 'windowsPhone': 'Windows Phone'}
CLIENTS = {'all': 'tous les clients', 'mobileAppsAndDesktopClients': 'applications mobiles et clients de bureau', 'browser': 'navigateur',
           'exchangeActiveSync': 'Exchange ActiveSync', 'other': 'autres clients (authentification héritée)'}
GRANTS = {'mfa': 'exiger la MFA', 'compliantApplication': 'exiger une stratégie de protection des applications', 'block': 'bloquer',
          'approvedApplication': 'exiger une application cliente approuvée (contrôle retiré)', 'compliantDevice': 'exiger un appareil conforme'}
APPS = {'All': 'toutes les ressources', 'Office365': 'Office 365'}
REVIEW = {
    'CA-MAM-01': 'Socle MFA du tenant. Vérifier les comptes de service et les invités avant activation.',
    'CA-MAM-02': 'Cœur du MAM. Périmètre retenu : Office 365 ; l’extension à toutes les ressources sera évaluée dans un lab Intune.',
    'CA-MAM-03': 'Bloque le mail natif en ActiveSync et l’authentification héritée. Vider le groupe d’exclusion avant activation.',
    'CA-MAM-04': 'Tester les faux positifs et l’accès de secours.',
    'CA-MAM-05': 'Plateforme non autorisée sur cette branche, bloquée aussi à l’inscription Intune.',
}
STATE = {'enabledForReportingButNotEnforced': 'Rapport uniquement', 'enabled': 'Activée', 'disabled': 'Désactivée'}


def names(lst):
    res = []
    for x in lst:
        m = re.fullmatch(r'\{\{(group|user):(.+)\}\}', x)
        res.append('`%s`' % m.group(2) if m else ('tous les utilisateurs' if x == 'All' else x))
    return ', '.join(res)


def ca_row(rel):
    d = load(rel)
    c, u = d['conditions'], d['conditions']['users']
    who = names(u.get('includeUsers', []) + u.get('includeGroups', []))
    excl = u.get('excludeUsers', []) + u.get('excludeGroups', [])
    who += (' sauf ' + names(excl)) if excl else ''
    apps = ', '.join(APPS.get(a, a) for a in c['applications'].get('includeApplications', []))
    p = c.get('platforms') or {}
    plats = ''
    if p.get('includePlatforms'):
        plats = 'plateformes : ' + ', '.join(PLAT.get(x, x) for x in p['includePlatforms'])
        if p.get('excludePlatforms'):
            plats += ' sauf ' + ', '.join(PLAT.get(x, x) for x in p['excludePlatforms'])
    clients = ', '.join(CLIENTS.get(x, x) for x in c.get('clientAppTypes', []))
    g = d['grantControls']
    grant = (' ou ' if g.get('operator') == 'OR' else ' et ').join(GRANTS.get(x, x) for x in g['builtInControls'])
    cond = ' ; '.join(x for x in (who, apps, plats, clients) if x)
    code = d['displayName'].split(' ')[0]
    title = d['displayName'][len(code):].strip()
    return '| **%s** %s | %s | %s | %s | %s |' % (code, title, cond, grant, STATE.get(d.get('state'), d.get('state')), REVIEW.get(code, '—'))


ENR = {'android': 'Android administrateur d’appareil', 'androidForWork': 'Android Enterprise', 'ios': 'iOS/iPadOS', 'windows': 'Windows', 'mac': 'macOS'}


def main():
    prof_path = sorted(glob.glob(os.path.join(ROOT, 'config', 'profiles', '*.json')))[0]
    prof = json.load(open(prof_path, encoding='utf-8'))
    name = os.path.splitext(os.path.basename(prof_path))[0]
    o = ['<!-- Page générée par docs/build_docs.py à partir de config/ : ne pas modifier à la main. -->', '',
         '# 04 — Configuration déployée', '',
         'Profil **`%s`** : %s' % (name, prof.get('description', '')), '',
         'Toutes les valeurs ci-dessous sont lues dans les fichiers JSON de cette branche. La colonne « Durcissement possible » '
         'liste des options **non appliquées** par défaut, à arbitrer avec la sécurité.', '',
         '## Groupes', '', '| Groupe | Créé par le script | Rôle |', '| --- | --- | --- |']
    for g in prof.get('groups', []):
        o.append('| `%s` | %s | %s |' % (g['displayName'], 'oui, s’il est absent' if g.get('create') else 'non', g.get('description', '')))
    for g in prof.get('breakGlass', {}).get('groups', []):
        o.append('| `%s` | non : doit exister | Comptes d’urgence, ajoutés aux exclusions de chaque règle d’accès conditionnel |' % g)
    o += ['', '## Protection des applications', '']
    for rel in prof.get('appProtection', []):
        o += app_section(rel)
    o += ['## Accès conditionnel', '',
          'Le script ajoute le groupe brise-glace aux exclusions de chaque règle et refuse de créer une règle sans lui. '
          'L’état est imposé au déploiement par `-ConditionalAccessState` (ou `ca_state` dans le workflow), `ReportOnly` par défaut.', '',
          '| Règle | Conditions | Contrôle | État dans le fichier | Points de revue |', '| --- | --- | --- | --- | --- |']
    for rel in prof.get('conditionalAccess', []):
        o.append(ca_row(rel))
    o += ['', '### Socle de sécurité du tenant', '',
          '| Contrôle | Couverture par le dépôt |', '| --- | --- |',
          '| MFA pour tous (CA-BASE-MFA) | Couvert par CA-MAM-01 |',
          '| Authentification héritée (CA-BASE-LEGACY) | Couvert par CA-MAM-03, à l’échelle du tenant |',
          '| MFA renforcée des administrateurs (CA-BASE-ADMIN) | Hors dépôt : à créer séparément, authentification résistante au phishing à privilégier |',
          '| Flux device code (CA-BASE-DEVICECODE) | Hors dépôt : à bloquer si aucun usage approuvé |', '',
          '> **Report-only: Failure** pour l’exigence de protection des applications n’annonce pas forcément un futur blocage : '
          'le contrôle n’est pas appliqué en simulation. Le contrôle historique *Require approved client app* est en lecture seule '
          'depuis le 30/06/2026 ; le dépôt n’utilise que *Require app protection policy*.', '',
          '## Restrictions d’inscription', '']
    enr = prof.get('enrollmentRestrictions', [])
    if not enr:
        o.append('Aucune sur cette branche : les deux plateformes sont autorisées.')
    else:
        o += ['| Restriction | Plateforme | Effet | Affectation |', '| --- | --- | --- | --- |']
        for rel in enr:
            d = load(rel)
            r = d.get('platformRestriction', {})
            eff = 'inscription bloquée' if r.get('platformBlocked') else ('appareils personnels bloqués' if r.get('personalDeviceEnrollmentBlocked') else 'autorisée')
            aff = 'tous les utilisateurs licenciés' if d.get('assignments', {}).get('allLicensedUsers') else names(d.get('assignments', {}).get('include', []))
            o.append('| `%s` | %s | %s | %s |' % (d['displayName'], ENR.get(d.get('platformType'), d.get('platformType')), eff, aff))
    o += ['', '---', '[← Prérequis](03-prerequis.md) · [Sommaire](README.md) · [Mise en service →](05-mise-en-service.md)', '']
    with open(OUT, 'w', encoding='utf-8') as f:
        f.write('\n'.join(o))
    print('écrit :', os.path.relpath(OUT, ROOT))


if __name__ == '__main__':
    main()
