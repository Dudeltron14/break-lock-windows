"""Tiny SYNTHETIC fixtures; these are never captured city data."""
import hashlib
import io
import json
import struct
import tempfile
from pathlib import Path
import numpy as np
from PIL import Image


def fixture(path):
    doc = dict(asset=dict(version='2.0', copyright='Synthetic test', extras={'origin': 123}),
               meshes=[{'primitives': []}], nodes=[{'mesh': 0}], scenes=[{'nodes': [0]}], scene=0,
               materials=[], textures=[], images=[], accessors=[], bufferViews=[],
               samplers=[dict(wrapS=33071, wrapT=33071)], extensionsUsed=['KHR_materials_unlit'])
    data = bytearray()
    def view(raw):
        n = len(doc['bufferViews'])
        doc['bufferViews'].append(dict(buffer=0, byteOffset=len(data), byteLength=len(raw)))
        data.extend(raw); data.extend(b'\0' * (-len(data) % 4))
        return n
    for tile, (w, h) in enumerate([(32, 16), (16, 32)]):
        attrs = {}
        for name, values, kind in [('POSITION', [[tile*2,0,0],[tile*2+1,0,0],[tile*2,1,0],[tile*2,0,0]], 'VEC3'),
                                    ('TEXCOORD_0', [[-0.2,-0.2],[1.2,0],[0,1.2],[0,0]], 'VEC2')]:
            attrs[name] = len(doc['accessors'])
            doc['accessors'].append(dict(bufferView=view(np.array(values, '<f4').tobytes()), componentType=5126, count=4, type=kind))
        idx = len(doc['accessors'])
        sample_indices = np.array([0,1,2,0,1,2,0,0,1,0,3,1,0,1,99], '<u2')
        doc['accessors'].append(dict(bufferView=view(sample_indices.tobytes()), componentType=5123, count=int(sample_indices.size), type='SCALAR'))
        pixels = np.zeros((h,w,3), 'uint8'); pixels[:h//2] = (220,20,20) if tile == 0 else (20,220,20)
        pixels[h//2:] = (20,20,220)
        stream = io.BytesIO(); Image.fromarray(pixels).save(stream, format='JPEG', quality=95)
        doc['images'].append(dict(bufferView=view(stream.getvalue()), mimeType='image/jpeg'))
        doc['textures'].append(dict(source=tile, sampler=0))
        doc['materials'].append(dict(extensions={'KHR_materials_unlit': {}}, pbrMetallicRoughness={'baseColorTexture': {'index': tile}}))
        doc['meshes'][0]['primitives'].append(dict(attributes=attrs, indices=idx, material=tile))
    doc['buffers'] = [dict(byteLength=len(data))]
    header = json.dumps(doc).encode(); header += b' ' * (-len(header)%4)
    path.write_bytes(struct.pack('<III', 0x46546c67, 2, 28+len(header)+len(data)) + struct.pack('<II',len(header),0x4e4f534a)+header+struct.pack('<II',len(data),0x004e4942)+data)


def main():
    from clean_aleph_mesh import clean
    with tempfile.TemporaryDirectory() as folder:
        src, dst = Path(folder)/'synthetic.glb', Path(folder)/'atlas.glb'
        fixture(src); original = hashlib.sha256(src.read_bytes()).hexdigest()
        report = clean(src, dst, 2048)
        raw = dst.read_bytes(); size = struct.unpack_from('<I', raw, 12)[0]
        doc = json.loads(raw[20:20+size]); base = 28+size
        def array(index):
            a = doc['accessors'][index]; v = doc['bufferViews'][a['bufferView']]
            return np.frombuffer(raw, '<u4' if a['componentType']==5125 else '<f4', a['count'] * {'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']], base+v['byteOffset']).reshape(a['count'],-1)
        p = doc['meshes'][0]['primitives'][0]; pos = array(p['attributes']['POSITION']); uv = array(p['attributes']['TEXCOORD_0']); idx = array(p['indices']).ravel()
        assert len(doc['materials']) == len(doc['images']) == 1
        assert np.array_equal(pos, [[0,0,0],[1,0,0],[0,1,0],[2,0,0],[3,0,0],[2,1,0]])
        assert np.array_equal(idx, np.arange(6)) and idx.max() < len(pos)
        assert np.isclose((uv[1,0]-uv[0,0])/(uv[2,1]-uv[0,1]), 2)
        assert np.isclose((uv[4,0]-uv[3,0])/(uv[5,1]-uv[3,1]), 0.5)
        assert all(v['byteOffset']%4 == 0 for v in doc['bufferViews'])
        assert doc['asset']['extras'] == {'origin':123} and doc['asset']['copyright']=='Synthetic test'
        v = doc['bufferViews'][doc['images'][0]['bufferView']]
        atlas = np.asarray(Image.open(io.BytesIO(raw[base+v['byteOffset']:base+v['byteOffset']+v['byteLength']])))
        for k, expected in [(0,0),(2,2),(3,1),(5,2)]:
            x,y = np.floor(uv[k]*2048).astype(int)
            assert atlas[y,x].argmax() == expected, (k, atlas[y,x])
        assert report['triangles_before']==2*5 and report['triangles_after']==2
        assert report['cleaned_degenerate_count']==2*4
        assert report['removed_triangles']['duplicate_faces']==2
        assert report['source_sha256']==original==hashlib.sha256(src.read_bytes()).hexdigest()
        assert report['output_sha256']==hashlib.sha256(raw).hexdigest()
        assert report['bounds_before']==report['bounds_after']
        assert report['unused_vertices_removed']==2
        try:
            clean(src, src)
            assert False, 'Must reject overwriting the source'
        except ValueError:
            pass
    print('Synthetic Aleph cleanup self-test passed')


if __name__ == '__main__':
    main()
