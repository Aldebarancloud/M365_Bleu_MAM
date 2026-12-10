#!/usr/bin/env python3
"""
Génère les schémas d'architecture au format draw.io (.drawio, modifiable) et leur aperçu SVG (README).

Les icônes sont les icônes officielles Microsoft Azure / Intune de la bibliothèque draw.io
(dossier icons/, issues de github.com/jgraph/drawio, img/lib/azure2). Elles sont intégrées
dans les fichiers : les schémas s'affichent sans accès réseau.

    python3 docs/architecture/build_diagrams.py            # scénario lu dans config/profiles
    python3 docs/architecture/build_diagrams.py --scenario ios
"""
import argparse, base64, glob, html, json, os, re
from xml.sax.saxutils import escape

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ICONS = os.path.join(HERE, 'icons')

FONT = "Segoe UI, Helvetica, Arial, sans-serif"
C = dict(text='#1B1F24', sub='#5A626E', line='#8A94A6', ok='#1E7F3E', ko='#C9302C', policy='#6B4FBB',
         cont_fill='#F7F8FA', cont_stroke='#D5DAE1', box_fill='#EEF4FF', box_stroke='#9DB8F2',
         ext_fill='#F2F4F7', ext_stroke='#B8C0CC', note_fill='#FFF9DB', note_stroke='#E9D58A',
         bar_fill='#0078D4', ko_fill='#FDECEC', ko_stroke='#EBA3A3')


def icon_b64(name):
    with open(os.path.join(ICONS, name), 'rb') as f:
        return base64.b64encode(f.read()).decode()


class Diagram:
    def __init__(self, name, title, width, height):
        self.name, self.title, self.w, self.h = name, title, width, height
        self.cells, self.edges = [], []

    # ---- formes -------------------------------------------------------------------------
    def add(self, id, kind, x, y, w, h, label='', sub='', parent=None, icon=None, **kw):
        self.cells.append(dict(id=id, kind=kind, x=x, y=y, w=w, h=h, label=label, sub=sub,
                               parent=parent, icon=icon, **kw))
        return id

    def edge(self, id, src, dst, label='', color=None, dashed=False, s=(1, .5), t=(0, .5), via=None, sd=(0, 0), td=(0, 0), lx=None, ly=None):
        """lx / ly : abscisse (segment horizontal) ou ordonnée (segment vertical) du centre de l'étiquette,
        pour la placer dans l'espace entre deux cadres plutôt que sur une bordure."""
        self.edges.append(dict(id=id, src=src, dst=dst, label=label, color=color or C['line'],
                               dashed=dashed, s=s, t=t, via=via or [], sd=sd, td=td, lx=lx, ly=ly))

    def cell(self, id):
        return next(c for c in self.cells if c['id'] == id)

    def anchor(self, id, rel):
        c = self.cell(id)
        return (c['x'] + c['w'] * rel[0], c['y'] + c['h'] * rel[1])

    def path(self, e):
        a, b = self.anchor(e['src'], e['s']), self.anchor(e['dst'], e['t'])
        a, b = (a[0] + e['sd'][0], a[1] + e['sd'][1]), (b[0] + e['td'][0], b[1] + e['td'][1])
        pts = [a] + e['via'] + [b]
        out = [pts[0]]
        for p in pts[1:]:  # chemins orthogonaux
            q = out[-1]
            if q[0] != p[0] and q[1] != p[1]:
                out.append((p[0], q[1]) if e['s'][0] in (0, 1) and len(out) == 1 else (q[0], p[1]))
            out.append(p)
        return out

    def label_point(self, e):
        """Point d'ancrage de l'étiquette et sa position relative draw.io (-1 = départ, 1 = arrivée)."""
        pts = self.path(e)
        segs = list(zip(pts, pts[1:]))
        length = lambda a, b: abs(a[0] - b[0]) + abs(a[1] - b[1])
        total = sum(length(a, b) for a, b in segs) or 1
        target, done = None, 0
        for a, b in segs:
            if e['lx'] is not None and a[1] == b[1] and min(a[0], b[0]) <= e['lx'] <= max(a[0], b[0]):
                target = (e['lx'], a[1]); break
            if e['ly'] is not None and a[0] == b[0] and min(a[1], b[1]) <= e['ly'] <= max(a[1], b[1]):
                target = (a[0], e['ly']); break
            done += length(a, b)
        if target is None:  # milieu du plus long segment
            a, b = max(segs, key=lambda sg: length(*sg))
            done = sum(length(*sg) for sg in segs[:segs.index((a, b))])
            target = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        else:
            a = next(sg[0] for sg in segs if (sg[0][1] == sg[1][1] == target[1] and min(sg[0][0], sg[1][0]) <= target[0] <= max(sg[0][0], sg[1][0])) or
                     (sg[0][0] == sg[1][0] == target[0] and min(sg[0][1], sg[1][1]) <= target[1] <= max(sg[0][1], sg[1][1])))
        d = done + length(a, target)
        return target, 2 * d / total - 1

    @staticmethod
    def label_box(e, pt):
        lines = e['label'].split('\n')
        w, h = max(len(l) for l in lines) * 6.4 + 10, 16 * len(lines) + 4
        return (pt[0] - w / 2, pt[1] - h / 2, w, h)

    def check(self):
        """Signale les étiquettes de flèches posées sur la bordure d'un cadre."""
        warn = []
        for e in self.edges:
            if not e['label']:
                continue
            x, y, w, h = self.label_box(e, self.label_point(e)[0])
            for c in self.cells:
                if c['kind'] != 'container':
                    continue
                inter = x < c['x'] + c['w'] and x + w > c['x'] and y < c['y'] + c['h'] and y + h > c['y']
                inside = x >= c['x'] and x + w <= c['x'] + c['w'] and y >= c['y'] + 30 and y + h <= c['y'] + c['h']
                if inter and not inside:
                    warn.append('%s : étiquette « %s » sur la bordure de « %s »' % (self.name, e['label'].replace('\n', ' '), c['label']))
        return warn

    # ---- export draw.io -----------------------------------------------------------------
    def to_drawio(self):
        def esc(v): return escape(v, {'"': '&quot;'})
        def lab(c):
            t = html.escape(c['label']).replace('\n', '<br>')
            if c['sub']:
                t += '<br><font style="font-size:11px" color="%s">%s</font>' % (C['sub'], html.escape(c['sub']).replace('\n', '<br>'))
            return t
        rows = ['<mxCell id="0"/>', '<mxCell id="1" parent="0"/>',
                '<mxCell id="title" value="%s" style="text;html=1;fontSize=20;fontStyle=1;fontColor=%s;align=left;verticalAlign=middle;" vertex="1" parent="1"><mxGeometry x="40" y="16" width="%d" height="32" as="geometry"/></mxCell>'
                % (esc(html.escape(self.title)), C['text'], self.w - 80)]
        for c in self.cells:
            k = c['kind']
            if k == 'container':
                st = 'swimlane;startSize=30;html=1;fontSize=14;fontStyle=1;rounded=1;arcSize=4;fillColor=%s;swimlaneFillColor=%s;strokeColor=%s;fontColor=%s;' % (
                    c.get('fill', C['cont_fill']), c.get('fill', C['cont_fill']), c.get('stroke', C['cont_stroke']), C['text'])
            elif k == 'icon':
                pos = c.get('labelpos', 'bottom')
                lp = {'bottom': 'verticalLabelPosition=bottom;verticalAlign=top;align=center;',
                      'left': 'labelPosition=left;verticalLabelPosition=middle;align=right;verticalAlign=middle;spacingRight=6;',
                      'right': 'labelPosition=right;verticalLabelPosition=middle;align=left;verticalAlign=middle;spacingLeft=6;'}[pos]
                st = 'image;aspect=fixed;html=1;fontSize=13;fontColor=%s;%simage=data:image/svg+xml,%s;' % (C['text'], lp, icon_b64(c['icon']))
            elif k == 'bar':
                st = 'rounded=1;arcSize=20;html=1;whiteSpace=wrap;fontSize=14;fontStyle=1;fillColor=%s;strokeColor=none;fontColor=#FFFFFF;' % C['bar_fill']
            elif k == 'note':
                st = 'rounded=1;arcSize=4;html=1;whiteSpace=wrap;fontSize=12;align=left;verticalAlign=top;spacing=10;fillColor=%s;strokeColor=%s;fontColor=%s;' % (
                    c.get('fill', C['note_fill']), c.get('stroke', C['note_stroke']), C['text'])
            else:  # box
                st = 'rounded=1;html=1;whiteSpace=wrap;fontSize=13;fillColor=%s;strokeColor=%s;fontColor=%s;' % (
                    c.get('fill', C['box_fill']), c.get('stroke', C['box_stroke']), C['text'])
            value = lab(c) if k != 'note' else '<br>'.join(
                ('<b>%s</b>' % html.escape(l[2:]) if l.startswith('# ') else
                 ('&nbsp;' * 19 + html.escape(l[2:]) if l.startswith('> ') else html.escape(l))) for l in c['label'].split('\n'))
            x, y, parent = c['x'], c['y'], '1'
            if c['parent']:
                p = self.cell(c['parent']); x -= p['x']; y -= p['y']; parent = c['parent']
            rows.append('<mxCell id="%s" value="%s" style="%s" vertex="1" parent="%s"><mxGeometry x="%g" y="%g" width="%g" height="%g" as="geometry"/></mxCell>'
                        % (c['id'], esc(value), esc(st), parent, x, y, c['w'], c['h']))
        for e in self.edges:
            st = 'edgeStyle=orthogonalEdgeStyle;rounded=1;html=1;fontSize=12;strokeWidth=2;endArrow=block;endFill=1;strokeColor=%s;fontColor=%s;labelBackgroundColor=default;exitX=%g;exitY=%g;exitDx=%g;exitDy=%g;entryX=%g;entryY=%g;entryDx=%g;entryDy=%g;%s' % (
                e['color'], e['color'], e['s'][0], e['s'][1], e['sd'][0], e['sd'][1], e['t'][0], e['t'][1], e['td'][0], e['td'][1], 'dashed=1;' if e['dashed'] else '')
            pts = ''.join('<mxPoint x="%g" y="%g"/>' % p for p in self.path(e)[1:-1])
            rel = self.label_point(e)[1] if e['label'] else 0
            geo = '<mxGeometry x="%.4f" relative="1" as="geometry">%s</mxGeometry>' % (rel, '<Array as="points">%s</Array>' % pts if pts else '')
            rows.append('<mxCell id="%s" value="%s" style="%s" edge="1" parent="1" source="%s" target="%s">%s</mxCell>'
                        % (e['id'], esc(html.escape(e['label']).replace('\n', '<br>')), esc(st), e['src'], e['dst'], geo))
        model = ('<mxGraphModel dx="%d" dy="%d" grid="1" gridSize="10" guides="1" tooltips="1" connect="1" arrows="1" fold="1" page="1" pageScale="1" pageWidth="%d" pageHeight="%d" math="0" shadow="0" adaptiveColors="auto"><root>%s</root></mxGraphModel>'
                 % (self.w, self.h, self.w, self.h, ''.join(rows)))
        return '<mxfile host="build_diagrams.py" type="device"><diagram id="%s" name="%s">%s</diagram></mxfile>\n' % (self.name, esc(self.title), model)

    # ---- export SVG ---------------------------------------------------------------------
    def to_svg(self):
        o = ['<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="%d" height="%d" viewBox="0 0 %d %d" font-family="%s">'
             % (self.w, self.h, self.w, self.h, FONT),
             '<defs>%s</defs>' % ''.join(
                 '<marker id="a%s" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="%s"/></marker>' % (k, v)
                 for k, v in (('line', C['line']), ('ok', C['ok']), ('ko', C['ko']), ('policy', C['policy']))),
             '<rect width="100%" height="100%" fill="#FFFFFF"/>',
             '<text x="40" y="40" font-size="20" font-weight="bold" fill="%s">%s</text>' % (C['text'], escape(self.title))]

        def text(x, y, lines, size=13, anchor='middle', color=C['text'], bold=False, sub=None):
            out, dy = [], 0
            for i, l in enumerate(lines):
                out.append('<text x="%g" y="%g" font-size="%d" text-anchor="%s" fill="%s"%s>%s</text>'
                           % (x, y + dy, size, anchor, color, ' font-weight="bold"' if bold else '', escape(l)))
                dy += size + 4
            for l in (sub or []):
                out.append('<text x="%g" y="%g" font-size="11" text-anchor="%s" fill="%s">%s</text>' % (x, y + dy, anchor, C['sub'], escape(l)))
                dy += 15
            return ''.join(out), dy

        for c in self.cells:
            k, x, y, w, h = c['kind'], c['x'], c['y'], c['w'], c['h']
            lines, sub = c['label'].split('\n') if c['label'] else [], c['sub'].split('\n') if c['sub'] else []
            if k == 'container':
                o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="6" fill="%s" stroke="%s"/>' % (x, y, w, h, c.get('fill', C['cont_fill']), c.get('stroke', C['cont_stroke'])))
                o.append('<line x1="%g" y1="%g" x2="%g" y2="%g" stroke="%s"/>' % (x, y + 30, x + w, y + 30, c.get('stroke', C['cont_stroke'])))
                o.append(text(x + w / 2, y + 20, lines, 14, bold=True)[0])
            elif k == 'icon':
                o.append('<image x="%g" y="%g" width="%g" height="%g" preserveAspectRatio="xMidYMid meet" xlink:href="data:image/svg+xml;base64,%s"/>' % (x, y, w, h, icon_b64(c['icon'])))
                pos = c.get('labelpos', 'bottom')
                n = len(lines) + len(sub)
                if pos == 'bottom':
                    o.append(text(x + w / 2, y + h + 16, lines, sub=sub)[0])
                elif pos == 'left':
                    o.append(text(x - 8, y + h / 2 - (n * 16) / 2 + 12, lines, anchor='end', sub=sub)[0])
                else:
                    o.append(text(x + w + 8, y + h / 2 - (n * 16) / 2 + 12, lines, anchor='start', sub=sub)[0])
            elif k == 'bar':
                o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="10" fill="%s"/>' % (x, y, w, h, C['bar_fill']))
                o.append(text(x + w / 2, y + h / 2 + 5, lines, 14, color='#FFFFFF', bold=True)[0])
                if sub:
                    o[-1] = text(x + w / 2, y + h / 2 - 3, lines, 14, color='#FFFFFF', bold=True)[0] + \
                        '<text x="%g" y="%g" font-size="11" text-anchor="middle" fill="#DDEBFA">%s</text>' % (x + w / 2, y + h / 2 + 14, escape(' '.join(sub)))
            elif k == 'note':
                o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="6" fill="%s" stroke="%s"/>' % (x, y, w, h, c.get('fill', C['note_fill']), c.get('stroke', C['note_stroke'])))
                ty = y + 24
                for l in c['label'].split('\n'):
                    bold, cont = l.startswith('# '), l.startswith('> ')
                    t = l[2:] if (bold or cont) else l
                    o.append('<text x="%g" y="%g" font-size="12" fill="%s"%s>%s</text>' % (x + (88 if cont else 12), ty, C['text'], ' font-weight="bold"' if bold else '', escape(t)))
                    ty += 18
            else:
                o.append('<rect x="%g" y="%g" width="%g" height="%g" rx="8" fill="%s" stroke="%s"/>' % (x, y, w, h, c.get('fill', C['box_fill']), c.get('stroke', C['box_stroke'])))
                n = len(lines) + len(sub)
                o.append(text(x + w / 2, y + h / 2 - (n * 16) / 2 + 12, lines, sub=sub)[0])

        for e in self.edges:
            pts = self.path(e)
            key = {C['ok']: 'ok', C['ko']: 'ko', C['policy']: 'policy'}.get(e['color'], 'line')
            o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="2"%s marker-end="url(#a%s)"/>'
                     % (' '.join('%g,%g' % p for p in pts), e['color'], ' stroke-dasharray="7 5"' if e['dashed'] else '', key))
            if e['label']:
                x, y, w, h = self.label_box(e, self.label_point(e)[0])
                o.append('<rect x="%g" y="%g" width="%g" height="%g" fill="#FFFFFF" opacity="0.95"/>' % (x, y, w, h))
                o.append(text(x + w / 2, y + 14, e['label'].split('\n'), 12, color=e['color'])[0])
        o.append('</svg>\n')
        return ''.join(o)

    def save(self, folder):
        for ext, data in (('drawio', self.to_drawio()), ('svg', self.to_svg())):
            with open(os.path.join(folder, '%s.%s' % (self.name, ext)), 'w', encoding='utf-8') as f:
                f.write(data)


# ============================================================================== Schémas
def repository(sc):
    d = Diagram('architecture-depot', 'Fonctionnement du dépôt : du scénario au tenant', 1200, 860)
    d.add('repo', 'container', 40, 70, 1120, 150, 'Dépôt GitHub M365_Bleu_MAM — une branche par scénario', fill='#F6F8FA', stroke='#D0D7DE')
    branches = [('main', 'both', 'iOS et Android autorisés', 'profil best-practice · CA-MAM-01 à 04'),
                ('ios-uniquement', 'ios', 'iOS seul, Android bloqué', 'profil ios-uniquement · CA-MAM-01 à 05'),
                ('android-uniquement', 'android', 'Android seul, iOS bloqué', 'profil android-uniquement · CA-MAM-01 à 05')]
    for i, (name, key, l1, l2) in enumerate(branches):
        cur = key == sc
        d.add('b%d' % i, 'box', 80 + i * 360, 112, 320, 84, name + ('  (cette branche)' if cur else ''), l1 + '\n' + l2, parent='repo',
              fill='#E6F4EA' if cur else '#FFFFFF', stroke='#1E7F3E' if cur else '#D0D7DE')

    d.add('gha', 'container', 40, 270, 780, 300, 'GitHub Actions — bouton Run workflow (deploy-mam.yml)', fill='#F6F8FA', stroke='#D0D7DE')
    d.add('run', 'box', 70, 309, 150, 72, '▶ Run workflow', 'sur la branche\ndu scénario', parent='gha', fill='#E6F4EA', stroke='#1E7F3E')
    d.add('tests', 'box', 260, 309, 140, 72, 'Job tests', 'Pester', parent='gha', fill='#FFFFFF', stroke='#D0D7DE')
    d.add('env', 'box', 440, 309, 190, 72, 'Environnement GitHub', 'recette ou production\napprobateurs, variables', parent='gha', fill='#FFFFFF', stroke='#D0D7DE')
    d.add('deploy', 'icon', 690, 320, 64, 51, 'Job deploy', 'Deploy-Mam.ps1\nrapport en artefact', parent='gha', icon='azure2_general_Powershell.svg')
    d.add('inputs', 'note', 70, 445, 560, 110, '\n'.join([
        '# Paramètres du bouton Run workflow',
        'target : recette | production',
        'mode : simulation (par défaut, aucune écriture) | application',
        'ca_state : ReportOnly (par défaut) | Disabled | Enabled',
        'update_existing : réappliquer sur les objets déjà présents']), parent='gha', fill='#FFFFFF', stroke='#D0D7DE')

    d.add('ci', 'container', 860, 270, 300, 300, 'CI à chaque push (ci.yml)', fill='#F6F8FA', stroke='#D0D7DE')
    d.add('cin', 'note', 880, 312, 260, 140, '\n'.join([
        '# Contrôles sur les 3 branches',
        'Analyse PSScriptAnalyzer',
        'Tests Pester, Graph simulé',
        'Profil et JSON valides',
        'Aucune donnée propre à un tenant',
        'Schémas d\'architecture à jour']), parent='ci', fill='#FFFFFF', stroke='#D0D7DE')

    d.add('ad', 'container', 40, 620, 380, 170, 'Microsoft Entra ID')
    d.add('app', 'icon', 200, 666, 56, 57, 'GH-MAM-Deploy', 'fédération OIDC\naucun secret stocké', parent='ad', icon='azure2_identity_App_Registrations.svg')
    d.add('graph', 'bar', 460, 660, 300, 70, 'Microsoft Graph', 'Global ou Bleu')
    d.add('tn', 'container', 800, 620, 360, 170, 'Tenants cibles')
    d.add('rec', 'box', 820, 660, 150, 70, '1. Recette', 'simulation puis\napplication', parent='tn')
    d.add('prod', 'box', 990, 660, 150, 70, '2. Production', 'après validation\nen recette', parent='tn')

    d.add('legend', 'note', 40, 806, 1120, 40,
          '# Garde-fous : simulation par défaut · production soumise aux approbateurs de l\'environnement · règles en rapport uniquement · brise-glace exclu',
          fill='#F3F7FF', stroke='#C9D7F2')

    d.edge('r1', 'repo', 'run', '', s=((145 - 40) / 1120, 1), t=(.5, 0))
    d.edge('r2', 'repo', 'ci', '', s=((1010 - 40) / 1120, 1), t=(.5, 0))
    d.edge('p1', 'run', 'tests', '', s=(1, .5), t=(0, .5))
    d.edge('p2', 'tests', 'env', '', s=(1, .5), t=(0, .5))
    d.edge('p3', 'env', 'deploy', '', s=(1, .5), t=(0, .5))
    d.edge('o1', 'deploy', 'app', 'jeton OIDC', s=(.5, 1), t=(.5, 0), sd=(-10, 70), via=[(712, 595), (228, 595)], lx=470)
    d.edge('o2', 'deploy', 'graph', '', s=(.5, 1), t=((742 - 460) / 300, 0), sd=(10, 70))
    d.edge('o3', 'app', 'graph', 'jeton', s=(1, .5), t=(0, .5), lx=330)
    d.edge('o4', 'graph', 'rec', '', s=(1, .5), t=(0, .5))
    d.edge('o5', 'graph', 'prod', '', s=(.5, 1), t=(.5, 1), via=[(610, 772), (1065, 772)])
    return d


def deployment(rules, sc):
    d = Diagram('architecture-deploiement', 'Architecture de déploiement automatisé (Microsoft Graph)', 1200, 760)
    d.add('gh', 'container', 40, 70, 440, 200, 'GitHub', fill='#F6F8FA', stroke='#D0D7DE')
    d.add('repo', 'icon', 70, 120, 56, 45, 'Dépôt', 'config/ · scripts/\nsrc/MamDeploy', parent='gh', icon='azure2_general_Code.svg')
    d.add('wf', 'box', 190, 115, 270, 70, 'Workflow deploy-mam.yml', 'Run workflow · simulation / application\napprobation de l\'environnement', parent='gh', fill='#FFFFFF', stroke='#D0D7DE')
    d.add('ad', 'container', 560, 70, 280, 200, 'Microsoft Entra ID')
    d.add('app', 'icon', 600, 120, 56, 57, 'GH-MAM-Deploy', 'identifiant fédéré', parent='ad', icon='azure2_identity_App_Registrations.svg')
    d.add('aad', 'icon', 740, 120, 56, 51, 'Jeton Graph', 'permissions\napplication', parent='ad', icon='azure2_identity_Azure_Active_Directory.svg')
    d.add('adm', 'container', 880, 70, 280, 200, 'Poste d\'administration')
    d.add('ps', 'icon', 988, 120, 64, 51, 'Deploy-Mam.ps1', 'PowerShell 7\nConnect-MgGraph\n(Bleu : BleuCloud)', parent='adm', icon='azure2_general_Powershell.svg')

    d.add('graph', 'bar', 40, 330, 1120, 56, 'Microsoft Graph', 'Global : graph.microsoft.com   ·   Bleu : graph.svc.sovcloud.fr   ·   v1.0 et beta')

    d.add('tn', 'container', 40, 450, 1120, 220, 'Tenant Microsoft 365 ou Bleu')
    d.add('grp', 'icon', 160, 510, 64, 52, 'Groupes', 'GRP-MAM-Utilisateurs\nGRP-CA-Exclusions-AuthHeritee', parent='tn', icon='azure2_identity_Groups.svg')
    d.add('app_p', 'icon', 440, 505, 60, 60, 'Protection des applications', 'Intune · stratégies APP\nniveau 2', parent='tn', icon='azure2_intune_Client_Apps.svg')
    d.add('enr', 'icon', 720, 507, 64, 57, 'Restrictions d\'inscription', {'both': 'Intune · aucune ici\n(iOS et Android autorisés)', 'ios': 'Intune · inscription\nAndroid bloquée', 'android': 'Intune · inscription\niOS bloquée'}[sc], parent='tn', icon='azure2_intune_Device_Enrollment.svg')
    d.add('ca', 'icon', 1000, 500, 52, 63, 'Accès conditionnel', rules + '\nrapport uniquement', parent='tn', icon='azure2_security_Conditional_Access.svg')

    d.add('legend', 'note', 40, 690, 1120, 52,
          '# Garde-fous : simulation par défaut · règles créées en rapport uniquement · groupe brise-glace exclu de chaque règle · idempotent (objet existant inchangé)',
          fill='#F3F7FF', stroke='#C9D7F2')

    d.edge('e1', 'wf', 'app', 'jeton\nOIDC', s=(1, .45), t=(0, .5), lx=520)
    d.edge('e2', 'app', 'aad', 'échange', s=(1, .5), t=(0, .5))
    d.edge('e3', 'aad', 'graph', 'jeton', s=(.5, 1), t=((768 - 40) / 1120, 0), sd=(0, 58), ly=300)
    d.edge('e4', 'wf', 'graph', 'appels REST', s=(.5, 1), t=((325 - 40) / 1120, 0), ly=300)
    d.edge('e5', 'ps', 'graph', 'SDK Graph', s=(.5, 1), t=((1020 - 40) / 1120, 0), sd=(0, 74), ly=305)
    for i, t in enumerate(('grp', 'app_p', 'enr', 'ca')):
        c = d.cell(t)
        rel = (c['x'] + c['w'] / 2 - 40) / 1120
        d.edge('g%d' % i, 'graph', t, '', s=(rel, 1), t=(.5, 0))
    return d


def access(sc):
    names = {'both': 'iOS et Android', 'ios': 'iOS uniquement', 'android': 'Android uniquement'}
    d = Diagram('architecture-acces-byod', 'Accès BYOD aux données Microsoft 365 — %s' % names[sc], 1200, 760)
    d.add('dev', 'container', 40, 70, 300, 620, 'Appareils personnels (BYOD)')
    ios_ok, and_ok = sc in ('both', 'ios'), sc in ('both', 'android')
    d.add('iph', 'icon', 250, 190, 54, 54, 'iPhone / iPad', 'Outlook, Teams, Edge…' if ios_ok else 'plateforme non autorisée',
          parent='dev', icon='azure2_intune_Device_Security_Apple.svg', labelpos='left')
    d.add('andr', 'icon', 250, 310, 54, 54, 'Android', 'Outlook, Teams, Edge…' if and_ok else 'plateforme non autorisée',
          parent='dev', icon='azure2_intune_Device_Security_Google.svg', labelpos='left')
    d.add('eas', 'icon', 259, 430, 36, 60, 'Mail natif, ActiveSync', 'applications non protégées', parent='dev', icon='azure2_general_Mobile.svg', labelpos='left')
    d.add('unk', 'icon', 255, 545, 43, 51, 'Autre plateforme', 'non prise en charge', parent='dev', icon='azure2_general_Globe_Error.svg', labelpos='left')

    d.add('entra', 'container', 460, 70, 320, 450, 'Microsoft Entra ID')
    d.add('ca', 'icon', 500, 112, 40, 48, 'Accès conditionnel', 'groupe brise-glace exclu', parent='entra', icon='azure2_security_Conditional_Access.svg', labelpos='right')
    d.add('mfa', 'icon', 712, 104, 40, 40, 'MFA', '', parent='entra', icon='azure2_identity_Multi_Factor_Authentication.svg')
    plat = {'both': 'iOS et Android', 'ios': 'iOS', 'android': 'Android'}[sc]
    rules = ['# Règles d\'accès conditionnel', 'CA-MAM-01  MFA pour tous',
             'CA-MAM-02  %s : stratégie de' % plat, '> protection des applications exigée',
             'CA-MAM-03  ActiveSync et authentification', '> héritée : bloquées',
             'CA-MAM-04  plateformes non prises', '> en charge : bloquées']
    if sc != 'both':
        rules += ['CA-MAM-05  %s : bloqué pour tous' % ('Android' if sc == 'ios' else 'iOS')]
    d.add('rules', 'note', 480, 180, 280, 320, '\n'.join(rules), parent='entra', fill='#FFFFFF', stroke='#C9D7F2')

    d.add('m365', 'container', 880, 180, 280, 320, 'Microsoft 365')
    d.add('exo', 'box', 905, 230, 230, 56, 'Exchange Online', 'messagerie, calendrier', parent='m365')
    d.add('spo', 'box', 905, 320, 230, 56, 'SharePoint et OneDrive', 'fichiers', parent='m365')
    d.add('teams', 'box', 905, 410, 230, 56, 'Microsoft Teams', 'conversations, réunions', parent='m365')

    d.add('intune', 'container', 460, 590, 700, 100, 'Microsoft Intune — protection des applications (MAM sans inscription)')
    apps = {'both': 'APP-iOS-BYOD-Niveau2  ·  APP-Android-BYOD-Niveau2', 'ios': 'APP-iOS-BYOD-Niveau2', 'android': 'APP-Android-BYOD-Niveau2'}[sc]
    extra = {'both': '', 'ios': '  ·  inscription Android bloquée', 'android': '  ·  inscription iOS bloquée'}[sc]
    d.add('app', 'icon', 490, 626, 50, 50, apps, 'PIN, copier-coller limité, enregistrement OneDrive/SharePoint, capture bloquée' + extra,
          parent='intune', icon='azure2_intune_Client_Apps.svg', labelpos='right')

    gap = 400  # centre de l'espace entre les appareils et Entra ID
    def dev_edge(id, src, ok, label_ok, label_ko):
        c = d.cell(src); y = c['y'] + c['h'] / 2
        d.edge(id, src, 'rules', label_ok if ok else label_ko, C['ok'] if ok else C['ko'], s=(1, .5), t=(0, (y - 180) / 320), lx=gap)
    dev_edge('e_ios', 'iph', ios_ok, 'MFA +\napp protégée', 'bloqué\n(CA-MAM-05)')
    dev_edge('e_and', 'andr', and_ok, 'MFA +\napp protégée', 'bloqué\n(CA-MAM-05)')
    dev_edge('e_eas', 'eas', False, '', 'bloqué\n(CA-MAM-03)')
    d.edge('e_unk', 'unk', 'rules', 'bloqué\n(CA-MAM-04)', C['ko'], s=(1, .5), t=(.3, 1), via=[(564, 570.5)], lx=gap)
    d.edge('e_ok', 'rules', 'm365', 'accès\naccordé', C['ok'], s=(1, .5), t=(0, .5), lx=830)
    d.edge('e_pol', 'app', 'dev', 'stratégies\nAPP', C['policy'], dashed=True, s=(0, .5), t=(1, (651 - 70) / 620), lx=gap)
    d.add('legend', 'note', 40, 706, 1120, 40,
          '# Légende : vert = accès accordé si les conditions sont remplies · rouge = bloqué · violet pointillé = stratégie appliquée aux applications protégées',
          fill='#F3F7FF', stroke='#C9D7F2')
    return d


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scenario', choices=['both', 'ios', 'android'])
    a = ap.parse_args()
    sc = a.scenario
    if not sc:
        prof = json.load(open(sorted(glob.glob(os.path.join(ROOT, 'config/profiles/*.json')))[0], encoding='utf-8'))
        allowed = set(prof['allowedPlatforms'])
        sc = 'both' if allowed == {'iOS', 'android'} else ('ios' if allowed == {'iOS'} else 'android')
    rules = 'CA-MAM-01 à 04' if sc == 'both' else 'CA-MAM-01 à 05'
    problems = []
    for dgm in (repository(sc), deployment(rules, sc), access(sc)):
        dgm.save(HERE)
        print('écrit :', dgm.name, '(.drawio, .svg)')
        problems += dgm.check()
    for w in problems:
        print('attention :', w)
    raise SystemExit(1 if problems else 0)


if __name__ == '__main__':
    main()
