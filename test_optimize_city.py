import json
import struct
import tempfile
import unittest
from pathlib import Path


def glb(doc, binary):
    j = json.dumps(doc, separators=(',', ':')).encode()
    j += b' ' * (-len(j) % 4)
    binary += b'\0' * (-len(binary) % 4)
    return struct.pack('<4sIIII', b'glTF', 2, 28 + len(j) + len(binary), len(j), 0x4e4f534a) + j + struct.pack('<II', len(binary), 0x004e4942) + binary


def fixture():
    doc = {'asset': {'version': '2.0'}, 'buffers': [{'byteLength': 24}],
           'bufferViews': [{'buffer': 0, 'byteOffset': 0, 'byteLength': 8}, {'buffer': 0, 'byteOffset': 8, 'byteLength': 8}, {'buffer': 0, 'byteOffset': 16, 'byteLength': 8}],
           'images': [{'bufferView': 1, 'mimeType': 'image/jpeg'}, {'bufferView': 1, 'mimeType': 'image/jpeg'}],
           'textures': [{'source': 0}], 'materials': [{'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'baseColorFactor': [1, 1, 1, 1]}}],
           'accessors': [{'bufferView': 0, 'componentType': 5123, 'count': 3, 'type': 'SCALAR'}, {'bufferView': 2, 'componentType': 5123, 'count': 3, 'type': 'SCALAR'}]}
    return doc, b'GEOMETRYIMAGE123INDICES!'


class TestStrip(unittest.TestCase):
    def test_strip_preserves_geometry_and_shared_images(self):
        from optimize_city import optimize
        doc, binary = fixture()
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / 'city.glb'
            path.write_bytes(glb(doc, binary))
            optimize(path)
            raw = path.read_bytes()
            n = struct.unpack_from('<I', raw, 12)[0]
            result = json.loads(raw[20:20+n]); data = raw[28+n:]
            self.assertNotIn('images', result); self.assertNotIn('textures', result)
            self.assertNotIn('baseColorTexture', result['materials'][0]['pbrMetallicRoughness'])
            for i in (0, 2):
                old = doc['bufferViews'][i]; new = result['bufferViews'][i]
                self.assertEqual(binary[old['byteOffset']:old['byteOffset']+old['byteLength']], data[new['byteOffset']:new['byteOffset']+new['byteLength']])
            self.assertEqual(doc['accessors'], result['accessors'])

    def test_malformed_never_changes_file(self):
        from optimize_city import optimize
        doc, binary = fixture()
        cases = [b'glTF', glb({**doc, 'images': [{'uri': 'external.jpg'}]}, binary),
                 glb({**doc, 'extensionsUsed': ['EXT_meshopt_compression']}, binary),
                 glb({**doc, 'accessors': [{'bufferView': 1}]}, binary),
                 glb({**doc, 'bufferViews': [{'buffer': 0, 'byteLength': 999}]}, binary)]
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / 'city.glb'
            for content in cases:
                path.write_bytes(content)
                with self.assertRaises((ValueError, TypeError)):
                    optimize(path)
                self.assertEqual(content, path.read_bytes())

if __name__ == '__main__': unittest.main()
