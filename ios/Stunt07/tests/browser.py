"""Run from project root, after npm run build. Requires Chromium and Python Playwright."""
from pathlib import Path
import subprocess as sp
from playwright.sync_api import sync_playwright
source=Path('game/game.js').read_text()+"""
window.qa={ advance, get s(){return s},get input(){return input},mem:()=>({...renderer.info.memory}),draw(){render(performance.now())} }
"""
js=sp.check_output(['node_modules/.bin/esbuild','--bundle','--minify'],input=source.encode(),cwd='game',executable='../node_modules/.bin/esbuild').decode()
html=Path('game/index.html').read_text()+'<script>window.requestAnimationFrame=()=>0;'+js+'</script>'
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path='/usr/bin/chromium',args=['--enable-unsafe-swiftshader','--use-angle=swiftshader'])
 page=b.new_page(viewport=dict(width=667,height=375))
 page.on('pageerror',lambda e: print(e))
 page.route('http://localhost:8112/',lambda r:r.fulfill(content_type='text/html',body=html))
 page.goto('http://localhost:8112/')
 print(page.evaluate("""()=>{
 const $=id=>document.getElementById(id),click=id=>$(id).click()
 const check=(v,m)=>{if(!v)throw Error(m)}
 const ptr=(id,i,type='pointerdown')=>$(id).dispatchEvent(new PointerEvent(type,{bubbles:true,pointerId:i}))
 const frames=n=>{for(let i=0;i<n;i++)qa.advance()}
 const opt=(key,i)=>{let el=$('opt-'+key);el.selectedIndex=i;el.dispatchEvent(new Event('change'))}
 for(let i=0;i<8;i++){opt('id',i);check(qa.s.b.id===$('opt-id').value,'bike')}
 opt('id',1)
 qa.draw()
 const start=qa.mem()
 for(let n=0;n<30;n++){opt('top',n%2);qa.draw()}
 const end=qa.mem()
 check(end.geometries<=start.geometries+1&&end.textures<=start.textures+1,'leak')
 click('apply');check(JSON.parse(localStorage['city.options']).top===$('opt-top').value,'save')
 click('free')
 ptr('gas',1);frames(240);ptr('lt',2);frames(2)
 check(qa.input.gas&&qa.input.left,'multi');ptr('lt',2,'pointercancel');check(!qa.input.left&&qa.input.gas,'cancel')
 ptr('lift',3);frames(40);check(qa.s.pitch>0,'lift')
 ptr('gas',1,'lostpointercapture');check(!qa.input.gas,'lost')
 frames(150);ptr('gas',1);ptr('tricks',4);$('grid').children[5].click()
 ptr('tricks',5);$('grid').children[2].click();frames(100)
 check(qa.s.pose[5]===1&&qa.s.pose[2]===1,'combo')
 for(let i=0;i<30;i++)click('cam')
 check(qa.input.gas,'camera')
 click('sit');frames(120);check(qa.s.score>0,'score')
 click('pause');let z=qa.s.z;frames(100);check(qa.s.z===z&&!qa.input.gas,'pause')
 click('restart');check(!qa.s.v,'restart')
 click('pause');click('home');click('play');frames(20);check(qa.s.t>0,'replay')
 click('pause');click('home');click('timed');frames(7202);check(!$('stop').hidden&&$('resume').hidden,'timer')
 click('restart');ptr('gas',1);frames(240)
 const move=y=>$('gas').dispatchEvent(new PointerEvent('pointermove',{pointerId:1,clientY:y}))
 move(28);check(qa.input.throttle<.6&&qa.input.throttle>0,'analogue')
 move(-45);frames(36);check(qa.s.pitch>0,'flick')
 window.dispatchEvent(new Event('blur'));check(!qa.input.gas&&!$('stop').hidden,'blur')
 return {start,end}
 }"""))
 b.close()
