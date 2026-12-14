from pathlib import Path as P
import zlib,struct,json,subprocess
out=P('Resources')
out.mkdir(exist_ok=True)
sha=subprocess.check_output(['git','rev-parse','HEAD']).decode().strip()
js=subprocess.check_output(['node_modules/.bin/esbuild','game/game.js','--bundle','--minify','--target=safari16']).decode()
(out/'index.html').write_text(P('game/index.html').read_text().split('</body>')[0]+('<script>window.offlineRoads=true</script>' if list(out.glob('*.js')) else '')+'<!-- '+sha+' -->\n<script>'+js.replace('</script','<\\/script')+'</script><!--'+P('node_modules/three/LICENSE').read_text()+'--></body></html>')
# Slanted 07 monogram
def chunk(t,b):
 return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b))
def pixel(x,y):
 x+=int((y-512)*.19)
 if 245<y<779 and ((170<x<500 and not(270<x<400 and 345<y<679)) or (550<x<870 and y<345) or 770-(y-345)*.36<x<870-(y-345)*.36 and y>=345):return b'\xff\xfa\xee'
 return bytes([255,105-y//17,24])
p=P('Assets.xcassets/AppIcon.appiconset')
p.mkdir(parents=True,exist_ok=True)
meta=dict(info=dict(author='xcode',version=1))
(p.parent/'Contents.json').write_text(json.dumps(meta))
(p/'Contents.json').write_text(json.dumps(dict(**meta,images=[dict(filename='Icon.png',idiom='universal',platform='ios',size='1024x1024')])))
(p/'Icon.png').write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',1024,1024,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+b''.join(pixel(x,y) for x in range(1024)) for y in range(1024))))+chunk(b'IEND',b''))
