"""Package the private Sites download page with a verified LastLine IPA."""

import argparse
import base64
import hashlib
import plistlib
import zipfile
from pathlib import Path


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('ipa', type=Path)
parser.add_argument('output', type=Path)
args = parser.parse_args()

ipa = args.ipa.read_bytes()
version = hashlib.sha256(ipa).hexdigest()[:12]
with zipfile.ZipFile(args.ipa) as archive:
    info = plistlib.loads(archive.read('Payload/LastLine.app/Info.plist'))
release = info['CFBundleShortVersionString']
page = Path(__file__).with_name('index.html').read_text(encoding='utf-8')
page = (page.replace('__IPA_VERSION__', version)
        .replace('__IPA_RELEASE__', release)
        .replace('__IPA_BASE64__', base64.b64encode(ipa).decode('ascii')))

args.output.mkdir(parents=True, exist_ok=True)
(args.output / 'index.html').write_text(page, encoding='utf-8')
(args.output / 'LastLine.ipa').write_bytes(ipa)
