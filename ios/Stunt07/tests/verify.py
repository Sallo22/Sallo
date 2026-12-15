import os,sys,plistlib,struct,zipfile,subprocess,tempfile
z=zipfile.ZipFile(sys.argv[1])
signed='--signed' in sys.argv
assert not z.testzip()
p='Payload/Stunt07.app/'
assert all(i.startswith('Payload/') and '..' not in i for i in z.namelist())
info=plistlib.loads(z.read(p+'Info.plist'))
assert info['CFBundleExecutable']=='Stunt07' and info['MinimumOSVersion']=='16.0'
assert info['CFBundleIdentifier']=='com.sallo22.stunt07.city' and info['CFBundleIcons']
assert set(info['UISupportedInterfaceOrientations'])=={'UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight'}
assert z.getinfo(p+'Stunt07').external_attr>>16 & 0o111
b=z.read(p+'Stunt07')
magic,cpu,_,kind,n=struct.unpack_from('<5I',b)
assert (magic,cpu,kind)==(0xfeedfacf,0x100000c,2)
pos=32
commands={}
for _ in range(n):
 t,l=struct.unpack_from('<II',b,pos)
 commands[t]=b[pos:pos+l]
 pos+=l
assert struct.unpack_from('<II',commands[0x32],8)==(2,16<<16)
assert (29 in commands)==signed and (p+'embedded.mobileprovision' in z.namelist())==signed
if signed:
 with tempfile.TemporaryDirectory() as d:
  subprocess.check_call(['unzip','-q',sys.argv[1],'-d',d])
  subprocess.check_call(['codesign','--verify','--strict',d+'/'+p])
html=z.read(p+'index.html')
assert len(html)>400000 and b'webgl2' in html and subprocess.check_output(['git','rev-parse','HEAD']).strip() in html
print('Verified arm64 iOS 16',len(html))
assert info['CFBundleSupportedPlatforms']==['iPhoneOS']
assert any(x.endswith(('.car','.png')) for x in z.namelist())
assert all(lib in b for lib in (b'/UIKit.framework/UIKit',b'/WebKit.framework/WebKit',b'/libobjc.A.dylib'))
assert 0x80000028 in commands and 0x19 in commands
assert b'gas' in html and 'Подъём'.encode() in html
if os.path.isfile('Resources/index.html'):
 assert open('Resources/index.html','rb').read()==html
if b'window.offlineRoads=true' in html:
 import json,hashlib,base64,io
 from PIL import Image
 files=json.load(open('materials.lock.json'))
 roads=json.load(open('game/roads.json'))
 assert set(files)=={r[0]+'_'+s for r in roads for s in ['Diffuse','nor_gl','Rough']}
 for key,(_,digest,size) in files.items():
  js=z.read(p+key+'.js')
  assert js.startswith(b'window.roadJPEG("') and js.endswith(b'");')
  jpeg=base64.b64decode(js.split(b'"')[1],validate=True)
  assert js==open('Resources/'+key+'.js','rb').read(), key
  assert 0<len(jpeg)<size, key
  with Image.open(io.BytesIO(jpeg)) as im:
   limit=2048 if key.endswith('_Diffuse') else 1024
   assert im.format=='JPEG' and max(im.size)<=limit, key
   im.load()
 assert sum(z.getinfo(p+k+'.js').file_size for k in files)<120_000_000
 print('Verified offline maps',len(files))
elif os.environ.get('GITHUB_ACTIONS'):
 raise AssertionError('missing offline materials')
