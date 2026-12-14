"""Build offline texture scripts. No network access from the game."""
from pathlib import Path
import base64, hashlib, subprocess, concurrent.futures, json, os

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
    path.write_bytes(b'window.roadJPEG("'+base64.b64encode(data)+b'");')
    print(key, size, flush=True)

if __name__ == '__main__':
    Path('Resources').mkdir(exist_ok=True)
    files = json.loads(Path('materials.lock.json').read_text())
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        list(pool.map(pack,files))
