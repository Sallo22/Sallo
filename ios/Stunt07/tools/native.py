"""Experimental Linux cross build. Requires Clang/LLD 19 and Pillow. No Apple SDK."""
import plistlib, subprocess as sp, tempfile, zipfile
from pathlib import Path
from PIL import Image
libs={
'/usr/lib/libSystem.B.dylib':'dyld_stub_binder',
'/usr/lib/libobjc.A.dylib':'_objc_release _objc_unsafeClaimAutoreleasedReturnValue _objc_msgSend _objc_retainAutoreleasedReturnValue _objc_alloc _objc_storeStrong _objc_autoreleasePoolPop _objc_autoreleasePoolPush __objc_empty_cache _OBJC_METACLASS_$_NSObject',
'UIKit':'_UIApplicationMain _OBJC_CLASS_$_UIWindow _OBJC_CLASS_$_UIScreen _OBJC_CLASS_$_UIViewController _OBJC_METACLASS_$_UIViewController _OBJC_CLASS_$_UIResponder _OBJC_METACLASS_$_UIResponder',
'Foundation':'_NSStringFromClass _OBJC_CLASS_$_NSBundle',
'CoreFoundation':'___CFConstantStringClassReference',
'WebKit':'_OBJC_CLASS_$_WKWebView _OBJC_CLASS_$_WKWebViewConfiguration'}
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    app=root/'Payload/Stunt07.app'
    app.mkdir(parents=True)
    links=[]
    for i,(name,symbols) in enumerate(libs.items()):
        path=name if name.startswith('/') else f'/System/Library/Frameworks/{name}.framework/{name}'
        stub=root/f'{i}.tbd'
        stub.write_text(f"""--- !tapi-tbd
tbd-version: 4
targets: [ arm64-ios ]
install-name: '{path}'
exports:
  - targets: [ arm64-ios ]
    symbols: [ {', '.join(symbols.split())} ]
...
""")
        links.append(stub)
    sp.check_call(['clang-19','-target','arm64-apple-ios16.0','-DSTUNT_CROSS','-Os','-fobjc-arc','-c','native/Main.m','-o',root/'main.o'])
    sp.check_call(['ld64.lld-19','-arch','arm64','-platform_version','ios','16.0','16.0','-no_fixup_chains','-no_adhoc_codesign',root/'main.o',*links,'-o',app/'Stunt07'])
    (app/'index.html').write_bytes(Path('Resources/index.html').read_bytes())
    for i in [2,3]:
        Image.open('Assets.xcassets/AppIcon.appiconset/Icon.png').resize((60*i,60*i)).save(app/f'Icon60@{i}x.png')
    info=dict(CFBundleExecutable='Stunt07',CFBundleName='Stunt07',CFBundleDisplayName='STUNT 07',CFBundlePackageType='APPL',CFBundleIdentifier='com.sallo22.stunt07.city',CFBundleInfoDictionaryVersion='6.0',CFBundleVersion='3',CFBundleShortVersionString='1.2',LSRequiresIPhoneOS=True,MinimumOSVersion='16.0',UIDeviceFamily=[1],UIRequiredDeviceCapabilities=['arm64'],CFBundleSupportedPlatforms=['iPhoneOS'],UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight'],CFBundleIcons=dict(CFBundlePrimaryIcon=dict(CFBundleIconFiles=['Icon60'])))
    (app/'Info.plist').write_bytes(plistlib.dumps(info,fmt=plistlib.FMT_BINARY))
    with zipfile.ZipFile('STUNT07-unsigned.ipa','w',zipfile.ZIP_DEFLATED,compresslevel=2) as z:
        for f in app.iterdir():z.write(f,f.relative_to(root))
        for asset in Path('Resources').glob('*.js'):z.write(asset,'Payload/Stunt07.app/'+asset.name)
