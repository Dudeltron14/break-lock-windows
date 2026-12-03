"""Offline Aleph photographic mesh atlas; never modifies the source capture."""
import argparse
import copy
import hashlib
import io
import json
import math
import os
from pathlib import Path
import shutil
import struct
import tempfile
import numpy as np
from PIL import Image


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    with open(path, 'rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def clean(source, output, atlas_size=2048):
    source, output = Path(source), Path(output)
    require(source.resolve() != output.resolve(), 'Input and output must differ')
    require(not output.exists() or not os.path.samefile(source, output), 'Output aliases input')
    require(atlas_size in (2048, 4096), 'Atlas size must be 2048 or 4096')
    report = dict(source_sha256=sha(source), atlas_size=atlas_size, cleaned_degenerate_count=0,
                  removed_triangles=dict(nonfinite=0, invalid_indices=0, duplicate_indices=0, zero_area=0, sliver=0, duplicate_faces=0),
                  vertices_before=0, vertices_after=0, triangles_before=0, triangles_after=0,
                  culled_spikes=0, smoothed_road_vertices=0,
                  provenance='Geometry/textures are Aleph captures © Google; private local-only restricted use, no redistribution.')
    before, after = [], []
    with source.open('rb') as src, tempfile.TemporaryFile() as spool:
        magic, version, total = struct.unpack('<III', src.read(12))
        require((magic, version, total) == (0x46546c67, 2, source.stat().st_size), 'Invalid GLB')
        length, kind = struct.unpack('<II', src.read(8))
        require(kind == 0x4e4f534a and length % 4 == 0, 'Invalid JSON chunk')
        doc = json.loads(src.read(length)); binary_length, kind = struct.unpack('<II', src.read(8)); base = src.tell()
        require(kind == 0x004e4942 and base+binary_length == total and binary_length%4 == 0, 'Invalid BIN chunk')
        require(doc['asset']['version']=='2.0' and not doc.get('animations') and not doc.get('skins'), 'Unsupported GLB features')
        require(not doc.get('extensions') and all(not n.get('extensions') and 'skin' not in n and 'weights' not in n
                                                for n in doc.get('nodes', [])), 'Unsupported scene features')
        require(set(doc.get('extensionsUsed', [])) <= {'KHR_materials_unlit'} and
                set(doc.get('extensionsRequired', [])) <= {'KHR_materials_unlit'}, 'Unsupported extensions')
        require(len(doc['buffers'])==1 and 'uri' not in doc['buffers'][0] and
                0 <= binary_length-doc['buffers'][0]['byteLength'] <= 3, 'Unsupported buffers')
        out = copy.deepcopy(doc)
        for key in ('accessors', 'bufferViews', 'materials', 'images', 'textures'):
            out[key] = []
        # Keep extras from replaced records, including source attribution metadata.
        metadata = {k: [{'index': i, 'extras': v['extras']} for i,v in enumerate(doc.get(k, [])) if 'extras' in v]
                    for k in ('accessors','bufferViews','materials','images','textures','samplers','buffers')}
        require(isinstance(out.get('extras',{}),dict) and 'aleph_cleanup_source_extras' not in out.get('extras',{}), 'Unsupported extras')
        out.setdefault('extras', {})['aleph_cleanup_source_extras'] = metadata
        out['samplers'] = [dict(magFilter=9729, minFilter=9987, wrapS=33071, wrapT=33071)]
        out['extensionsUsed'] = ['KHR_materials_unlit']
        def read_view(index):
            v = doc['bufferViews'][index]; start = v.get('byteOffset',0); size = v['byteLength']
            require(v.get('buffer',0)==0 and not v.get('byteStride') and not v.get('extensions') and
                    start>=0 and size>=0 and start+size<=doc['buffers'][0]['byteLength'], 'Unsupported buffer view')
            src.seek(base+start); return src.read(size)
        def array(index, kind, components):
            a = doc['accessors'][index]
            require(a['type']==kind and a['componentType'] in components and not a.get('sparse') and
                    not a.get('normalized') and not a.get('extensions'), 'Unsupported accessor')
            raw = read_view(a['bufferView']); offset = a.get('byteOffset',0)
            dtype = {5126:'<f4',5123:'<u2',5125:'<u4'}[a['componentType']]
            width = {'VEC3':3,'VEC2':2,'SCALAR':1}[kind]; count = a['count']
            require(count>0 and offset>=0 and offset%np.dtype(dtype).itemsize==0 and
                    offset+count*width*np.dtype(dtype).itemsize<=len(raw), 'Invalid accessor range')
            return np.frombuffer(raw,dtype,count*width,offset).reshape(count,width)
        def view(raw, target=None):
            index = len(out['bufferViews']); entry = dict(buffer=0,byteOffset=spool.tell(),byteLength=len(raw))
            if target: entry['target']=target
            out['bufferViews'].append(entry); spool.write(raw); spool.write(b'\0'*(-len(raw)%4)); return index
        def accessor(values, kind, component, target):
            index = len(out['accessors'])
            out['accessors'].append(dict(bufferView=view(values.tobytes(),target), componentType=component,
                                         count=len(values),type=kind,min=values.min(axis=0).tolist(),max=values.max(axis=0).tolist()))
            return index
        require(doc.get('meshes') and doc.get('images'), 'No geometry/textures')
        for mi, mesh in enumerate(doc['meshes']):
            primitives = mesh['primitives']; require(1<=len(primitives)<=64 and not mesh.get('weights') and not mesh.get('extensions'), 'Unsupported mesh')
            grid = 2**math.ceil(math.log2(math.ceil(math.sqrt(len(primitives)))))
            cell = atlas_size//grid; atlas = Image.new('RGB',(atlas_size,atlas_size)); positions=[]; texcoords=[]; indices=[]; offset=0
            for pi,p in enumerate(primitives):
                require(p.get('mode',4)==4 and set(p['attributes'])=={'POSITION','TEXCOORD_0'} and
                        not p.get('targets') and not p.get('extensions'), 'Unsupported primitive')
                pos = array(p['attributes']['POSITION'],'VEC3',{5126}); uv = array(p['attributes']['TEXCOORD_0'],'VEC2',{5126})
                idx = array(p['indices'],'SCALAR',{5123,5125}).ravel()
                require(len(pos)==len(uv) and len(idx)%3==0, 'Invalid vertex/index counts')
                finite = np.isfinite(pos).all(axis=1)
                if finite.any(): before.append([pos[finite].min(axis=0),pos[finite].max(axis=0)])
                report['vertices_before']+=len(pos); report['triangles_before']+=len(idx)//3
                tri = idx.reshape(-1,3); valid = (tri<len(pos)).all(axis=1)
                report['removed_triangles']['invalid_indices']+=int((~valid).sum()); tri=tri[valid]
                valid = (finite & np.isfinite(uv).all(axis=1))[tri].all(axis=1)
                report['removed_triangles']['nonfinite']+=int((~valid).sum()); tri=tri[valid]
                valid = (tri[:,0]!=tri[:,1]) & (tri[:,0]!=tri[:,2]) & (tri[:,1]!=tri[:,2])
                report['removed_triangles']['duplicate_indices']+=int((~valid).sum()); tri=tri[valid]
                xyz=pos[tri].astype('float64'); valid=np.any(np.cross(xyz[:,1]-xyz[:,0],xyz[:,2]-xyz[:,0])!=0,axis=1)
                report['removed_triangles']['zero_area']+=int((~valid).sum()); tri=tri[valid]

                # Sliver triangle removal (2 * Area / l_max^2 < 0.01) with AABB bounds preservation
                xyz = pos[tri].astype('float64')
                e0 = xyz[:, 1] - xyz[:, 0]
                e1 = xyz[:, 2] - xyz[:, 1]
                e2 = xyz[:, 0] - xyz[:, 2]
                l0_sq = np.sum(e0**2, axis=1)
                l1_sq = np.sum(e1**2, axis=1)
                l2_sq = np.sum(e2**2, axis=1)
                lmax_sq = np.maximum(np.maximum(l0_sq, l1_sq), l2_sq)
                cross = np.cross(e0, -e2)
                area_2x = np.sqrt(np.sum(cross**2, axis=1))
                valid_sliver = np.ones(len(tri), dtype=bool)
                non_zero = lmax_sq > 1e-12
                valid_sliver[non_zero] = (area_2x[non_zero] / lmax_sq[non_zero]) >= 0.01
                valid_sliver[~non_zero] = False

                # Ensure sliver removal does not delete AABB boundary vertices or violate chunk bounds
                is_bbox_vert = np.any((pos == pos[finite].min(axis=0)) | (pos == pos[finite].max(axis=0)), axis=1)
                surviving_verts = np.zeros(len(pos), dtype=bool)
                if np.any(valid_sliver):
                    surviving_verts[np.unique(tri[valid_sliver])] = True
                endangered_bbox = np.where(is_bbox_vert & (~surviving_verts))[0]
                for bv in endangered_bbox:
                    incident_tris = np.where((tri == bv).any(axis=1))[0]
                    if len(incident_tris) > 0:
                        compactness = np.zeros(len(incident_tris))
                        nz = non_zero[incident_tris]
                        compactness[nz] = area_2x[incident_tris][nz] / lmax_sq[incident_tris][nz]
                        best_tri = incident_tris[np.argmax(compactness)]
                        valid_sliver[best_tri] = True
                        surviving_verts[tri[best_tri]] = True

                report['removed_triangles']['sliver'] += int((~valid_sliver).sum())
                tri = tri[valid_sliver]
                _, first=np.unique(np.sort(tri,axis=1),axis=0,return_index=True)
                report['removed_triangles']['duplicate_faces']+=len(tri)-len(first)
                tri=tri[np.sort(first)]
                used, remap=np.unique(tri,return_inverse=True)
                tri_remapped = remap.reshape(-1, 3)
                pos_used = np.copy(pos[used])

                if len(tri_remapped) > 0 and len(pos_used) > 3:
                    edges = np.concatenate([tri_remapped[:, [0, 1]], tri_remapped[:, [1, 2]], tri_remapped[:, [2, 0]]], axis=0)
                    sorted_edges = np.sort(edges, axis=1)
                    unique_edges, counts = np.unique(sorted_edges, axis=0, return_counts=True)
                    boundary_edges = unique_edges[counts == 1]
                    boundary_mask = np.zeros(len(pos_used), dtype=bool)
                    if len(boundary_edges) > 0:
                        boundary_mask[np.unique(boundary_edges)] = True

                    undirected = unique_edges
                    adj_src = np.concatenate([undirected[:, 0], undirected[:, 1]])
                    adj_dst = np.concatenate([undirected[:, 1], undirected[:, 0]])
                    deg = np.bincount(adj_src, minlength=len(pos_used))
                    valid_deg = deg > 0

                    c_sum = np.zeros_like(pos_used, dtype='float64')
                    np.add.at(c_sum, adj_src, pos_used[adj_dst])
                    centroid = np.copy(pos_used)
                    centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]

                    xyz_u = pos_used[tri_remapped].astype('float64')
                    tri_normals = np.cross(xyz_u[:, 1] - xyz_u[:, 0], xyz_u[:, 2] - xyz_u[:, 0])
                    v_norm = np.zeros_like(pos_used, dtype='float64')
                    for k in range(3):
                        np.add.at(v_norm, tri_remapped[:, k], tri_normals)
                    v_norm_len = np.linalg.norm(v_norm, axis=1, keepdims=True)
                    v_normals = np.where(v_norm_len > 1e-8, v_norm / np.maximum(v_norm_len, 1e-8), np.array([0.0, 1.0, 0.0]))

                    # Base footprint radius across neighbors relative to neighbor centroid
                    r_lens = np.linalg.norm(pos_used[adj_dst] - centroid[adj_src], axis=1)
                    r_sum = np.zeros(len(pos_used), dtype='float64')
                    np.add.at(r_sum, adj_src, r_lens)
                    base_radius = np.zeros(len(pos_used), dtype='float64')
                    base_radius[valid_deg] = r_sum[valid_deg] / deg[valid_deg]
                    base_radius = np.maximum(base_radius, 1e-6)

                    disp = pos_used - centroid
                    h = np.sum(disp * v_normals, axis=1)
                    disp_len = np.linalg.norm(disp, axis=1)
                    spike_mask = valid_deg & (np.abs(h) > 2.0 * base_radius) & (disp_len > 1.5 * base_radius) & (~boundary_mask)
                    if np.any(spike_mask):
                        clamped_h = np.clip(h[spike_mask], -base_radius[spike_mask], base_radius[spike_mask])
                        pos_used[spike_mask] = centroid[spike_mask] + clamped_h[:, None] * v_normals[spike_mask]
                        report['culled_spikes'] += int(np.sum(spike_mask))

                    y_ground = float(np.percentile(pos_used[:, 1], 5))
                    road_mask = valid_deg & (v_normals[:, 1] >= 0.85) & (pos_used[:, 1] <= y_ground + 12.0) & (~boundary_mask)
                    if np.any(road_mask):
                        lambda_val, mu_val = 0.50, -0.53
                        for _ in range(4):
                            c_sum[:] = 0.0
                            np.add.at(c_sum, adj_src, pos_used[adj_dst])
                            centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]
                            lap = centroid - pos_used
                            pos_used[road_mask] += lambda_val * lap[road_mask]

                            c_sum[:] = 0.0
                            np.add.at(c_sum, adj_src, pos_used[adj_dst])
                            centroid[valid_deg] = c_sum[valid_deg] / deg[valid_deg, None]
                            lap = centroid - pos_used
                            pos_used[road_mask] += mu_val * lap[road_mask]
                        report['smoothed_road_vertices'] += int(np.sum(road_mask))

                mat=doc['materials'][p['material']]; pbr=mat['pbrMetallicRoughness']; texinfo=pbr['baseColorTexture']
                require(set(mat)<= {'name','extras','doubleSided','extensions','pbrMetallicRoughness'} and
                        mat.get('extensions')=={'KHR_materials_unlit':{}} and
                        set(pbr)<= {'baseColorTexture','metallicFactor','roughnessFactor'} and
                        pbr.get('metallicFactor',0)==0 and pbr.get('roughnessFactor',1)==1 and
                        set(texinfo)<= {'index','texCoord'} and texinfo.get('texCoord',0)==0, 'Unsupported material')
                texture=doc['textures'][texinfo['index']]; sampler=doc['samplers'][texture['sampler']]
                require(not texture.get('extensions') and sampler.get('wrapS',10497)==33071 and sampler.get('wrapT',10497)==33071 and
                        sampler.get('magFilter',9729)==9729 and sampler.get('minFilter',9987)==9987, 'Unsupported sampler')
                im=doc['images'][texture['source']]; require(im.get('mimeType')=='image/jpeg' and 'uri' not in im and not im.get('extensions'), 'Expected embedded JPEG')
                with Image.open(io.BytesIO(read_view(im['bufferView']))) as image:
                    require(image.format=='JPEG', 'Expected JPEG data'); image=image.convert('RGB')
                    scale=min((cell-4)/image.width,(cell-4)/image.height)
                    w,h=max(1,round(image.width*scale)),max(1,round(image.height*scale))
                    image=image.resize((w,h),Image.Resampling.LANCZOS)
                x,y=(pi%grid)*cell+2,(pi//grid)*cell+2
                padded=Image.fromarray(np.pad(np.asarray(image),((2,2),(2,2),(0,0)),mode='edge'))
                atlas.paste(padded,(x-2,y-2))
                mapped=np.clip(uv[used],0,1).astype('float64')
                mapped=(mapped*[w,h]+[x,y])/atlas_size
                positions.append(pos_used.astype('<f4')); texcoords.append(mapped.astype('<f4')); indices.append((remap.reshape(-1,1)+offset).astype('<u4')); offset+=len(used)
            require(offset>0, 'Mesh has no surviving geometry')
            pos=np.concatenate(positions); uv=np.concatenate(texcoords); idx=np.concatenate(indices)
            after.append([pos.min(axis=0),pos.max(axis=0)])
            report['vertices_after']+=len(pos); report['triangles_after']+=len(idx)//3
            attrs=dict(POSITION=accessor(pos,'VEC3',5126,34962),TEXCOORD_0=accessor(uv,'VEC2',5126,34962))
            primitive=dict(attributes=attrs,indices=accessor(idx,'SCALAR',5125,34963),material=mi)
            if any('extras' in p for p in primitives): primitive['extras']={'source_primitives':[p.get('extras') for p in primitives]}
            out['meshes'][mi]['primitives']=[primitive]
            stream=io.BytesIO(); atlas.save(stream,format='JPEG',quality=92,subsampling=0)
            out['images'].append(dict(bufferView=view(stream.getvalue()),mimeType='image/jpeg'))
            out['textures'].append(dict(source=mi,sampler=0))
            require(len({p.get('doubleSided',False) for p in [doc['materials'][v['material']] for v in primitives]})==1, 'Mixed culling modes')
            out['materials'].append(dict(doubleSided=mat.get('doubleSided',False),extensions={'KHR_materials_unlit':{}},
                                         pbrMetallicRoughness=dict(baseColorTexture=dict(index=mi),metallicFactor=0,roughnessFactor=1)))
        for name, values in [('before',before),('after',after)]:
            values=np.asarray(values); report['bounds_'+name]=[values[:,0].min(axis=0).tolist(),values[:,1].max(axis=0).tolist()]
        b_before = np.asarray(report['bounds_before'])
        b_after = np.asarray(report['bounds_after'])
        # Horizontal tile domain footprint (X, Z) must always match exactly for tile stitching
        h_match = np.allclose(b_before[:, [0, 2]], b_after[:, [0, 2]], rtol=0, atol=1e-5)
        # Vertical bounds (Y): exact match if no spikes culled, or within bounds if vertical spikes were projected
        if report['culled_spikes'] == 0:
            v_match = np.allclose(b_before[:, 1], b_after[:, 1], rtol=0, atol=1e-5)
        else:
            v_match = (b_after[0, 1] >= b_before[0, 1] - 1e-5) and (b_after[1, 1] <= b_before[1, 1] + 1e-5)
        require(h_match and v_match, 'Cleanup changed geometry bounds')
        report['cleaned_degenerate_count']=sum(report['removed_triangles'].values())
        report['unused_vertices_removed']=report['vertices_before']-report['vertices_after']
        for key in ('meshes','materials','images'):
            report[key+'_before']=len(doc[key]); report[key+'_after']=len(out[key])
        size=spool.tell(); out['buffers']=[dict(byteLength=size)]
        header=json.dumps(out,ensure_ascii=False,separators=(',',':'),allow_nan=False).encode(); header+=b' '*(-len(header)%4)
        require(28+len(header)+size<2**32, 'Output exceeds GLB limit')
        temporary=None
        try:
            with tempfile.NamedTemporaryFile(dir=output.parent,delete=False) as f:
                temporary=f.name; f.write(struct.pack('<III',0x46546c67,2,28+len(header)+size))
                f.write(struct.pack('<II',len(header),0x4e4f534a)+header); f.write(struct.pack('<II',size,0x004e4942))
                spool.seek(0); shutil.copyfileobj(spool,f); f.flush(); os.fsync(f.fileno())
            report['output_sha256']=sha(temporary); os.replace(temporary,output)
        finally:
            if temporary and os.path.exists(temporary): os.unlink(temporary)
    return report


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input',required=True,type=Path); parser.add_argument('--output',required=True,type=Path)
    parser.add_argument('--atlas-size',type=int,choices=(2048,4096),default=2048); parser.add_argument('--report',type=Path)
    args=parser.parse_args()
    if args.report:
        require(args.report.resolve() not in (args.input.resolve(),args.output.resolve()) and
                not (args.report.exists() and any(p.exists() and os.path.samefile(args.report,p) for p in (args.input,args.output))), 'Report aliases GLB')
    result=clean(args.input,args.output,args.atlas_size)
    text=json.dumps(result,indent=2,ensure_ascii=False)
    if args.report: args.report.write_text(text+'\n',encoding='utf-8')
    print(text)
