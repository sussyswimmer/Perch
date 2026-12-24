#!/usr/bin/env python3
# Makes Sources/Perch/GlobeData.swift: land, time zones and cities for the globe of the world clock.
# Needs: pip install shapely timezonefinder numpy
# Run it from a folder that holds ne_110m_land.geojson and ne_50m_populated_places_simple.geojson
# (github.com/nvkelso/natural-earth-vector, geojson/). It writes GlobeData.swift there.
import json, base64, numpy as np
from shapely.geometry import shape
from shapely.ops import unary_union
from shapely import contains_xy
from timezonefinder import TimezoneFinder
tf=TimezoneFinder()
remap={'America/Coyhaique':'America/Santiago','Europe/Kyiv':'Europe/Kiev'}  # names every macOS knows
land=unary_union([shape(f['geometry']).buffer(0) for f in json.load(open('ne_110m_land.geojson'))['features']])
# land mask 1 degree, cell centres, row 0 = north
lon=np.arange(-179.5,180); lat=np.arange(89.5,-90,-1)
X,Y=np.meshgrid(lon,lat); m=contains_xy(land,X,Y)
mask=base64.b64encode(np.packbits(m.ravel()).tobytes()).decode()
names=[];runs=[];prev=None;c=0
for la in lat:
    for lo in lon:
        z=tf.timezone_at(lat=float(la),lng=float(lo)) or ''
        z=remap.get(z,z)
        if z.startswith('Etc/'): z=''
        if z not in names: names.append(z)
        i=names.index(z)
        if i==prev: c+=1
        else:
            if prev is not None: runs.append((prev,c))
            prev,c=i,1
runs.append((prev,c)); assert sum(r[1] for r in runs)==64800
rl=' '.join(f'{a}*{b}' if b>1 else str(a) for a,b in runs)
C=[]
for f in json.load(open('ne_50m_populated_places_simple.geojson'))['features']:
    p=f['properties']; la,lo=p['latitude'],p['longitude']
    if p['adm0name']=='Antarctica': continue
    z=remap.get(tf.timezone_at(lat=la,lng=lo),tf.timezone_at(lat=la,lng=lo))
    if not z or z.startswith('Etc/'): continue
    nm=p['name'].replace(',','').replace('|',' ')
    C.append((max(p['pop_max'],0),nm,p['adm0name'].replace('|',' '),la,lo,z))
# add a few that Perch already offers or people expect
extra=[('Honolulu','United States of America',21.307,-157.858,'Pacific/Honolulu',400000)]
have={c[1] for c in C}
for n,co,la,lo,z,p in extra:
    if n not in have: C.append((p,n,co,la,lo,z))
C.sort(key=lambda c:(-c[0],c[1]))
zs=sorted({c[5] for c in C}); zi={z:i for i,z in enumerate(zs)}
cc=sorted({c[2] for c in C}); ci={z:i for i,z in enumerate(cc)}
rows='\n'.join(f'{c[1]}|{ci[c[2]]}|{c[3]:.2f}|{c[4]:.2f}|{zi[c[5]]}' for c in C)
def chunk(tokens,n=150):
    out=[];l=''
    for t in tokens.split(' '):
        if len(l)+len(t)+1>n: out.append(l); l=t
        else: l=(l+' '+t).strip()
    out.append(l); return '\n'.join(out)
b='\n'.join(mask[i:i+150] for i in range(0,len(mask),150))
q='"""'
src=f'''import Foundation

// The world the globe draws and looks places up in, all of it inside the app: nothing is sent
// anywhere when a place is chosen. Made by Scripts/make-globe-data.py; do not edit by hand.
//
// Land and cities: Natural Earth (public domain). Time zones: Timezone Boundary Builder, from
// OpenStreetMap data (c) OpenStreetMap contributors, ODbL 1.0.

enum GlobeData {{
    /// Land as one bit for each square degree, from 90 N 180 W, row by row, in base 64.
    static let land = {q}
{b}
{q}

    /// The zones the grid counts in. The empty one is open sea.
    static let zones = {q}
{chunk(' '.join(n or '-' for n in names))}
{q}

    /// The zone of each square degree in the order of the land, as "zone*times" runs.
    static let grid = {q}
{chunk(rl)}
{q}

    static let countries = {q}
{'|'.join(cc)}
{q}

    static let cityZones = {q}
{chunk(' '.join(zs))}
{q}

    /// Cities, largest first: name, country, latitude, longitude, zone.
    static let cities = {q}
{rows}
{q}
}}
'''
open('GlobeData.swift','w').write(src)
