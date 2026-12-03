"""Prepare city course coordinates from Aleph OSM roads and captured mesh heights."""
import argparse
import heapq
import json
import math
import mmap
import struct
from pathlib import Path

import numpy as np

ROOT = Path('C:/Users/Noah/Documents/Crafty Codes/3D Game Dev/evaluation-artifacts/skyline-city-captures')
ROADS = {'new_york': 'Madison Avenue', 'tokyo': 'Junisha-dori', 'chicago': 'West Adams Street'}
LABELS = {'new_york': 'NEW YORK / MIDTOWN', 'tokyo': 'TOKYO / NISHI-SHINJUKU', 'chicago': 'CHICAGO / THE LOOP'}

def path_for(edges):
    graph, points = {}, {}
    for edge in edges:
        a,b,p,q = edge['a'],edge['b'],edge['p'],edge['q']
        points[a],points[b] = p,q
        graph.setdefault(a,{})[b] = math.dist(p,q)
        graph.setdefault(b,{})[a] = math.dist(p,q)
    def furthest(start):
        distances, parents, queue = {start:0.0},{},[(0.0,start)]
        while queue:
            distance,node = heapq.heappop(queue)
            if distance != distances[node]: continue
            for other,weight in graph[node].items():
                total = distance+weight
                if total < distances.get(other,math.inf):
                    distances[other],parents[other] = total,node
                    heapq.heappush(queue,(total,other))
        return max(distances,key=distances.get),distances,parents
    seen, best = set(),[]
    for node in graph:
        if node in seen: continue
        start, distances, _ = furthest(node); seen.update(distances)
        end, distances, parents = furthest(start)
        route = [end]
        while route[-1] != start: route.append(parents[route[-1]])
        route = [points[value] for value in reversed(route)]
        if sum(math.dist(a,b) for a,b in zip(route,route[1:])) > sum(math.dist(a,b) for a,b in zip(best,best[1:])):
            best = route
    if best[0][1] < best[-1][1]: best.reverse()
    return best

def at_distance(path,distance):
    for a,b in zip(path,path[1:]):
        length = math.dist(a,b)
        if distance <= length:
            return np.array(a)+(np.array(b)-a)*(distance/length)
        distance -= length
    return np.array(path[-1])

class CapturedSurface:
    def __init__(self,path):
        self.file = path.open('rb'); self.data = mmap.mmap(self.file.fileno(),0,access=mmap.ACCESS_READ)
        size,kind = struct.unpack_from('<II',self.data,12)
        self.gltf = json.loads(self.data[20:20+size]); self.start = 28+size
        def accessor(index):
            a=self.gltf['accessors'][index]; view=self.gltf['bufferViews'][a['bufferView']]
            dtype={5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]
            width={'VEC3':3,'SCALAR':1}[a['type']]
            return np.frombuffer(self.data,dtype=dtype,count=a['count']*width,offset=self.start+view.get('byteOffset',0)+a.get('byteOffset',0)).reshape(a['count'],width)
        self.chunks=[]
        for mesh in self.gltf['meshes']:
            parts=[]
            for primitive in mesh['primitives']:
                positions=accessor(primitive['attributes']['POSITION'])
                indices=accessor(primitive['indices']).reshape(-1,3)
                parts.append(positions[indices].copy())
            triangles=np.concatenate(parts)
            self.chunks.append((triangles,triangles[:,:,0].min(axis=1),triangles[:,:,0].max(axis=1),triangles[:,:,2].min(axis=1),triangles[:,:,2].max(axis=1)))
    def height(self,x,z):
        heights=[]
        for tri,x0,x1,z0,z1 in self.chunks:
            selected=tri[(x0<=x)&(x1>=x)&(z0<=z)&(z1>=z)]
            if not len(selected): continue
            a,b,c=selected[:,0],selected[:,1],selected[:,2]
            bx,bz=b[:,0]-a[:,0],b[:,2]-a[:,2]
            cx,cz=c[:,0]-a[:,0],c[:,2]-a[:,2]
            divisor=bx*cz-bz*cx
            valid=np.abs(divisor)>1e-7
            a,b,c,bx,bz,cx,cz,divisor=[v[valid] for v in (a,b,c,bx,bz,cx,cz,divisor)]
            u=((x-a[:,0])*cz-(z-a[:,2])*cx)/divisor
            v=(bx*(z-a[:,2])-bz*(x-a[:,0]))/divisor
            valid=(u>=-1e-4)&(v>=-1e-4)&(u+v<=1.0001)
            if valid.any(): heights.extend((a[:,1]+u*(b[:,1]-a[:,1])+v*(c[:,1]-a[:,1]))[valid].tolist())
        if not heights: raise ValueError(f'No captured surface at {x},{z}')
        return max(heights)
    def impact_probe(self):
        high=max(a['max'][1] for a in self.gltf['accessors'] if a['type']=='VEC3')
        for tri,*_ in self.chunks:
            center=tri.mean(axis=1); normal=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]); size=np.linalg.norm(normal,axis=1)
            mask=(size>1)&(np.abs(normal[:,1])<size*.15)&(center[:,1]>high*.45)&(np.abs(center[:,0])<700)&(np.abs(center[:,2])<700)
            if mask.any():
                index=np.flatnonzero(mask)[0]; n=normal[index]/size[index]; p=center[index]
                return {'from':(p+n*12).tolist(),'to':(p-n*12).tolist()}
        raise ValueError('No wall probe found in captured building geometry')

def prepare(city):
    folder=sorted((ROOT/city).glob('aleph-*'))[-1]
    candidates=json.loads((ROOT/city/'road-candidates.json').read_text(encoding='utf-8'))
    edges=candidates['roads'][ROADS[city]]; path=path_for(edges)
    length=sum(math.dist(a,b) for a,b in zip(path,path[1:])); assert length>750
    surface=CapturedSurface(folder/'mesh.glb')
    distances=[130]+np.linspace(290,length-110,5).tolist()
    points=[]; ground=[]
    for distance in distances:
        x,z=at_distance(path,distance); y=surface.height(float(x),float(z)); ground.append(y)
        points.append([round(float(x),3),round(y+85,3),round(float(z),3)])
    positions=[a for a in surface.gltf['accessors'] if a['type']=='VEC3']
    lo=[min(a['min'][i] for a in positions) for i in range(3)]; hi=[max(a['max'][i] for a in positions) for i in range(3)]
    result={'id':city,'label':LABELS[city],'source':'Aleph captured Google Earth mesh','local_only':True,'copyright':'© Google and its providers; OSM road route © OpenStreetMap contributors (ODbL)','district':ROADS[city], 'origin':surface.gltf['asset']['extras'],'source_glb':str(folder/'mesh.glb'),'capture_manifest':str(folder/'manifest.json'),'mesh_bounds':{'min':lo,'max':hi},'bounds':[min(abs(lo[0]),abs(hi[0]))-30,min(abs(lo[2]),abs(hi[2]))-30],'spawn':points[0],'gates':points[1:],'gate_radius':14.0,'ground_samples':ground,'route_osm_way_ids':sorted({edge['way'] for edge in edges}),'route_length_m':length,'impact_probe':surface.impact_probe()}
    target=ROOT/city/'course-draft.json'; target.write_text(json.dumps(result,indent=2),encoding='utf-8')
    print(json.dumps(result),flush=True)

if __name__=='__main__':
    parser=argparse.ArgumentParser(); parser.add_argument('cities',nargs='*',default=list(ROADS)); args=parser.parse_args()
    for city in args.cities: prepare(city)
