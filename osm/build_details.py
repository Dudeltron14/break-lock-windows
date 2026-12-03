"""Build schematic Godot road/building GLB from the separate Aleph OSM capture + DEM.
Run with the existing Aleph venv Python. Heights absent in OSM are explicitly inferred.
"""
import json
import math
import re
import struct
import xml.etree.ElementTree as ET
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).parent
TERRAIN = ROOT.parent / 'terrain'
CAP = ROOT / 'aleph-20261105T180753Z-pvfnteh8'
META = json.loads((TERRAIN / 'metadata.json').read_text())
SOURCE = json.loads((CAP / 'manifest.json').read_text())
assert SOURCE['state'] == 'complete' and SOURCE['options']['include'] == ['osm']
assert tuple(SOURCE['polygon'][0]) == (36.29, -121.975)
R = 6378137.0
scale = META['ground_scale_cos_latitude']
col0, row0, colmax, rowmax = META['cropped_pixel_bounds_inclusive']
step = META['sample_step_source_pixels']
img = Image.open(TERRAIN / 'aleph-20261105T172426Z-6lo9tjxg' / 'terrain.tif')
tie, pixel = img.tag_v2[33922], img.tag_v2[33550][0]
heights = np.asarray(img, dtype=np.int16)[row0:rowmax+1:step, col0:colmax+1:step]
heights = np.maximum(heights.astype(np.float32), 0.0)
heights[heights <= 1] = 0
width, depth = META['actual_width_m'], META['actual_depth_m']

def coord(lat, lon):
    mx = R * math.radians(lon)
    my = R * math.log(math.tan(math.pi / 4 + math.radians(lat) / 2))
    return (mx - tie[3] - col0 * pixel) * scale - width / 2, (tie[4] - my - row0 * pixel) * scale - depth / 2

def height(x, z):
    u = (x + width / 2) / (pixel * scale * step)
    v = (z + depth / 2) / (pixel * scale * step)
    if not (0 <= u < heights.shape[1] - 1 and 0 <= v < heights.shape[0] - 1):
        return None
    i, j = int(u), int(v)
    a, b = u - i, v - j
    return float((heights[j, i]*(1-a) + heights[j, i+1]*a)*(1-b) + (heights[j+1, i]*(1-a) + heights[j+1, i+1]*a)*b)

# Each group's vertices, normals and indices are built once, then embedded in one GLB.
groups = {name: {'v': [], 'n': [], 'i': []} for name in ('road', 'trail', 'wall', 'roof')}
def face(group, vertices, normal, triangles):
    g = groups[group]; start = len(g['v'])
    g['v'].extend(vertices)
    g['n'].extend([normal] * len(vertices))
    g['i'].extend(start + index for triangle in triangles for index in triangle)

def area(poly):
    return 0.5 * sum(x*z2-x2*z for (x,z),(x2,z2) in zip(poly, poly[1:]+poly[:1]))

def triangulate(poly):
    # Small ear clip for real, potentially concave OSM footprints (no new package).
    orientation = 1 if area(poly) > 0 else -1
    indices = list(range(len(poly))); result = []
    def cross(a,b,c):
        return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
    while len(indices) > 3:
        for j in range(len(indices)):
            a,b,c = (indices[(j-1)%len(indices)], indices[j], indices[(j+1)%len(indices)])
            if orientation*cross(poly[a],poly[b],poly[c]) <= 1e-4:
                continue
            if any(orientation*cross(poly[a],poly[b],poly[k]) >= -1e-5 and
                   orientation*cross(poly[b],poly[c],poly[k]) >= -1e-5 and
                   orientation*cross(poly[c],poly[a],poly[k]) >= -1e-5
                   for k in indices if k not in (a,b,c)):
                continue
            result.append((a,b,c)); indices.pop(j); break
        else:
            return []
    return result + [tuple(indices)]

root = ET.parse(CAP / 'map.osm').getroot()
nodes = {node.attrib['id']: coord(float(node.attrib['lat']), float(node.attrib['lon'])) for node in root.findall('node')}
counts = {'mapped_roads': 0, 'mapped_buildings': 0, 'schematic_height_buildings': 0, 'tagged_height_buildings': 0, 'skipped_bridges': 0, 'skipped_outside_or_invalid': 0}
for way in root.findall('way'):
    tags = {tag.attrib['k']: tag.attrib['v'] for tag in way.findall('tag')}
    points = [nodes[nd.attrib['ref']] for nd in way.findall('nd') if nd.attrib['ref'] in nodes]
    if tags.get('highway'):
        if tags.get('bridge') in ('yes', 'viaduct'):
            counts['skipped_bridges'] += 1 # The DEM cannot determine a bridge deck or supports.
            continue
        kind = tags['highway']
        group = 'trail' if kind in ('track', 'path', 'footway', 'steps') else 'road'
        road_width = {'primary': 8.0, 'secondary': 7.0, 'tertiary': 6.0, 'residential': 4.5, 'unclassified': 4.5, 'service': 3.5}.get(kind, 2.2)
        drawn = False
        for (x0,z0),(x1,z1) in zip(points, points[1:]):
            dist = math.hypot(x1-x0,z1-z0)
            if dist < 0.1:
                continue
            # Densify to match the ~31 m DEM grid; no road is treated as a surveyed grade.
            pieces = max(1, math.ceil(dist / 25))
            for piece in range(pieces):
                a,b = piece/pieces,(piece+1)/pieces
                ax,az = x0+(x1-x0)*a,z0+(z1-z0)*a
                bx,bz = x0+(x1-x0)*b,z0+(z1-z0)*b
                ah,bh = height(ax,az),height(bx,bz)
                if ah is None or bh is None or min(ah,bh) < 4:
                    continue
                dx,dz = (bx-ax)/math.hypot(bx-ax,bz-az),(bz-az)/math.hypot(bx-ax,bz-az)
                offx,offz = dz*road_width/2,-dx*road_width/2
                face(group, [(ax-offx,ah+1.5,az-offz),(bx-offx,bh+1.5,bz-offz),
                             (ax+offx,ah+1.5,az+offz),(bx+offx,bh+1.5,bz+offz)],
                     (0,1,0), [(0,1,2),(2,1,3)])
                drawn = True
        counts['mapped_roads'] += int(drawn)
    elif tags.get('building') and len(points) >= 4 and points[0] == points[-1]:
        poly = points[:-1]
        if abs(area(poly)) < 6 or len(poly) > 100 or len(set(poly)) != len(poly):
            counts['skipped_outside_or_invalid'] += 1
            continue
        ground = [height(x,z) for x,z in poly]
        if any(v is None or v < 4 for v in ground):
            counts['skipped_outside_or_invalid'] += 1
            continue
        triangles = triangulate(poly)
        if not triangles:
            counts['skipped_outside_or_invalid'] += 1
            continue
        explicit = re.fullmatch(r'\s*([0-9]+(?:\.[0-9]+)?)\s*m?\s*',tags.get('height',''))
        levels = re.fullmatch(r'\s*([0-9]+(?:\.[0-9]+)?)\s*',tags.get('building:levels',''))
        tall = float(explicit.group(1)) if explicit else float(levels.group(1))*3 if levels else 7.0
        if not 2 <= tall <= 80:
            tall = 7.0; explicit = levels = None
        counts['tagged_height_buildings' if explicit or levels else 'schematic_height_buildings'] += 1
        roof_y = max(ground) + tall
        sign = 1 if area(poly)>0 else -1
        for i,(x,z) in enumerate(poly):
            nx,nz=poly[(i+1)%len(poly)]
            length=math.hypot(nx-x,nz-z)
            normal=(sign*(nz-z)/length,0,-sign*(nx-x)/length)
            face('wall',[(x,ground[i],z),(nx,ground[(i+1)%len(poly)],nz),
                         (x,roof_y,z),(nx,roof_y,nz)],normal,[(0,1,2),(2,1,3)])
        g=groups['roof']; start=len(g['v'])
        g['v'].extend((x,roof_y,z) for x,z in poly)
        g['n'].extend([(0,1,0)]*len(poly))
        g['i'].extend(start+k for tri in triangles for k in (tri if sign<0 else tri[::-1]))
        counts['mapped_buildings'] += 1

assert counts['mapped_roads'] > 0 and counts['mapped_buildings'] > 0
assert counts['mapped_buildings'] == counts['tagged_height_buildings'] + counts['schematic_height_buildings']
assert len(triangulate([(0,0),(2,0),(2,2),(1,1),(0,2)])) == 3
binary=bytearray(); views=[]; accessors=[]; primitives=[]
def blob(data, target):
    offset=len(binary); binary.extend(data); binary.extend(b'\0'*(-len(binary)%4))
    views.append({'buffer':0,'byteOffset':offset,'byteLength':len(data),'target':target})
    return len(views)-1
def access(view, dtype, count, shape, mins=None, maxs=None):
    obj={'bufferView':view,'componentType':dtype,'count':count,'type':shape}
    if mins is not None: obj.update(min=np.asarray(mins).tolist(),max=np.asarray(maxs).tolist())
    accessors.append(obj); return len(accessors)-1
colors={'road':[0.21,0.24,0.24,1], 'trail':[0.36,0.29,0.20,1],
        'wall':[0.67,0.62,0.54,1], 'roof':[0.42,0.32,0.26,1]}
materials=[]
for name,g in groups.items():
    if not g['i']: continue
    pos=np.asarray(g['v'],dtype='<f4'); normal=np.asarray(g['n'],dtype='<f4'); indices=np.asarray(g['i'],dtype='<u4')
    p=access(blob(pos.tobytes(),34962),5126,len(pos),'VEC3',pos.min(axis=0),pos.max(axis=0))
    n=access(blob(normal.tobytes(),34962),5126,len(normal),'VEC3')
    idx=access(blob(indices.tobytes(),34963),5125,len(indices),'SCALAR',[0],[int(indices.max())])
    mat=len(materials)
    materials.append({'name':'OSM '+name+' (schematic)','doubleSided':True,
                      'pbrMetallicRoughness':{'baseColorFactor':colors[name],'metallicFactor':0,'roughnessFactor':0.85}})
    primitives.append({'attributes':{'POSITION':p,'NORMAL':n},'indices':idx,'material':mat,'mode':4})
    counts[name+'_triangles']=len(indices)//3
asset={'asset':{'version':'2.0','generator':'Aleph OSM + build_details.py'},'scene':0,
       'scenes':[{'nodes':[0]}],'nodes':[{'name':'OSM roads and buildings, meters','mesh':0}],
       'meshes':[{'name':'Mapped regional details','primitives':primitives}],
       'materials':materials,'buffers':[{'byteLength':len(binary)}],'bufferViews':views,'accessors':accessors}
chunk=json.dumps(asset,separators=(',',':')).encode();chunk+=b' '*(-len(chunk)%4)
glb=b'glTF'+struct.pack('<II',2,12+8+len(chunk)+8+len(binary))
glb+=struct.pack('<I4s',len(chunk),b'JSON')+chunk+struct.pack('<I4s',len(binary),b'BIN\0')+binary
(ROOT/'details.glb').write_bytes(glb)
counts['source_url']=SOURCE['stages'][0]['results'][0]['source_url']
counts['osm_data_at']=SOURCE['stages'][0]['results'][0]['osm_data_at']
counts['attribution']='© OpenStreetMap contributors (ODbL), extract via Geofabrik and Aleph; mapped footprint/road coordinates, inferred appearance and untagged building heights.'
counts['limitations']='No survey-grade road grades, building heights or bridge deck/supports; bridges skipped. Visual only, no collider, no mapped imagery. Coordinates follow the source DEM at ~31 m resolution.'
(ROOT/'details-metadata.json').write_text(json.dumps(counts,indent=2)+'\n')
assert struct.unpack_from('<I',glb,8)[0]==len(glb)
print(json.dumps(counts))
