#!/usr/bin/env python3
"""Asset checks.

Always (CI, no art needed):
  * the public repository tracks no image/audio/archive files from the LimeZu
    packs (their license forbids redistribution) — only assets/audio/sfx/*.wav,
    generated audio, the pinned Greyford title painting and the assets/limezu link;
Only when the private art submodule is present (assets/limezu):
  * every texture a scene, palette or data file references exists;
  * a prop's placeholder size matches the real texture (so the game looks the
    same with and without art) and its region fits inside the texture;
  * every palette tile coordinate is inside its tileset.

Usage: python3 tools/validate_assets.py
"""
import hashlib, glob, json, os, re, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
os.chdir(ROOT)
ART = 'assets/limezu'
errors, notes = [], []
ORIGINAL_PROPS = {
    'assets/original/greyford-item-icons.png': '9db7ecdb59f9e2ec6fdcb3ada0aaca25b1716440bc0fc5fe2dec07c76f6231cd',
    'assets/original/salt-cache-open.png': '79a9ac46872a707ef4583eafb95199f3b146e35e39010d897b91e0fea53161c4',
    'assets/original/salt-cache-crack.png': 'a754281f355aafaf11ad519e5d79b9762d44de254dc4e444e2718fbb18741146',
    'assets/original/rook-repair-toolkit.png': 'dd55bdbcce036682dde6d9f29fcc7a012f8594bb4290a7ec0bd7d49522cd69c5',
    'assets/original/rook-stamped-crate.png': '3211101d16917e8317c0ffd1bdf703ea9ae077b1c0d95781de6bdfeae667e5b8',
    'assets/original/rook-repair-bench.png': 'd3d9e6032af8ac6fd02c28d85ff7bd9307141100b8a9179f110345c15af84ad8',
    'assets/original/rook-radio-console.png': '2df86399b6ac7dcb895c5c17f95f6780fd3fa15871dc637597c599c1bda30be0',
    'assets/original/rook-parts-rack.png': 'b66f78423e018ff7e95b0685ad676f13e6de397428d2ed24180d1167f90a1b28',
    'assets/original/rook-open-ledger.png': '020b3418186b4952db9f4ac6ba63cccee8739da2a1e762c0630a96a0b031ddb9',
    'assets/original/rook-hardware-stand.png': 'dc69b8b390e263e046be224e62764337d1db04ae5d945cabe437f8ffc1fc84d7',
    'assets/original/rook-checkout.png': 'acdd6980985be457ccd6814dfb202b04d59bcf6cbe0dd2c3520600049dbebf30',
    'assets/original/greyford-landlord-desk.png': '0eaee2ed74b52fd1626deac5b80db71699e3fe67b77553a02917235d18d82a3d',
    'assets/original/greyford-enamel-stove.png': 'c24778b27bb93d9d4d263adc45a378dab03a5527499bce530994ebc524b1b862',
    'assets/original/dry-archive-index-cabinets.png': 'eee138ffc4552867a7f465f8a865bf95a957354fce6d7cad3453765b316d6429',
    'assets/original/underpass-quay-stair.png': 'b9057ed21655649f6799d6293b23a672457378fab34fbb4d4cc724579fa93c92',
    'assets/original/underpass-stone-iron.png': 'aae0c7d93562da1a13a70dc32704650c023bebe27538abfe715d52d87a9ecdab',
    'assets/original/underpass-steel-lamp.png': '4311889256d647c0fdd67a4ab5a5920339f9fbec07b9ca718888ccf55df2eac0',
    'assets/original/underpass-archive-threshold.png': '93d8544702723a3a193ec49118f24f4e84ed2c1ccfeeda7a564142e07ebbdaeb',
    'assets/original/dry-archive-shelves.png': '1bba549c35299c13b3bd7db038c1d12f08655b05388b5af4746977a8e156e5ae',
    'assets/original/dry-archive-resonator.png': '9cba0049335f0702f5d8b6d26fac9f87081874af23e16470b17a9afcdf84dcb1',
    'assets/original/dry-archive-record-table.png': 'aef3c9411d310a4ace09ade32e6a811675950bb60a15915e02e8f6ad1364a57a',
    'assets/original/ashbridge-stone-floor.png': 'beab59d033b08d2dbb0c03dc44ad5fde3a8d5a8b7d1cc49da687b3c6f9a754df',
    'assets/original/ashbridge-bookshop.png': '743ba3788cd4559b68d72b269190fe525b7b7f5337273538d49189716c2b03df',
    'assets/original/ashbridge-census-display.png': '448168042e10975b7a2bc093c48c3c4bfa14655e067f331dcd56531283fbc278',
    'assets/original/ashbridge-museum-facade.png': '4442914f48012f7197dff0db19ca3a5d87f879338e6123c8c4414beb64ebe1f6',
    'assets/original/ashbridge-town-model.png': '67524dfc2960f4973b778884e19c466fa69bf38e56120f0311edebb25246d3f3',
    'assets/original/ropeworks-shed-threshold.png': '6f4fec7a43c6dd40285cbc2be8c358f5ef3a77754d1b0bb2e02bde2ac3bfdb4a',
    'assets/original/ropewalk-hemp-line.png': '10e6da8e43ca4773107f5bbc5932a1d3d36436051258598477f881dce82fe49b',
    'assets/original/ropeworks-brass-plate.png': '23ab096f3a5be270723d3e7d921ec48b67ec5224b3280434ed719391b15c0708',
    'assets/original/ropeworks-notice-board.png': '5e4ac3347c86c5767ceaa1b99ade9617c002715e9d50670c816a25d0e8cd688e',
    'assets/original/ropeworks-time-cards.png': '4b579661ad0e44708f334c774e00271379834777d5aeb1016440d5afaa113da8',
    'assets/original/ropeworks-work-lamp.png': '71d20c64d6aac1c20f5d94286a2ff686e8c64e6a6b44b9e14236353fcb9e4b49',
    'assets/original/millstone-bar.png': 'b9c746d282b62bcf63ea6c554b92969a0e14ccafa0e5f03c9067e5cf735c947e',
    'assets/original/millstone-split-stone.png': '180df4bc4f07d55f29208c2976043905f571e4f4bdda9d9554309dadf7e71de0',
    'assets/original/greyford-photo-notice.png': '634623b5a7df206ebc5b706139c2a8aab339f880638191ab05a3cf8e0a11de9b',
    'assets/original/mooring-dominoes.png': 'f5c5bc8cd3b0eb4e3ef1a30cca76dcf52e4e53ee2e94a1e177f2b82fbc59360d',
    'assets/original/millwood-buoy-red.png': 'c216d04b328b37d81cdf4c7264fef72674861b63f686e9f0a76b0ff11b1decdd',
    'assets/original/millwood-buoy-green.png': '48085a49c3347fcdc79d7f1f3c2ea98abc088b0e9dd01e300a0c464d3b4c4139',
    'assets/original/millwood-jetty-post.png': '18c1337d3db245bc232d49e4fd2c4b186bddc51c8a709152219e5673e705608b',
    'assets/original/millwood-freshwater.png': '713fababc32e2d544617fae79df90b9f164520a44d4f82d472d38f1267a2310e',
    'assets/original/millwood-lake-bank.png': 'd7623f87c3a4629b6a68e9be1c8656334f87b50fc766c399753b9c5e5d92e616',
    'assets/original/greyford-football-pitch.png': '8626a2e2e63d1738bee73314ae9cd349c59f4a78f891a29d7d61ff2d925cd727',
    'assets/original/greyford-basketball-court.png': '680e63fb25995a15b193806c86960096e753d4773e8ffbca58a043d177717e4e',
    'assets/original/greyford-park-paving.png': '11915643d891d9c02b73998982797b346bf41d0a35852d1f6a49b56a5349654a',
    'assets/original/greyford-quay-coping.png': '6510009e93fc75991122e3894f0036d84516e4f581ffe0c2f4d837befdf4e12c',
    'assets/original/greyford-tidal-water.png': 'faa5edd0466a3839591e43e166e54d691ac09f38a6ba08c9f091dc0509e231a0',
    'assets/original/veil-oak-door.png': '299ad811d19cb92bccbeffaa621e53fa51caf8a9067c59d661fdb56c3176e91f',
    'assets/original/port-manifest.png': '3ee7c5a46cd3fd5d441cf2065584807d4ca25a2b74f7f8bd41901a2e17c7c8d8',
    'assets/original/passenger-sign.png': '1b2d43e3257d4e9a7032754ab0560b3341a7531bd7840243fbb51d7160c82a88',
    'assets/original/park-match-board.png': '4fd8359bf06059a4e97b42e536c02b22911dd04da23588bf230c209caeaa09d1',
    'assets/original/okafor-bag-rail.png': '929a7736dc18750a2b0fd577a5c021e63ea32f41832323709466add4cef4d620',
    'assets/original/okafor-bench.png': '4f8b789e3a3be87aa724a0bede6ab98f6e922c25ddfbf62c980a19da996c126f',
    'assets/original/okafor-lockers.png': '5c9aebc50af7d3a790e71cfa1e5376142a70113b27c6be58666ede8b11dbe421',
    'assets/original/okafor-reception.png': 'c7d784fb3837f54ccd1ffb17bba7363425395b2c9c37d14596e254f289158adf',
    'assets/original/mooring-back-bar.png': '0cebe5b3afebef32f7e705e509559314d9cce61119c3c0be725a21a91932b901',
    'assets/original/mooring-booth.png': '2a58bd070b8fd6e3f1614b7cc3d70119614f862a6e06c8b1162dd38b1b6bf7b0',
    'assets/original/mooring-chair-east.png': '94c8b8aecf1a0951edca070ba0a753bff2438938bcc9e2a4186d87ed1466cdcf',
    'assets/original/mooring-chair-west.png': '26fe1ce81a5532fd949d19ea4c0b4a345f2a336a7b2681401dade70a9840ac72',
    'assets/original/mooring-counter.png': '4b15d8c6f6fe51d070c12b9b47999e6b1e9eb61d019675c830a391e412222826',
    'assets/original/mooring-storefront.png': 'ef9f0f812f2ad4485239be4e1c66fc52092b6ea2086afcae3fe64712e96fdee1',
    'assets/original/mooring-window-sea.png': 'd42f1360526c362c940eb05727b3b7984563a016fb8fe1272a48dba5d7771d9a',
    'assets/original/mooring-window-town.png': '4c719e5bd698f2ba5cbdfc6f5963c20215ad92ecfdb734b240d192aa9b259b7c',
    # Original pixel art for the chapel; no LimeZu source pixels.
    'assets/original/carrow-chapel.png': '0438641837110360dda82c0f956674d6eacd0fa0da9d98b02a1558da504f077b',
    'assets/original/carrow-chapel-floor.png': 'fb67606aba77597a464b9a93b6405532f6713a95fc3d366069f5c481551de407',
    # Original artwork created for the St Carrow gallery.
    'assets/original/carrow-gallery-beam.png': 'a4322ba1a43fc8705b0cc0fd1c5f6f67b098094b52dc2279cbb1ba440e10408d',
    'assets/original/carrow-gallery-glint.png': 'da36c60c3cf35284f16e7d4cc02448a989cec86ed9259cedeb8daaa2c0c16638',
    'assets/original/carrow-gallery-rail.png': '0c168a52cf27d249049af3c2c33b821db2875b53f3528ae34af679ab7322cbf8',
    # Pixel sprites authored to match the coastal tile atlas.
    'assets/original/carrow-lookout-distant-lighthouse.png': '0ab6d4794db93e6a5b8113f58244d49b740e6e39813877759256824afbed0a33',
    'assets/original/carrow-lookout-lantern.png': '262ea3f01410fb0b931c9bd4cc9272ab442897c7756cdf45ce659e9e0c0c418e',
    'assets/original/carrow-lookout-shore.png': 'fea0289b6e290f38500475935821ef7caac7f6b944811907b98c5a7c612c15c5',
    'assets/original/ward-depot-entry.png': 'e6af39db33c60bfddd1c500d0e179ebdd303cb5a20ad643cf647558cdab8c9ac',
    'assets/original/ward-track-bed.png': 'b014854175bd32da2b976336d77ef9f99f03916fd3bb045fae12c29e40a30f74',
    # Original tunnel-water raster assets.
    'assets/original/flood-surface.png': '5e8aa8c031f9faf20b3c4f2a71e20df713cc5db830b31e9b6bf0f5c6aacadf76',
    'assets/original/flooded-underpass-drains.png': '69d7cad9455087f7a60fbd523cda6f338930e321b684e916a85ac5b939b2b99c',
    'assets/original/anchor-recess-lamp.png': '88426ef82bfad175fcf9ca8dc912a1dde69e0694dc580091b6705df819aa0a7b',
    'assets/original/anchor-engine-plinth.png': '98240166022e5b1ce905c3362545b3e7bddf95b6298a2baecc5ced3a6421e4a8',
    'assets/original/anchor-hall-stone.png': 'a57acf2fa15f7ee7cc65a0bd0d18e054a0e450bc102422a77146a219dd56aab1',
    'assets/original/anchor-engine.png': '331da6e2b4caa6f7e78965d1fb1548f644db80fb4ac2645d1eac204c6f238f09',
    'assets/original/seal-engine.png': '497da8c631f30c0adce5d2fd1487af56619313c653681994d36ffdfdd3d555b2',
}
BINARY = re.compile(r'\.(png|jpe?g|gif|bmp|webp|aseprite|ase|psd|zip|rar|7z|exe|ogg|mp3|ttf|otf)$', re.I)

# --- license guard ---------------------------------------------------------
try:
    tracked = subprocess.check_output(['git', 'ls-files'], text=True).splitlines()
except Exception:  # noqa: BLE001 - not a git checkout (e.g. exported folder)
    tracked = []
for f in tracked:
    if f.startswith(ART + '/'):
        errors.append(f'{f}: art pack files must live only in the private submodule')
    elif f == 'assets/title/greyford.webp':
        # Original Greyford illustration, generated for this project, not pack art.
        # Pin the exact bytes; no other bitmap or replacement is permitted.
        with open(f, 'rb') as art_file:
            if hashlib.sha256(art_file.read()).hexdigest() != 'b493936ee9d1dc8bdc85d9168a14be0014c37388eb457b2bed47a0aeabb82481':
                errors.append(f'{f}: unexpected title artwork; verify rights before updating the hash')
    elif f in ORIGINAL_PROPS:
        with open(f, 'rb') as art_file:
            if hashlib.sha256(art_file.read()).hexdigest() != ORIGINAL_PROPS[f]:
                errors.append(f'{f}: unexpected original prop; verify rights before updating the hash')
    elif BINARY.search(f):
        errors.append(f'{f}: binary asset tracked in the public repo (LimeZu files may not be redistributed)')
    elif f.endswith('.wav') and not f.startswith('assets/audio/sfx/'):
        errors.append(f'{f}: only generated sounds belong in assets/audio/sfx')

# --- art checks ------------------------------------------------------------
have_art = os.path.isdir(os.path.join(ART, 'modern_exteriors'))
if have_art:
    try:
        from PIL import Image
    except ImportError:
        Image = None
        notes.append('Pillow not installed: skipping texture size checks')
    sizes = {}

    def size_of(rel):
        p = rel.removeprefix('res://') if rel.startswith('res://assets/original/') else os.path.join(ART, rel)
        if not os.path.exists(p):
            return None
        if rel not in sizes:
            sizes[rel] = Image.open(p).size if Image else (0, 0)
        return sizes[rel]

    for scene in sorted(glob.glob('scenes/**/*.tscn', recursive=True)):
        text = open(scene, encoding='utf-8').read()
        for block in text.split('\n[node ')[1:]:
            name = block.split('"')[1] if '"' in block else '?'
            m = re.search(r'texture_path = "([^"]+)"', block)
            if not m:
                continue
            tex = m.group(1)
            sz = size_of(tex)
            if sz is None:
                errors.append(f'{scene} {name}: missing texture {tex}')
                continue
            if not Image:
                continue
            reg = re.search(r'region = Rect2\(([\d., -]+)\)', block)
            ph = re.search(r'placeholder_size = Vector2i\((\d+), (\d+)\)', block)
            if reg:
                x, y, w, h = (float(v) for v in reg.group(1).split(','))
                if x + w > sz[0] or y + h > sz[1]:
                    errors.append(f'{scene} {name}: region outside {tex} ({sz[0]}x{sz[1]})')
                want = (int(w), int(h))
            else:
                want = sz
            if ph and (int(ph.group(1)), int(ph.group(2))) != tuple(want):
                errors.append(f'{scene} {name}: placeholder {ph.group(1)}x{ph.group(2)} but texture is {want[0]}x{want[1]}')
    pal = json.load(open('data/tiles/palettes.json', encoding='utf-8'))
    interior_alpha = {}
    for pid, p in pal.items():
        if pid.startswith('_'):
            continue
        for ch, b in p.items():
            if 'blob' in b:
                # Terrain uses an autotile index, not a direct texture.
                b = b.get('decor')
                if not b:
                    continue
            sz = size_of(b['texture'])
            if sz is None:
                errors.append(f'palette {pid}/{ch}: missing texture {b["texture"]}')
                continue
            if not Image:
                continue
            path = b['texture']
            if 'Room_Builder' in path and path not in interior_alpha:
                with Image.open(os.path.join(ART, path)) as sheet:
                    interior_alpha[path] = sheet.convert('RGBA').getchannel('A')
            for c in b['tiles']:
                if path in interior_alpha:
                    x, y = c[0] * 16, c[1] * 16
                    if not interior_alpha[path].crop((x, y, x + 16, y + 16)).getbbox():
                        errors.append(f'palette {pid}/{ch}: empty room tile {c}')
                if (c[0] + 1) * 16 > sz[0] or (c[1] + 1) * 16 > sz[1]:
                    errors.append(f'palette {pid}/{ch}: tile {c} outside {b["texture"]}')
    for f in glob.glob('data/**/*.json', recursive=True):
        for tex in re.findall(r'"((?:modern_exteriors|modern_interiors)/[^"]+\.png)"', open(f, encoding='utf-8').read()):
            if size_of(tex) is None:
                errors.append(f'{f}: missing texture {tex}')
    for f in glob.glob('**/*.gd', recursive=True):
        if f.startswith(('assets/', '.godot/')):
            continue
        for tex in re.findall(r'"((?:modern_exteriors|modern_interiors)/[^"%]+\.png)"', open(f, encoding='utf-8').read()):
            if size_of(tex) is None:
                errors.append(f'{f}: missing texture {tex}')
else:
    notes.append('art submodule not present: only the license guard ran')

for n in notes:
    print('note:', n)
for e in errors:
    print('ERROR:', e)
art_note = f'{len(sizes)} textures checked' if have_art else 'absent'
print(f'assets: {len(tracked)} tracked files checked, art {art_note} — {len(errors)} errors')
sys.exit(1 if errors else 0)
