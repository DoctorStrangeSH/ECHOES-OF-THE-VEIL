#!/usr/bin/env python3
"""Inventory a private art snapshot; write metadata only, never copy textures."""
import argparse
import collections as c
import json
import re
from hashlib import sha256
from pathlib import Path
from PIL import Image
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--art", type=Path, help="override the private art directory")
parser.add_argument("--output", type=Path, required=True, help="directory for the report and optional private catalogue")
parser.add_argument("--catalog", action="store_true", help="include detailed file paths; keep this output private")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
art = args.art.resolve() if args.art else root / "assets/limezu"
if not (art / "MANIFEST.json").is_file():
    parser.error("the private art snapshot with MANIFEST.json is required")
args.output.mkdir(parents=True, exist_ok=True)
paths=sorted(p for p in art.rglob('*') if p.is_file() and p.suffix.lower() not in {'.import','.uid'})
top=c.Counter()
png=c.Counter()
dims=c.Counter()
themes=c.Counter()
hashes=c.Counter()
pixels=c.Counter()
blank=[]
invalid=[]
by_asset={}
for p in paths:
    rel=p.relative_to(art)
    group=rel.parts[0] if len(rel.parts)>1 else '_root'
    top[group]+=1
    if p.suffix.lower() != '.png':
        continue
    png[group]+=1
    try:
        with Image.open(p) as raw:
            # Load every bitmap rather than counting file names or headers.
            rgba=raw.convert('RGBA')
            colour_hash=sha256(rgba.tobytes()).hexdigest()
            dim=tuple(rgba.size)
            bounds=rgba.getchannel('A').getbbox()
    except Exception as e:
        invalid.append((str(rel),str(e)))
        continue
    key=(*dim, colour_hash)
    dims[dim]+=1
    hashes[sha256(p.read_bytes()).hexdigest()]+=1
    pixels[key]+=1
    if bounds is None:
        blank.append(str(rel))
    theme=None
    for i, component in enumerate(rel.parts[:-1]):
        if component in {'Theme_Sorter_Shadowless_Singles','ME_Theme_Sorter_16x16'} and i+2<len(rel.parts):
            theme=rel.parts[i+1]
            themes[(group,theme)]+=1
    by_asset[str(rel)]={"type":group,"width":dim[0],"height":dim[1],"rgba_sha256":colour_hash,"bounds":bounds,"theme":theme}
reference_sources={}
for group,exts in {'scenes':{'.tscn'},'data':{'.json'},'scripts':{'.gd'},'systems':{'.gd'}}.items():
    for p in (root/group).rglob('*'):
        if not p.is_file() or p.suffix not in exts: continue
        for match in re.findall(r'"([^"\n]*?\.png)"',p.read_text()):
            name=match.removeprefix('res://assets/limezu/')
            if name in by_asset: reference_sources.setdefault(name,set()).add(str(p.relative_to(root)))
ref_packs=c.Counter(by_asset[r]["type"] for r in reference_sources)
ref_themes=c.Counter((by_asset[r]["type"],by_asset[r]["theme"]) for r in reference_sources if by_asset[r]["theme"])
report={"files":len(paths),"top":top,"png":png,"decoded":len(by_asset),"invalid":invalid,"empty_alpha":len(blank),"file_unique":len(hashes),"pixel_unique":len(pixels),"direct":len(reference_sources),"direct_packs":ref_packs,
"themes":[(group, theme,count,ref_themes[group,theme]) for (group,theme),count in sorted(themes.items())],
"dimensions":[(w,h,n) for (w,h),n in dims.most_common(18)]}
(args.output / "summary.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
if args.catalog:
    with (args.output / "catalog.jsonl").open("w", encoding="utf-8") as output:
        for name, metadata in by_asset.items():
            output.write(json.dumps(dict(path=name, **metadata, referenced_by=sorted(reference_sources.get(name, []))), ensure_ascii=False) + "\n")
print(json.dumps(report,indent=2))
raise SystemExit(int(bool(invalid)))
