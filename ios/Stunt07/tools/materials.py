"""Build verified, optimized offline road textures."""
from pathlib import Path
import base64, hashlib, subprocess, concurrent.futures, json, os, io
try:
    from PIL import Image
except ImportError:
    subprocess.check_call([os.sys.executable, '-m', 'pip', 'install', '--break-system-packages', 'Pillow'])
    from PIL import Image

def pack(key):
    path = Path('Resources') / (key + '.js')
    url, digest, size = files[key]
    src = Path(os.environ.get('STUNT_CACHE','Resources/cache')) / (key + '.jpg')
    if src.exists():
        data = src.read_bytes()
    else:
        assert url.startswith('https://dl.polyhaven.org/file/ph-assets/Textures/jpg/')
        data = subprocess.check_output(['curl','-fsSL','--retry','4','--max-time','120',url])
    assert len(data)==size and hashlib.sha256(data).hexdigest()==digest, key
    with Image.open(io.BytesIO(data)) as im:
        im = im.convert('RGB')
        im.thumbnail((2048,2048) if key.endswith('_Diffuse') else (1024,1024), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        im.save(buf, format='JPEG', quality=88 if key.endswith('_nor_gl') else 85, optimize=False, subsampling=0 if key.endswith('_nor_gl') else 2)
    packed = buf.getvalue()
    path.write_bytes(b'window.roadJPEG("'+base64.b64encode(packed)+b'");')
    print(key, size, '->', len(packed), flush=True)

if __name__ == '__main__':
    Path('Resources').mkdir(exist_ok=True)
    files = json.loads(Path('materials.lock.json').read_text())
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        list(pool.map(pack,files))
    print('Packed texture scripts:', sum(p.stat().st_size for p in Path('Resources').glob('*.js')), 'bytes')
