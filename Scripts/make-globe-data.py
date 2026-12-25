#!/usr/bin/env python3
# Makes Sources/Perch/GlobeData.swift: land, time zones and cities for the globe of the world clock.
# Needs: pip install shapely timezonefinder numpy
# Run it from a folder that holds ne_110m_land.geojson, ne_50m_populated_places_simple.geojson and
# ne_10m_populated_places_simple.geojson
# (github.com/nvkelso/natural-earth-vector, geojson/), and zone.tab and iso3166.tab of the tz database
# (public domain; the Python package tzdata has them). It writes GlobeData.swift there.
import json, base64, re, numpy as np
from shapely.geometry import shape
from shapely.ops import unary_union
from shapely import contains_xy
from timezonefinder import TimezoneFinder
tf=TimezoneFinder()
remap={'America/Coyhaique':'America/Punta_Arenas','Europe/Kyiv':'Europe/Kiev'}  # names every macOS knows
land=unary_union([shape(f['geometry']).buffer(0) for f in json.load(open('ne_110m_land.geojson'))['features']])
# land mask 1 degree, cell centres, row 0 = north
lon=np.arange(-179.5,180); lat=np.arange(89.5,-90,-1)
X,Y=np.meshgrid(lon,lat); m=contains_xy(land,X,Y)
mask=base64.b64encode(np.packbits(m.ravel()).tobytes()).decode()
def zone_at(la,lo):
    z=tf.timezone_at(lat=float(la),lng=float(lo)) or ''
    z=remap.get(z,z)
    return '' if z.startswith('Etc/') else z
def zone_of_cell(la,lo):
    # The centre decides. Where that is open sea, an island elsewhere in the square degree does.
    z=zone_at(la,lo)
    if z: return z
    found={}
    for dy in np.arange(-0.45,0.5,0.1):
        for dx in np.arange(-0.45,0.5,0.1):
            q=zone_at(la+dy,lo+dx)
            if q: found[q]=found.get(q,0)+1
    return max(sorted(found),key=found.get) if found else ''
names=[];runs=[];prev=None;c=0
for la in lat:
    for lo in lon:
        z=zone_of_cell(la,lo)
        if z not in names: names.append(z)
        i=names.index(z)
        if i==prev: c+=1
        else:
            if prev is not None: runs.append((prev,c))
            prev,c=i,1
runs.append((prev,c)); assert sum(r[1] for r in runs)==64800
rl=' '.join(f'{a}*{b}' if b>1 else str(a) for a,b in runs)
# Names as people type them in English, where Natural Earth has another or an abbreviation.
rename={'Ōsaka':'Osaka','Kōbe':'Kobe','Kyōto':'Kyoto','København':'Copenhagen','Kiev':'Kyiv','Göteborg':'Gothenburg','Ft. Worth':'Fort Worth','Mt. Hagen':'Mount Hagen'}
C=[]; iso={}
for f in json.load(open('ne_50m_populated_places_simple.geojson'))['features']:
    p=f['properties']; la,lo=p['latitude'],p['longitude']
    if p['adm0name']=='Antarctica': continue
    z=remap.get(tf.timezone_at(lat=la,lng=lo),tf.timezone_at(lat=la,lng=lo))
    if not z or z.startswith('Etc/'): continue
    nm=' '.join(p['name'].replace(',','').replace('|',' ').split())
    nm=rename.get(nm,nm)
    iso.setdefault(p['iso_a2'],p['adm0name'].replace('|',' '))
    C.append((max(p['pop_max'],0),nm,p['adm0name'].replace('|',' '),la,lo,z))
# the larger cities that only the detailed set has
near=lambda la,lo,nm: any(abs(c[3]-la)<0.6 and abs(c[4]-lo)<0.6 and (c[1]==nm or abs(c[3]-la)+abs(c[4]-lo)<0.12) for c in C)
for f in json.load(open('ne_10m_populated_places_simple.geojson'))['features']:
    p=f['properties']; la,lo=p['latitude'],p['longitude']
    nm=' '.join(p['name'].replace(',','').replace('|',' ').split()); nm=rename.get(nm,nm)
    if p['pop_max']<400000 or near(la,lo,nm): continue
    z=zone_at(la,lo)
    if z: C.append((p['pop_max'],nm,iso.get(p['iso_a2'],p['adm0name'].replace('|',' ')),la,lo,z))
# add a few that Perch already offers or people expect
extra=[('Honolulu','United States of America',21.307,-157.858,'Pacific/Honolulu',400000),('Gothenburg','Sweden',57.707,11.967,'Europe/Stockholm',600000),
       ('Porto','Portugal',41.150,-8.611,'Europe/Lisbon',1300000),('Cologne','Germany',50.938,6.960,'Europe/Berlin',1000000),
       ('Denpasar','Indonesia',-8.650,115.217,'Asia/Makassar',900000),('Phuket','Thailand',7.885,98.392,'Asia/Bangkok',400000),
       ('Can Tho','Vietnam',10.034,105.788,'Asia/Ho_Chi_Minh',1200000),('Nha Trang','Vietnam',12.239,109.197,'Asia/Ho_Chi_Minh',420000),
       ('Hue','Vietnam',16.464,107.590,'Asia/Ho_Chi_Minh',450000),('Queenstown','New Zealand',-45.031,168.663,'Pacific/Auckland',30000),
       ('Panaji','India',15.491,73.828,'Asia/Kolkata',110000)]
have={c[1] for c in C}
for n,co,la,lo,z,p in extra:
    if n not in have: C.append((p,n,co,la,lo,z))
# The main place of every time zone that has no city yet, so each zone can be found and pinned.
country=dict(l.rstrip('\n').split('\t') for l in open('iso3166.tab') if not l.startswith('#'))
def angle(v):
    sign=-1 if v[0]=='-' else 1; d=v[1:]; w=len(d)-(4 if len(d)>5 else 2)
    return sign*(int(d[:w])+int(d[w:w+2])/60+(int(d[w+2:]) if len(d)>w+2 else 0)/3600)
covered={c[5] for c in C}
island={'Pacific/Easter':'Easter Island','Pacific/Norfolk':'Norfolk Island','Pacific/Chatham':'Chatham Islands','Pacific/Marquesas':'Marquesas Islands',
        'Pacific/Gambier':'Gambier Islands','Pacific/Galapagos':'Galapagos Islands','Atlantic/Faroe':'Faroe Islands','Atlantic/Canary':'Canary Islands',
        'Atlantic/Azores':'Azores','Indian/Christmas':'Christmas Island','Indian/Cocos':'Cocos Islands','Pacific/Wake':'Wake Island','Pacific/Midway':'Midway Island'}
for l in open('zone.tab'):
    if l.startswith('#'): continue
    code,at,z=l.rstrip('\n').split('\t')[:3]
    z=remap.get(z,z)
    if z in covered or code=='AQ': continue
    covered.add(z)
    la,lo=re.match(r'([+-]\d+)([+-]\d+)',at).groups()
    la,lo=angle(la),angle(lo); nm=island.get(z,z.split('/')[-1].replace('_',' '))
    twin=next((i for i,c in enumerate(C) if c[1]==nm and abs(c[3]-la)<1 and abs(c[4]-lo)<1),None)
    if twin is not None: C[twin]=C[twin][:5]+(z,); continue
    C.append((-1,nm,iso.get(code,country[code]),la,lo,z))
C.sort(key=lambda c:(-c[0],c[1])); sized=sum(c[0]>=0 for c in C)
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
// OpenStreetMap data (c) OpenStreetMap contributors, ODbL 1.0. The main places of the zones
// without a city: the tz database (public domain).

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

    /// How many of the cities have a known size. The rest are the main places of a time zone.
    static let sized = {sized}

    /// Cities, largest first, then the main places of the other time zones: name, country, latitude, longitude, zone.
    static let cities = {q}
{rows}
{q}
}}
'''
open('GlobeData.swift','w').write(src)
