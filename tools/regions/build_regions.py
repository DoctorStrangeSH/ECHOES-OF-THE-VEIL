#!/usr/bin/env python3
"""Build location scenes from region specs (data/regions/*.json).

A region spec is data: a tile layout (rows of palette characters), scene options
and a list of nodes. A node is either a plain node (kind = prop, door, inspect,
spawn, npc, enemy, ...) or a template call ({"template": "building", ...}) that
expands into several nodes; templates live in templates.py.

Texture paths may start with an alias from data/regions/_aliases.json, e.g.
"@city/Fountain_1.png". Prop sizes are read from the LimeZu art, so this tool
needs the private art submodule (assets/limezu); the game itself does not.

Usage:
  python3 tools/regions/build_regions.py                 # build every region
  python3 tools/regions/build_regions.py harbour --preview
  python3 tools/regions/build_regions.py --preview-only  # draw maps without changing scenes
  python3 tools/regions/build_regions.py --check         # fail if scenes are stale
  python3 tools/regions/build_regions.py --format        # rewrite specs canonically
"""
import argparse, glob, json, os, sys
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
sys.path.insert(0, os.path.dirname(__file__))
import templates  # noqa: E402

ART = os.path.join(ROOT, 'assets', 'limezu')
REGIONS = os.path.join(ROOT, 'data', 'regions')
PREVIEWS = os.path.join(ROOT, 'build', 'region_previews')
PAL = json.load(open(os.path.join(ROOT, 'data', 'tiles', 'palettes.json')))
WINDOW_ENDS = json.load(open(os.path.join(ROOT, 'data', 'tiles', 'window_frames.json')))
ALIASES = json.load(open(os.path.join(REGIONS, '_aliases.json')))
SRC = {'modern_exteriors': ART + '/modern_exteriors', 'modern_interiors': ART + '/modern_interiors'}
_sizes = {}


def local(p):
    if p.startswith('res://assets/original/'):
        return os.path.join(ROOT, p.removeprefix('res://'))
    pack, rest = p.split('/', 1)
    return SRC.get(pack, ART + '/' + pack) + '/' + rest


def size(p):
    if p not in _sizes:
        _sizes[p] = Image.open(local(p)).size
    return _sizes[p]


def resolve_tex(t):
    if t.startswith('@'):
        alias, rest = t[1:].split('/', 1)
        if alias not in ALIASES:
            raise SystemExit(f'unknown texture alias @{alias}')
        return ALIASES[alias] + rest
    return t


FURNITURE = None


# Things that give light after dark: texture name fragment -> (colour,
# height of the light above the base as a fraction of the sprite, radius).
LIGHTS = [('Street_Lamp', (1.0, 0.82, 0.5), 0.85, 60), ('Light_Tower', (0.95, 0.95, 1.0), 0.9, 80),
          ('Candle', (1.0, 0.65, 0.3), 0.7, 22), ('Lantern', (1.0, 0.75, 0.4), 0.6, 34),
          ('Campfire', (1.0, 0.55, 0.25), 0.3, 64), ('Example_Lighthouse', (1.0, 0.9, 0.6), 0.88, 96),
          ('Living_Room_Singles_31.', (1.0, 0.8, 0.5), 0.8, 40), ('Living_Room_Singles_82.', (1.0, 0.75, 0.5), 0.85, 44),
          ('Living_Room_Singles_87.', (1.0, 0.85, 0.6), 0.85, 44), ('Bedroom_Singles_541.', (1.0, 0.8, 0.5), 0.8, 34),
          ('Living_Room_Singles_107.', (1.0, 0.55, 0.25), 0.35, 56), ('Living_Room_Singles_113.', (1.0, 0.55, 0.25), 0.35, 56),
          ('Bedroom_Singles_471.', (1.0, 0.8, 0.5), 0.5, 36)]


def light_of(n):
    if n.get('light') is False:
        return None
    if 'light' in n:
        light = n['light']
        return tuple(light['color']), -light.get('height', 0), light['radius']
    tex = resolve_tex(n['tex'])
    for frag, col, frac, rad in LIGHTS:
        if frag in tex:
            h = n['region'][3] if n.get('region') else n['ph'][1]
            return col, -round(h * frac), rad
    return None


def casts_shadow(n):
    """Tall things standing in the world (not flat decor, not hangings)."""
    h = n['region'][3] if n.get('region') else n['ph'][1]
    return n.get('layer', 'Entities') == 'Entities' and h >= 24 and n['col'][0] > 0


def furn_to_prop(n, ctx):
    """A furniture-library item (data/world/furniture.json) as a prop whose
    collision hugs the sprite's visible pixels."""
    global FURNITURE
    if FURNITURE is None:
        FURNITURE = {k: v for k, v in json.load(open('data/world/furniture.json')).items() if not k.startswith('_')}
    fid = n['furn']
    if fid not in FURNITURE:
        raise SystemExit(f'{ctx}: unknown furniture {fid}')
    f = FURNITURE[fid]
    p = {k: v for k, v in n.items() if k not in ('furn', 'kind', 'depth')}
    p['kind'] = 'prop'
    p['furn_fit'] = True
    p['tex'] = f['tex']
    p.setdefault('name', fid.title().replace('_', '') + '_%d_%d' % (n['x'], n['y']))
    p.setdefault('color', '#8a7a6a')
    if f.get('layer'):
        p.setdefault('layer', f['layer'])
    path = local(resolve_tex(f['tex']))
    im = Image.open(path).convert('RGBA')
    w, h = im.size
    bb = im.getchannel('A').getbbox() or (0, 0, w, h)
    depth = int(n.get('depth', f.get('depth', 8)))
    if depth <= 0:
        p['col'], p['off'] = [0, 0], [0, 0]
    else:
        bw = bb[2] - bb[0]
        p['col'] = [max(4, bw - 2), depth]
        p['off'] = [(bb[0] + bb[2]) / 2 - w / 2, -h + bb[3] - depth / 2]
    return p


def fit_small_collision(n):
    """Low things (flower beds, tombs, crates, signs) block exactly as wide as
    their solid pixels at the ground, so you neither bump into air beside them
    nor walk through their edges. Tall things and trees keep their hand-set
    trunk or base box."""
    if n['col'][0] <= 0 or n.get('furn_fit') or 'Tree' in n['tex'] or n.get('keep_col'):
        return n
    h = n['region'][3] if n.get('region') else n['ph'][1]
    if h > 32:
        return n
    try:
        import footprint as _fp
        fp = _fp.footprint(local(resolve_tex(n['tex'])), n.get('region'))
    except Exception:
        return n
    if not fp:
        return n
    x0, x1, bottom, w, _h = fp
    fw = x1 - x0
    if abs(fw - n['col'][0]) <= 4:
        return n
    n = dict(n)
    n['col'] = [max(4, fw - 2), n['col'][1]]
    n['off'] = [(x0 + x1) / 2 - w / 2 if not n.get('flip') else w / 2 - (x0 + x1) / 2, n['off'][1] - (h - bottom)]
    return n


def finish_prop(n):
    """Fill prop defaults: real texture path, placeholder size, collision box."""
    n = dict(n)
    n['tex'] = resolve_tex(n['tex'])
    if not os.path.exists(local(n['tex'])):
        raise SystemExit(f'missing texture for {n.get("name")}: {n["tex"]}')
    w, h = (n['region'][2], n['region'][3]) if n.get('region') else size(n['tex'])
    b = n.pop('_building', None)
    if b is not None:
        d = b['depth'] or h
        n['col'], n['off'] = [w - b['inset'], d], [0, -d / 2]
    col = n.get('col') or [w - 4, 8]
    n['col'] = col
    n.setdefault('off', [0, -col[1] / 2])
    n['ph'] = (w, h)
    n.setdefault('color', '#8a7f99')
    n.setdefault('layer', 'Entities')
    n.setdefault('children', ())
    n.setdefault('show_if', None)
    n.setdefault('region', None)
    return n


def expand(nodes, ctx):
    out = []
    for n in nodes:
        if 'template' in n:
            fn = getattr(templates, n['template'], None)
            if fn is None or n['template'].startswith('_'):
                raise SystemExit(f'{ctx}: unknown template {n["template"]}')
            args = {k: v for k, v in n.items() if k != 'template'}
            out += expand(fn(**args), ctx)
        else:
            if n['kind'] == 'furn':
                n = furn_to_prop(n, ctx)
            if n['kind'] == 'inspect' and 'area' in n:
                # Thin strips were easy to miss by a few pixels; anything you
                # can read or look at is at least 20x16.
                n = dict(n, area=[max(n['area'][0], 20), max(n['area'][1], 16)])
            out.append(fit_small_collision(finish_prop(n)) if n['kind'] == 'prop' else n)
    return out


# Wall hangings and plants for the dressing pass, by room theme. LimeZu's own
# sample rooms never leave a stretch of wall bare and put plants in free
# corners; this does the same for rooms that ask for it with "dress".
_ART = 'modern_interiors/1_Interiors/16x16/Theme_Sorter_Singles/'
_P = {'pic': [_ART + '7_Art_Singles/Art_Singles_%d.png' % i for i in range(41, 47)],
      'collage': [_ART + '4_Bedroom_Singles/Bedroom_Singles_452.png'],
      'shelf': [_ART + '2_Living_Room_Singles/Living_Room_Singles_%d.png' % i for i in (59, 60, 61, 62)],
      'lights': [_ART + '2_Living_Room_Singles/Living_Room_Singles_12.png', _ART + '4_Bedroom_Singles/Bedroom_Singles_463.png'],
      'bunting': [_ART + '4_Bedroom_Singles/Bedroom_Singles_461.png', _ART + '4_Bedroom_Singles/Bedroom_Singles_462.png'],
      'board': [_ART + '5_Classroom_and_Library_Singles/Classroom_and_Library_Singles_%d.png' % i for i in (32, 33)],
      'map': [_ART + '5_Classroom_and_Library_Singles/Classroom_and_Library_Singles_31.png'],
      'frame': [_ART + '4_Bedroom_Singles/Bedroom_Singles_%d.png' % i for i in (427, 428)],
      'lamp': [_ART + '4_Bedroom_Singles/Bedroom_Singles_471.png'],
      'plant': [_ART + '2_Living_Room_Singles/Living_Room_Singles_%d.png' % i for i in (13, 14, 16, 17, 18)]}


def shadowless(p):
    """The same LimeZu single without the grey floor shadow baked under it
    (that shadow is drawn for one floor colour and shows as a dark patch on
    every other). Numbering drifts between the two sets, so match by pixels."""
    if 'Theme_Sorter_Singles/' not in p:
        return p
    d, name = p.split('Theme_Sorter_Singles/')[1].split('/')
    sd = glob.glob(ART + '/modern_interiors/1_Interiors/16x16/Theme_Sorter_Shadowless_Singles/' + d + '*')
    if not sd:
        return p
    o = Image.open(local(p)).convert('RGBA')

    def score(q):
        s2 = Image.open(q).convert('RGBA')
        if s2.size != o.size:
            return 0
        a, b = s2.tobytes(), o.tobytes()
        n = m = 0
        for i in range(0, len(a), 4):
            if a[i + 3]:
                n += 1
                if b[i + 3] and abs(a[i] - b[i]) + abs(a[i + 1] - b[i + 1]) + abs(a[i + 2] - b[i + 2]) < 40:
                    m += 1
        return m / n if n else 0
    same = sd[0] + '/' + name.replace('_Singles_', '_Singles_Shadowless_')
    if os.path.exists(same) and score(same) > 0.97:
        best = same
    else:
        best = max(glob.glob(sd[0] + '/*.png'), key=score)
        if score(best) <= 0.97:
            return p
    return best[len(ART) + 1:]


_DRESS_TEXTURES = {}
THEMES = {
    'home': ['pic', 'shelf', 'collage', 'pic', 'lamp', 'shelf', 'pic', 'lights'],
    'shop': ['board', 'shelf', 'pic', 'bunting', 'shelf', 'pic'],
    'cafe': ['pic', 'bunting', 'shelf', 'board', 'pic', 'lights'],
    'tavern': ['pic', 'shelf', 'lights', 'pic', 'shelf', 'lamp'],
    'office': ['board', 'pic', 'map', 'shelf', 'pic', 'frame'],
    'bare': ['frame', 'pic'],
}


def dress(nodes, layout, opts, rid):
    """Extra props: hangings along every free stretch of the back wall and
    plants in free floor corners. Deterministic for a given room."""
    if not _DRESS_TEXTURES:
        _DRESS_TEXTURES.update({k: [shadowless(x) for x in v] for k, v in _P.items()})
    rows = layout.split('\n')
    wall_rows = [y for y, r in enumerate(rows) if 'W' in r or 'w' in r]
    if not wall_rows:
        return []
    top, bot = wall_rows[0] * 16, (wall_rows[-1] + 1) * 16
    cols = [x for x, ch in enumerate(rows[wall_rows[0]]) if ch == 'W']
    theme = THEMES[opts.get('theme', 'home')]
    gap_px = int(opts.get('spacing', 40))
    seed = sum(map(ord, rid)) + int(opts.get('seed', 0))

    def sprite_box(n):
        w, h = n['ph']
        if n.get('region'):
            return (n['x'] - w / 2, n['y'] - h, n['x'] + w / 2, n['y'])
        im = Image.open(local(n['tex'])).convert('RGBA')
        bb = im.getchannel('A').getbbox() or (0, 0, w, h)
        return (n['x'] - w / 2 + bb[0], n['y'] - h + bb[1], n['x'] - w / 2 + bb[2], n['y'] - h + bb[3])

    props = [n for n in nodes if n['kind'] == 'prop']
    boxes = [sprite_box(n) for n in props]
    taken = sorted((b[0] - 4, b[2] + 4) for b in boxes if b[1] < bot - 2 and b[3] > top + 2)
    for n in nodes:  # doors cut into the back wall
        if n['kind'] == 'door' and n['y'] < bot + 8:
            taken.append((n['x'] - n['area'][0] / 2 - 4, n['x'] + n['area'][0] / 2 + 4))
    out = []
    k = seed
    segs = []
    x0 = None
    for x in range(min(cols), max(cols) + 2):
        if x in cols and x0 is None:
            x0 = x
        if x not in cols and x0 is not None:
            segs.append((x0 * 16 + 6, x * 16 - 6))
            x0 = None
    for a, b in segs:
        free = [(a, b)]
        for t0, t1 in sorted(taken):
            nxt = []
            for f0, f1 in free:
                if t1 <= f0 or t0 >= f1:
                    nxt.append((f0, f1))
                else:
                    if t0 > f0: nxt.append((f0, t0))
                    if t1 < f1: nxt.append((t1, f1))
            free = nxt
        for f0, f1 in free:
            width = f1 - f0
            slots = int((width + gap_px / 2) // gap_px)
            for i in range(slots):
                kind = theme[k % len(theme)]
                k += 1
                tex = _DRESS_TEXTURES[kind][k % len(_DRESS_TEXTURES[kind])]
                w, h = size(tex)
                if w > width - 2:
                    tex = _DRESS_TEXTURES['pic'][k % len(_DRESS_TEXTURES['pic'])]
                    w, h = size(tex)
                    if w > width - 2:
                        continue
                cx = f0 + width * (i + 0.5) / slots
                im = Image.open(local(tex)).convert('RGBA')
                bb = im.getchannel('A').getbbox()
                mid = (top + bot) / 2 - 1
                y = int(mid + h - (bb[1] + bb[3]) / 2)
                out.append({'kind': 'prop', 'name': 'Dress%d_%d' % (int(cx), y), 'tex': tex, 'x': int(cx), 'y': y,
                            'col': [0, 0], 'off': [0, 0], 'color': '#7a6a5a', 'layer': 'FloorDecor'})
    # Plants in free floor corners.
    floor = [(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch == 'f']
    if floor and opts.get('plants', 2):
        fx0 = min(x for x, _ in floor) * 16; fx1 = (max(x for x, _ in floor) + 1) * 16
        fy1 = max(y for _, y in floor if y < len(rows) - 1) * 16 + 16
        spots = [(fx0 + 10, fy1 - 2), (fx1 - 10, fy1 - 2), (fx0 + 10, bot + 18), (fx1 - 10, bot + 18)]
        placed = 0
        for sx, sy in spots:
            if placed >= int(opts.get('plants', 2)):
                break
            clear = all(not (b[0] - 10 < sx < b[2] + 10 and b[1] - 6 < sy < b[3] + 14) for b in boxes)
            clear = clear and all(abs(n['x'] - sx) > 26 or abs(n['y'] - sy) > 26 for n in nodes
                                  if n['kind'] in ('door', 'spawn', 'inspect', 'rest', 'anchor', 'pickup'))
            if clear:
                tex = _DRESS_TEXTURES['plant'][(seed + placed) % len(_DRESS_TEXTURES['plant'])]
                out.append({'kind': 'prop', 'name': 'DressPlant%d' % placed, 'tex': tex, 'x': sx, 'y': sy,
                            'col': [10, 6], 'off': [0, -3], 'color': '#3f6f4f'})
                boxes.append((sx - 8, sy - 24, sx + 8, sy))
                placed += 1
    return [finish_prop(n) for n in out]


def layout_of(spec):
    lay = spec['layout']
    if isinstance(lay, dict):
        lay = templates.layout(**lay)
    return '\n'.join(lay)


def options_of(spec):
    opts = {}
    for k, v in spec.get('options', {}).items():
        opts[k] = tuple(v['color']) if isinstance(v, dict) and set(v) == {'color'} else v
    return opts


def scene_path(rid):
    return os.path.join(ROOT, 'scenes', 'locations', rid + '.tscn')


def write_tscn(path, loc_id, name_key, palette, layout, nodes, margin=0, opts=None):
    import json as _j
    opts=opts or {}
    ext=[('Script','res://scripts/world/location.gd','1_loc'),('Script','res://scripts/world/tile_painter.gd','2_paint'),
         ('PackedScene','res://scenes/props/world_prop.tscn','3_prop'),('Script','res://scripts/world/spawn_point.gd','4_spawn'),
         ('Script','res://scripts/interaction/inspect_interactable.gd','5_inspect'),('Script','res://scripts/interaction/door_interactable.gd','6_door'),
         ('Script','res://scripts/interaction/rest_interactable.gd','7_rest'),('PackedScene','res://scenes/npcs/npc.tscn','8_npc'),
         ('Script','res://scripts/world/veil_shimmer.gd','9_shimmer'),('Script','res://scripts/world/conditional_visibility.gd','10_cond'),
         ('Script','res://scripts/world/npc_anchor.gd','11_anchor'),('PackedScene','res://scenes/combat/echo_enemy.tscn','12_enemy'),
         ('Script','res://scripts/combat/encounter.gd','13_encounter'),('PackedScene','res://scenes/combat/census_taker.tscn','14_boss'),
         ('Script','res://scripts/combat/boss_arena.gd','15_arena'),('PackedScene','res://scenes/world/item_pickup.tscn','16_pickup'),
         ('PackedScene','res://scenes/world/repair_spot.tscn','17_spot'),('PackedScene','res://scenes/world/screen_interactable.tscn','18_screen'),
         ('PackedScene','res://scenes/world/junk_pile.tscn','19_junk')]
    if any(n['kind'] == 'screen' and n.get('screen', '').startswith('photo:') for n in nodes):
        ext.append(('Script', 'res://scripts/life/postcard_spot.gd', 'postcard_spot'))
    if any(n['kind'] == 'signal_view' for n in nodes):
        ext.append(('Script', 'res://scripts/world/carrow_signal_view.gd', 'carrow_signal_view'))
    if any(n['kind'] == 'beacon' for n in nodes):
        ext.append(('Script', 'res://scripts/world/lighthouse_beacon.gd', 'lighthouse_beacon'))
    if any(n['kind'] == 'plot' for n in nodes):
        ext.append(('Script', 'res://scripts/farm/farm_plot.gd', '%d_plot' % (len(ext) + 1)))
    if any(n['kind'] == 'forage' for n in nodes):
        ext.append(('Script', 'res://scripts/farm/forage_spot.gd', '%d_forage' % (len(ext) + 1)))
    if any(n['kind'] == 'critter' for n in nodes):
        ext.append(('Script', 'res://scripts/farm/critter.gd', '%d_critter' % (len(ext) + 1)))
    for n in nodes:  # bosses other than the Census Taker bring their own scene
        if n['kind'] == 'boss' and n.get('scene') and not any(e[1] == n['scene'] for e in ext):
            ext.append(('PackedScene', n['scene'], f'{len(ext) + 1}_boss_{n["name"].lower()}'))
    L=['[gd_scene format=3]','']
    for t,p,i in ext: L.append(f'[ext_resource type="{t}" path="{p}" id="{i}"]')
    L+=['',f'[node name="{loc_id.title().replace("_","")}" type="Node2D"]','script = ExtResource("1_loc")',f'location_id = &"{loc_id}"',f'name_key = "{name_key}"']
    if margin: L.append(f'camera_margin_tiles = {margin}')
    for k,v in opts.items():
        if isinstance(v,bool): L.append(f'{k} = {"true" if v else "false"}')
        elif isinstance(v,dict): L.append(f'{k} = {_j.dumps(v)}')
        elif isinstance(v,tuple): L.append(f'{k} = Color({v[0]}, {v[1]}, {v[2]}, {v[3]})')
        elif isinstance(v,str) and k.endswith('_id'): L.append(f'{k} = &"{v}"')
        else: L.append(f'{k} = {_j.dumps(v)}')
    lay=layout
    L+=['','[node name="Ground" type="TileMapLayer" parent="."]','script = ExtResource("2_paint")',f'palette_id = "{palette}"',f'layout = "{lay}"']
    L+=['','[node name="FloorDecor" type="Node2D" parent="."]','','[node name="Entities" type="Node2D" parent="."]','y_sort_enabled = true','','[node name="SpawnPoints" type="Node2D" parent="."]','','[node name="NpcAnchors" type="Node2D" parent="."]']
    def psa(a): return 'PackedStringArray(' + ', '.join(f'"{s}"' for s in a) + ')'
    def v(x,y): return f'Vector2({x:g}, {y:g})'
    for n in nodes:
        k=n['kind']; L.append('')
        if k=='prop':
            L.append(f'[node name="{n["name"]}" parent="{n["layer"]}" instance=ExtResource("3_prop")]')
            L+= [f'position = {v(n["x"],n["y"])}', f'texture_path = "{n["tex"]}"', f'placeholder_size = Vector2i({n["ph"][0]}, {n["ph"][1]})',
                 f'placeholder_color = Color.html("{n["color"]}")' if False else f'placeholder_color = Color({",".join(f"{c/255:.3f}" for c in bytes.fromhex(n["color"][1:]))}, 1)',
                 f'collision_size = {v(*n["col"])}', f'collision_offset = {v(*n["off"])}']
            if n.get('ground_veneer'): L.append('ground_veneer = true')
            if n.get('draw_offset'): L.append(f'draw_offset = {v(*n["draw_offset"])}')
            if n.get('region'): L.append('region = Rect2(%d, %d, %d, %d)' % tuple(n['region']))
            lt = light_of(n)
            if lt:
                L += ['light_color = Color(%.2f, %.2f, %.2f, 1)' % lt[0], f'light_offset = {v(0, lt[1])}', f'light_radius = {lt[2]:g}']
                if n.get('light', {}).get('show_if'):
                    L.append(f'light_show_if = {_j.dumps(n["light"]["show_if"])}')
            if casts_shadow(n):
                L.append('casts_shadow = true')
            for ch in n['children']:
                L+=['',f'[node name="{ch}" type="Node" parent="{n["layer"]}/{n["name"]}"]','script = ExtResource("9_shimmer")']
            if n.get('show_if') is not None:
                L+=['',f'[node name="Condition" type="Node" parent="{n["layer"]}/{n["name"]}"]','script = ExtResource("10_cond")',f'show_if = {_j.dumps(n["show_if"])}']
        elif k=='spawn':
            L+=[f'[node name="{n["name"]}" type="Marker2D" parent="SpawnPoints"]',f'position = {v(n["x"],n["y"])}','script = ExtResource("4_spawn")',f'spawn_id = &"{n["id"]}"',f'facing = {v(*n["facing"])}']
        elif k in ('inspect','door','rest'):
            sid={'inspect':'5_inspect','door':'6_door','rest':'7_rest'}[k]
            L+=[f'[node name="{n["name"]}" type="Area2D" parent="Entities"]',f'position = {v(n["x"],n["y"])}',f'script = ExtResource("{sid}")',
                f'interaction_id = &"{n["id"]}"', f'area_size = {v(*n["area"])}']
            if 'prompt' in n: L.append(f'prompt_key = "{n["prompt"]}"')
            if 'priority' in n: L.append(f'interaction_priority = {n["priority"]}')
            if k in ('inspect', 'rest') and n.get('dialogue'):
                L.append(f'dialogue_id = &"{n["dialogue"]}"')
            if k=='inspect':
                if n.get('speaker'): L.append(f'speaker_key = "{n["speaker"]}"')
                if n.get('lines'): L.append(f'lines = {psa(n["lines"])}')
                if n.get('flag'): L.append(f'sets_flag = &"{n["flag"]}"')
                if n.get('repeat'): L.append(f'repeat_lines = {psa(n["repeat"])}')
            if k=='door':
                L+=[f'target_scene_id = &"{n["scene"]}"',f'target_spawn_id = &"{n["spawn"]}"']
                if n.get('required_flag'): L.append(f'required_flag = &"{n["required_flag"]}"')
                if n.get('locked'): L.append(f'locked_lines = {psa(n["locked"])}')
            if n.get('show_if') is not None:
                L+=['',f'[node name="Condition" type="Node" parent="Entities/{n["name"]}"]','script = ExtResource("10_cond")',f'show_if = {_j.dumps(n["show_if"])}']
        elif k=='signal_view':
            L+=[f'[node name="{n["name"]}" type="Node2D" parent="FloorDecor"]',f'position = {v(n["x"],n["y"])}',
                'script = ExtResource("carrow_signal_view")']
        elif k=='beacon':
            L+=[f'[node name="{n["name"]}" type="Node2D" parent="."]',f'position = {v(n["x"],n["y"])}',
                'z_index = 1','script = ExtResource("lighthouse_beacon")']
        elif k=='anchor':
            L+=[f'[node name="{n["name"]}" type="Marker2D" parent="NpcAnchors"]',f'position = {v(n["x"],n["y"])}','script = ExtResource("11_anchor")',f'anchor_id = &"{n["id"]}"']
        elif k=='enemy':
            L+=[f'[node name="{n["name"]}" parent="Entities" instance=ExtResource("12_enemy")]',f'position = {v(n["x"],n["y"])}',f'enemy_id = &"{n["id"]}"']
            if n.get('variant'): L.append(f'variant = "{n["variant"]}"')
        elif k=='boss':
            bid = next(e[2] for e in ext if e[1] == n['scene']) if n.get('scene') else '14_boss'
            L+=[f'[node name="{n["name"]}" parent="Entities" instance=ExtResource("{bid}")]',f'position = {v(n["x"],n["y"])}']
            for k, val in n.get('set', {}).items():  # per-instance exports, e.g. a boss's pattern
                L.append(f'{k} = ' + (f'"{val}"' if isinstance(val, str) else json.dumps(val)))
        elif k=='arena':
            L+=[f'[node name="BossArena" type="Area2D" parent="."]',f'position = {v(n["x"],n["y"])}','script = ExtResource("15_arena")',
                f'boss_path = NodePath("../Entities/{n["boss"]}")',f'engaged_flag = &"{n["flag"]}"',f'area_size = {v(*n["size"])}']
        elif k=='pickup':
            L+=[f'[node name="{n["name"]}" parent="Entities" instance=ExtResource("16_pickup")]',f'position = {v(n["x"],n["y"])}',
                f'interaction_id = &"{n["flag"].replace(".","_")}"',f'item_id = &"{n["item"]}"',f'pickup_flag = &"{n["flag"]}"']
            if n.get('prompt'): L.append(f'prompt_key = "{n["prompt"]}"')
            if n.get('show_if') is not None:
                L+=['',f'[node name="Condition" type="Node" parent="Entities/{n["name"]}"]','script = ExtResource("10_cond")',f'show_if = {_j.dumps(n["show_if"])}']
        elif k in ('spot','screen','junk'):
            rid={'spot':'17_spot','screen':'18_screen','junk':'19_junk'}[k]
            if k == 'screen' and n['screen'].startswith('photo:'):
                L+=[f'[node name="{n["name"]}" type="Area2D" parent="Entities"]',
                    f'position = {v(n["x"],n["y"])}','script = ExtResource("postcard_spot")',f'interaction_id = &"{n["id"]}"',
                    f'area_size = {v(*n.get("area", [16,16]))}']
            else:
                L+=[f'[node name="{n["name"]}" parent="Entities" instance=ExtResource("{rid}")]',f'position = {v(n["x"],n["y"])}',f'interaction_id = &"{n["id"]}"']
            if k=='spot': L.append(f'spot_id = &"{n["spot"]}"')
            if k=='screen': L.append(f'screen = "{n["screen"]}"')
            if n.get('prompt'): L.append(f'prompt_key = "{n["prompt"]}"')
            if n.get('show_if') is not None:
                L+=['',f'[node name="Condition" type="Node" parent="Entities/{n["name"]}"]','script = ExtResource("10_cond")',f'show_if = {_j.dumps(n["show_if"])}']
        elif k=='plot':
            pid = next(e[2] for e in ext if e[1].endswith('farm_plot.gd'))
            L+=[f'[node name="{n["name"]}" type="Area2D" parent="Entities"]',f'position = {v(n["x"],n["y"])}',f'script = ExtResource("{pid}")',
                f'interaction_id = &"plot_{n["id"]}"', f'plot_id = &"{n["id"]}"']
        elif k=='forage':
            fid = next(e[2] for e in ext if e[1].endswith('forage_spot.gd'))
            L+=[f'[node name="{n["name"]}" type="Area2D" parent="Entities"]',f'position = {v(n["x"],n["y"])}',f'script = ExtResource("{fid}")',
                f'interaction_id = &"forage_{n["id"]}"', f'forage_id = &"{n["id"]}"', f'item_id = &"{n["item"]}"', f'amount = {n.get("amount", 1)}',
                f'texture_path = "{resolve_tex(n["tex"])}"']
            if n.get('picked'): L.append(f'picked_texture_path = "{resolve_tex(n["picked"])}"')
        elif k=='critter':
            cid = next(e[2] for e in ext if e[1].endswith('critter.gd'))
            L+=[f'[node name="{n["name"]}" type="Node2D" parent="Entities"]',f'position = {v(n["x"],n["y"])}',f'script = ExtResource("{cid}")',
                f'texture_path = "{resolve_tex(n["tex"])}"', f'frame_size = {n.get("frame", 16)}',
                'pen = Rect2(%g, %g, %g, %g)' % tuple(n.get('pen', [-24, -16, 48, 32])), f'speed = {n.get("speed", 10.0)}']
            if n.get('hen'): L.append(f'hen = {n["hen"]}')
            if n.get('show_if') is not None:
                L+=['',f'[node name="Condition" type="Node" parent="Entities/{n["name"]}"]','script = ExtResource("10_cond")',f'show_if = {_j.dumps(n["show_if"])}']
        elif k=='encounter':
            L+=[f'[node name="Encounter" type="Node" parent="."]','script = ExtResource("13_encounter")',f'clear_flag = &"{n["flag"]}"']
        elif k=='npc':
            L+=[f'[node name="{n["name"]}" parent="Entities" instance=ExtResource("8_npc")]',f'position = {v(n["x"],n["y"])}',
                f'npc_id = &"{n["id"]}"',f'name_key = "{n["speaker"]}"',f'premade = "{n["premade"]}"',f'facing = {n["facing"]}',
                f'lines = {psa(n["lines"])}', f'repeat_lines = {psa(n["repeat"])}', f'sets_flag = &"{n["flag"]}"']
    open(path,'w').write('\n'.join(L)+'\n')


BLOB = json.load(open(os.path.join(ROOT, 'data', 'tiles', 'blob47.json')))


def blob_mask(rows, x, y, joins):
    """Same as TilePainter.blob_mask."""
    def same(dx, dy):
        yy, xx = y + dy, x + dx
        if yy < 0 or yy >= len(rows) or xx < 0 or xx >= len(rows[yy]):
            return True
        return rows[yy][xx] in joins
    n, e, s, w = same(0, -1), same(1, 0), same(0, 1), same(-1, 0)
    m = (1 if n else 0) | (4 if e else 0) | (16 if s else 0) | (64 if w else 0)
    if n and e and same(1, -1): m |= 2
    if s and e and same(1, 1): m |= 8
    if s and w and same(-1, 1): m |= 32
    if n and w and same(-1, -1): m |= 128
    return m


def under_char(rows, x, y, joins, fallback):
    for dx, dy in [(0, -1), (1, 0), (0, 1), (-1, 0), (1, -1), (1, 1), (-1, 1), (-1, -1)]:
        yy, xx = y + dy, x + dx
        if 0 <= yy < len(rows) and 0 <= xx < len(rows[yy]):
            c = rows[yy][xx]
            if c not in joins and c not in ' .':
                return c
    return fallback


def preview_prop(n):
    """Match WorldProp's atlas crop and complete window jambs in the preview."""
    path = local(n['tex'])
    with Image.open(path) as src:
        im = src.convert('RGBA')
    if n.get('region'):
        x, y, w, h = n['region']
        im = im.crop((x, y, x + w, y + h))
    elif im.size == (32, 48) and os.path.basename(path) in WINDOW_ENDS:
        frame = os.path.join(os.path.dirname(path), WINDOW_ENDS[os.path.basename(path)])
        right = im.crop((0, 0, 16, 48)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        if os.path.isfile(frame):
            with Image.open(frame) as src:
                if src.size == (16, 48):
                    right = src.convert('RGBA')
        im.paste(right, (16, 0))  # replace transparent pixels too, just as blit_rect does
    if n.get('flip'):
        im = im.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    return im


def preview(out, palette, layout, nodes, clean=False):
    """Debug picture: tiles, props, NPCs, interaction areas and markers.
    clean=True: only tiles and always-visible props (for the city map)."""
    rows=layout.split('\n'); W=max(map(len,rows)); H=len(rows)
    img=Image.new('RGBA',(W*16,H*16),(20,20,28,255)); P=PAL[palette]; cache={}
    def tile(t, c, x, y):
        if t not in cache: cache[t]=Image.open(local(t)).convert('RGBA')
        img.alpha_composite(cache[t].crop((c[0]*16,c[1]*16,c[0]*16+16,c[1]*16+16)),(x*16,y*16))
    def plain(b, x, y):
        opts=b['tiles']; g=b.get('grid'); h=(x*73856093)^(y*19349663)
        c=opts[(y%g[1])*g[0]+(x%g[0])] if g else (opts[abs(h)%len(opts)] if len(opts)>1 else opts[0])
        tile(b['texture'], c, x, y)
    over=[]
    for y,row in enumerate(rows):
        for x,ch in enumerate(row):
            if ch in ' .': continue
            b=P[ch]
            if 'blob' in b:
                joins=ch+b.get('joins','')
                m=blob_mask(rows,x,y,joins)
                c=BLOB['tiles'].get(str(m),BLOB['tiles']['255'])
                over.append((BLOB['sheet'],(c[0],b['blob']*4+c[1]),x,y))
                if m!=255 or not b.get('opaque'):
                    u=b.get('under_all') or under_char(rows,x,y,joins,b.get('under',''))
                    if u in P and 'blob' not in P[u]: plain(P[u],x,y)
                d=b.get('decor')
                if d and m==255 and (abs((x*92837111)^(y*689287499)^0x5bd1e995)%1000)<int(d['density']*1000):
                    o=d['tiles']; over.append((d['texture'],o[abs((y*73856093)^(x*19349663))%len(o)] if len(o)>1 else o[0],x,y))
                continue
            plain(b,x,y)
    over.sort(key=lambda o: o[0]!=BLOB['sheet'])
    for t,c,x,y in over: tile(t,c,x,y)
    drawables=[]
    for n in nodes:
        if n['kind']=='prop' and not (clean and n.get('show_if')):
            im=preview_prop(n)
            dx, dy = n.get('draw_offset', (0, 0))
            drawables.append((n['layer']!='FloorDecor', n['y'], im, n['x']-im.width//2+dx, n['y']-im.height+dy))
        if n['kind']=='npc':
            im=Image.open(SRC['modern_interiors']+f'/2_Characters/Character_Generator/0_Premade_Characters/16x16/{n["premade"]}.png').convert('RGBA')
            col={0:0,1:6,2:12,3:18}[n['facing']]; fr=im.crop((col*16,32,col*16+16,64)); drawables.append((True,n['y'],fr,n['x']-8,n['y']-32))
        if n['kind']=='forage':
            im=Image.open(local(resolve_tex(n['tex']))).convert('RGBA')
            drawables.append((True,n['y']+6,im,n['x']-im.width//2,n['y']+6-im.height))
        if n['kind']=='critter':
            im=Image.open(local(resolve_tex(n['tex']))).convert('RGBA'); s=n.get('frame',16)
            drawables.append((True,n['y'],im.crop((3*s,0,4*s,s)),n['x']-s//2,n['y']-s))
    drawables.sort(key=lambda d:(d[0],d[1]))
    for _,_,im,x,y in drawables: img.alpha_composite(im,(int(x),int(y)))
    if clean:
        img.save(out)
        return
    from PIL import ImageDraw; d=ImageDraw.Draw(img)
    for n in nodes:
        if n['kind'] in ('inspect','door','rest'):
            ax,ay=n['area']; d.rectangle([n['x']-ax/2,n['y']-ay/2,n['x']+ax/2,n['y']+ay/2],outline=(255,255,0,255))
        if n['kind']=='prop' and n['col'][0]>0:
            cx,cy=n['x']+n['off'][0],n['y']+n['off'][1]; w,h=n['col']; d.rectangle([cx-w/2,cy-h/2,cx+w/2,cy+h/2],outline=(255,0,0,160))
        if n['kind']=='spawn': d.ellipse([n['x']-3,n['y']-3,n['x']+3,n['y']+3],fill=(0,255,255,255))
        if n['kind']=='anchor': d.rectangle([n['x']-3,n['y']-3,n['x']+3,n['y']+3],fill=(255,140,0,255)); d.text((n['x']+4,n['y']-10),n['id'][:10],fill=(255,200,0,255))
        if n['kind'] in ('spot','screen','junk'): d.rectangle([n['x']-5,n['y']-5,n['x']+5,n['y']+5],outline=(0,200,255,255))
        if n['kind'] in ('boss','pickup'): d.rectangle([n['x']-6,n['y']-14,n['x']+6,n['y']],outline=(255,0,255,255))
        if n['kind']=='enemy': d.ellipse([n['x']-5,n['y']-5,n['x']+5,n['y']+5],outline=(255,60,60,255))
    img.resize((img.width*2,img.height*2),Image.NEAREST).save(out)


# Arena dressing ("scatter"): the Veil's fighting floors stay open in the
# middle, but nobody leaves a platform or a basement that bare. Seats,
# machines and luggage stand along the edges; litter, cracks and papers lie
# about the floor (decals, no collision). Deterministic for a given place.
_SUB = '@subway/'
SCATTER_KITS = {
    'station': {
        'edge': ['Black_Triple_Wait_Seat_1', 'Orange_Triple_Wait_Seat_1', 'Drink_Machine_Front', 'Coffee_Machine_Front',
                 'Plant_Vase_1', 'Black_Couple_Wait_Seat_1', 'Brown_Baggage_1', 'Black_Baggage', 'Orange_Couple_Wait_Seat_2',
                 'Plant_Vase_2', 'Green_Baggage', 'Brown_Baggage_2'],
        'decal': ['Crack_1', 'Crack_2', 'Crack_3', 'Crack_4', 'Crack_5', 'Ground_Paper_1', 'Ground_Paper_2', 'Pressed_Can_1',
                  'Pressed_Can_2', 'Plastic_Bag_1', 'Plastic_Bag_3', 'Bottle_1', 'Example_Crack_4'],
        'alias': _SUB, 'every': 5, 'density': 0.09,
    },
    'archive': {
        'edge': ['@basement/%d.png' % i for i in (17, 40, 1, 18, 43, 64, 16, 41, 2, 44, 39, 3)],
        'decal': ['Ground_Paper_1', 'Ground_Paper_2', 'Ground_Paper_1', 'Crack_2', 'Crack_6', 'Example_Crack_3', 'Plastic_Bag_2'],
        'alias': _SUB, 'every': 4, 'density': 0.12,
    },
}


def scatter(nodes, layout, opts, rid):
    kit = SCATTER_KITS[opts.get('kit', 'station')]
    rows = layout.split('\n')
    H, W = len(rows), max(len(r) for r in rows)
    floor_ch = set(opts.get('floor', 'gpf'))
    floor = {(x, y) for y, r in enumerate(rows) for x, ch in enumerate(r) if ch in floor_ch}
    seed = sum(map(ord, rid)) + int(opts.get('seed', 0))
    rng = __import__('random').Random(seed)
    # Keep clear of everything already placed or used.
    keep = []
    for n in nodes:
        x, y = n.get('x'), n.get('y')
        if x is None or y is None:
            continue
        if n['kind'] == 'prop':
            w, h = n.get('ph', (16, 16))
            keep.append((x - w / 2 - 4, y - h - 4, x + w / 2 + 4, y + 6))
        else:
            keep.append((x - 24, y - 24, x + 24, y + 24))

    def clear(box):
        return all(box[2] <= k[0] or box[0] >= k[2] or box[3] <= k[1] or box[1] >= k[3] for k in keep)

    def tex(name):
        return name if name.startswith('@') else kit['alias'] + name + '.png'

    raw = []
    # Edge pieces: along the floor's bottom edge (cells with a wall below)
    # and its left and right ends, one every few tiles.
    edge_cells = sorted(c for c in floor if (c[0], c[1] + 1) not in floor)
    side_cells = sorted(c for c in floor if ((c[0] - 1, c[1]) not in floor and c[0] - 1 >= 0 and rows[c[1]][c[0] - 1] == '#')
                        or ((c[0] + 1, c[1]) not in floor and c[0] + 1 < W and rows[c[1]][c[0] + 1:c[0] + 2] == '#'))
    k = rng.randrange(len(kit['edge']))
    last = -99
    for (cx, cy) in edge_cells + side_cells:
        if abs(cx - last) < kit['every'] and (cx, cy) in edge_cells:
            continue
        if rng.random() < 0.35:
            continue
        name = kit['edge'][k % len(kit['edge'])]
        k += 1
        t = tex(name)
        w, h = size(resolve_tex(t))
        x, y = cx * 16 + 8, cy * 16 + 15
        box = (x - w / 2, y - h, x + w / 2, y + 2)
        if not clear(box):
            continue
        if not all(((int(bx) // 16), cy) in floor for bx in (box[0] + 1, box[2] - 1)):
            continue
        keep.append(box)
        raw.append({'kind': 'prop', 'name': 'Scatter%d_%d' % (x, y), 'tex': t, 'x': x, 'y': y,
                    'col': [max(4, w - 4), 6], 'off': [0, -3]})
        last = cx
    # Floor litter.
    for (cx, cy) in sorted(floor):
        if rng.random() > kit['density']:
            continue
        name = kit['decal'][rng.randrange(len(kit['decal']))]
        x, y = cx * 16 + rng.randrange(2, 14), cy * 16 + rng.randrange(6, 16)
        if not clear((x - 6, y - 10, x + 6, y)):
            continue
        raw.append({'kind': 'prop', 'name': 'Litter%d_%d' % (x, y), 'tex': tex(name), 'x': x, 'y': y,
                    'col': [0, 0], 'off': [0, 0], 'layer': 'FloorDecor'})
    return expand(raw, rid)


def load_spec(rid):
    return json.load(open(os.path.join(REGIONS, rid + '.json')))


def all_ids():
    return sorted(f[:-5] for f in os.listdir(REGIONS) if f.endswith('.json') and not f.startswith('_'))


def build(rid, out_path, want_preview=False, clean_preview=False):
    spec = load_spec(rid)
    if spec['id'] != rid:
        raise SystemExit(f'{rid}.json: id is {spec["id"]}')
    nodes = expand(spec['nodes'], rid)
    lay = layout_of(spec)
    if spec.get('dress'):
        nodes += dress(nodes, lay, spec['dress'], rid)
    if spec.get('scatter'):
        nodes += scatter(nodes, lay, spec['scatter'], rid)
    if out_path is not None:
        write_tscn(out_path, rid, spec['name_key'], spec['palette'], lay, nodes,
                   margin=spec.get('camera_margin_tiles', 0), opts=options_of(spec))
    if want_preview:
        os.makedirs(PREVIEWS, exist_ok=True)
        preview(os.path.join(PREVIEWS, rid + '.png'), spec['palette'], lay, nodes, clean=clean_preview)
    return nodes


def dump_canonical(spec):
    """One node per line: diffs stay readable."""
    lines = ['{']
    keys = [k for k in spec if k not in ('layout', 'nodes')]
    for k in keys:
        lines.append(f' {json.dumps(k)}: {json.dumps(spec[k], ensure_ascii=False)},')
    lay = spec['layout']
    if isinstance(lay, list):
        lines.append(' "layout": [')
        lines += [f'  {json.dumps(r)},' for r in lay]
        lines[-1] = lines[-1].rstrip(',')
        lines.append(' ],')
    else:
        lines.append(f' "layout": {json.dumps(lay)},')
    lines.append(' "nodes": [')
    lines += [f'  {json.dumps(n, ensure_ascii=False)},' for n in spec['nodes']]
    lines[-1] = lines[-1].rstrip(',')
    lines += [' ]', '}']
    return '\n'.join(lines) + '\n'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('ids', nargs='*')
    ap.add_argument('--preview', action='store_true', help='also write build/region_previews/<id>.png')
    modes = ap.add_mutually_exclusive_group()
    modes.add_argument('--check', action='store_true', help='compare with committed scenes, write nothing')
    modes.add_argument('--format', action='store_true', help='rewrite the JSON specs canonically')
    modes.add_argument('--preview-only', action='store_true', help='draw static room cards without rewriting .tscn files')
    a = ap.parse_args()
    ids = a.ids or all_ids()
    if a.format:
        for rid in ids:
            p = os.path.join(REGIONS, rid + '.json')
            text = dump_canonical(json.load(open(p)))
            open(p, 'w').write(text)
        print(f'formatted {len(ids)} specs')
        return
    if not os.path.isdir(SRC['modern_exteriors']):
        raise SystemExit('LimeZu art not found in assets/limezu (git submodule update --init)')
    stale = []
    for rid in ids:
        target = scene_path(rid)
        if a.preview_only:
            build(rid, None, want_preview=True, clean_preview=True)
        elif a.check:
            tmp = target + '.check'
            build(rid, tmp)
            same = os.path.exists(target) and open(tmp).read() == open(target).read()
            os.remove(tmp)
            if not same:
                stale.append(rid)
        else:
            nodes = build(rid, target, a.preview)
            print(f'{rid}: {len(nodes)} nodes')
    if a.preview_only:
        print(f'{len(ids)} static previews written')
    if a.check:
        if stale:
            raise SystemExit('stale scenes (run tools/regions/build_regions.py): ' + ', '.join(stale))
        print(f'{len(ids)} scenes up to date')


if __name__ == '__main__':
    main()
