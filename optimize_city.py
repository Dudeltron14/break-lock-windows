"""Remove embedded GLB images from a COPY; original-texture mode will change.

The active city stylization uses its own shader/textures. This tool only supports
single-buffer GLB 2 files without extensions other than KHR_materials_unlit.
Run on exported copies, never on the source maps.
"""
import json
import os
from pathlib import Path
import struct
import sys
import tempfile

JSON_CHUNK = 0x4E4F534A
BIN_CHUNK = 0x004E4942
TEXTURE_KEYS = {'baseColorTexture', 'metallicRoughnessTexture', 'normalTexture', 'occlusionTexture', 'emissiveTexture'}


def optimize(path):
    path = Path(path).resolve()
    source_maps = (Path(__file__).resolve().parent / 'game' / 'maps').resolve()
    if path == source_maps or source_maps in path.parents:
        raise ValueError('Refusing to modify source maps; optimize an exported copy')
    temp = None
    try:
        with path.open('rb') as src:
            size = os.fstat(src.fileno()).st_size
            header = src.read(20)
            if len(header) != 20:
                raise ValueError('Truncated GLB header')
            magic, version, total, json_size, kind = struct.unpack('<4sIIII', header)
            if (magic != b'glTF' or version != 2 or total != size or kind != JSON_CHUNK
                    or json_size % 4 or json_size > size - 28):
                raise ValueError('Invalid GLB header or JSON chunk')
            doc = json.loads(src.read(json_size))
            chunk = src.read(8)
            if len(chunk) != 8:
                raise ValueError('Missing BIN chunk')
            bin_size, kind = struct.unpack('<II', chunk)
            bin_start = src.tell()
            if kind != BIN_CHUNK or bin_size % 4 or bin_start + bin_size != size:
                raise ValueError('Invalid BIN chunk or unsupported additional chunks')
            if doc.get('asset', {}).get('version') != '2.0':
                raise ValueError('Not glTF 2.0')
            if set(doc.get('extensionsUsed', [])) - {'KHR_materials_unlit'} or set(doc.get('extensionsRequired', [])) - {'KHR_materials_unlit'}:
                raise ValueError('Unsupported glTF extensions')
            # Undeclared extensions can hide buffer and texture references too.
            def check_extensions(value):
                if isinstance(value, dict):
                    extensions = value.get('extensions', {})
                    if not isinstance(extensions, dict) or set(extensions) - {'KHR_materials_unlit'}:
                        raise ValueError('Unsupported glTF extension')
                    for child in value.values():
                        check_extensions(child)
                elif isinstance(value, list):
                    for child in value:
                        check_extensions(child)
            check_extensions(doc)
            buffers = doc.get('buffers', [])
            if len(buffers) != 1 or 'uri' in buffers[0] or not isinstance(buffers[0].get('byteLength'), int) or not 0 <= bin_size - buffers[0]['byteLength'] <= 3:
                raise ValueError('Expected one embedded buffer with valid length')
            length = buffers[0]['byteLength']
            views = doc.get('bufferViews', [])
            ranges = []
            for v in views:
                start, n = v.get('byteOffset', 0), v.get('byteLength')
                if v.get('buffer') != 0 or type(start) is not int or type(n) is not int or start < 0 or n <= 0 or start % 4 or start + n > length or 'extensions' in v:
                    raise ValueError('Invalid or unsupported bufferView')
                ranges.append((start, start+n))
            image_views = set()
            for image in doc.get('images', []):
                i = image.get('bufferView')
                if 'uri' in image or type(i) is not int or not 0 <= i < len(views) or image.get('mimeType') not in ('image/jpeg', 'image/png'):
                    raise ValueError('Image must be an embedded JPEG or PNG bufferView')
                image_views.add(i)
            for i in image_views:
                a, b = ranges[i]
                if any(j not in image_views and a < end and start < b for j, (start, end) in enumerate(ranges)):
                    raise ValueError('Image overlaps non-image bufferView')
            for accessor in doc.get('accessors', []):
                refs = [accessor.get('bufferView')]
                sparse = accessor.get('sparse', {})
                refs += [sparse.get('indices', {}).get('bufferView'), sparse.get('values', {}).get('bufferView')]
                if any(r is not None and (type(r) is not int or not 0 <= r < len(views) or r in image_views) for r in refs):
                    raise ValueError('Invalid accessor bufferView or image shared with geometry')
            for material in doc.get('materials', []):
                for key in TEXTURE_KEYS:
                    material.pop(key, None)
                    material.get('pbrMetallicRoughness', {}).pop(key, None)
            for key in ('images', 'textures', 'samplers'):
                doc.pop(key, None)
            offset = 0
            for i, view in enumerate(views):
                view['byteOffset'] = offset
                if i in image_views:
                    view['byteLength'] = 4
                    view.pop('byteStride', None)
                    view.pop('target', None)
                offset += (view['byteLength'] + 3) & ~3
            buffers[0]['byteLength'] = offset
            encoded = json.dumps(doc, separators=(',', ':'), ensure_ascii=False, allow_nan=False).encode('utf-8')
            encoded += b' ' * (-len(encoded) % 4)
            total = 28 + len(encoded) + offset
            if total > 0xffffffff:
                raise ValueError('GLB too large')
            with tempfile.NamedTemporaryFile(dir=path.parent, prefix='.optimize-city-', delete=False) as dst:
                temp = dst.name
                dst.write(struct.pack('<4sIIII', b'glTF', 2, total, len(encoded), JSON_CHUNK))
                dst.write(encoded)
                dst.write(struct.pack('<II', offset, BIN_CHUNK))
                for i, (start, end) in enumerate(ranges):
                    if i in image_views:
                        dst.write(b'\0' * 4)
                        continue
                    src.seek(bin_start + start)
                    remaining = end - start
                    while remaining:
                        block = src.read(min(1024 * 1024, remaining))
                        if not block:
                            raise ValueError('Truncated bufferView')
                        dst.write(block)
                        remaining -= len(block)
                    dst.write(b'\0' * (-(end - start) % 4))
                dst.flush()
                os.fsync(dst.fileno())
        os.replace(temp, path)
        temp = None
        return size, total
    finally:
        if temp is not None:
            os.unlink(temp)


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit('Usage: python optimize_city.py <exported-copy.glb>')
    try:
        before, after = optimize(sys.argv[1])
        print(f'{before} -> {after} bytes')
    except (OSError, ValueError, TypeError, KeyError, struct.error) as exc:
        sys.exit(f'Optimization failed: {exc}')
