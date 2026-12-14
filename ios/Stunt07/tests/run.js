import {bikes,fresh,choose,step,clock,speed,ground} from '../game/ride.js'
import assert from 'node:assert/strict'
const gas={gas:true}
function run(s,n,i){for(let j=0;j<n;j++)step(s,i)}
console.log('model | km/h | 40 s | 60 s | stop m | 2s coast km/h')
for(let b of bikes){
let results=[]
for(let fps of [30,60,120]){
let s=fresh(b,2),tick=clock(),a,c,start
for(let n=0;n<40*fps;n++){
if(n===35*fps)start=s.z
tick(1/fps,()=>{step(s,gas);if(s.v>=40/3.6)a??=s.t;if(s.v>=60/3.6)c??=s.t})
}
let v=(s.z-start)*3.6/5
assert(Math.abs(v-b.max)<2&&Math.abs(speed(s)-v)<=1&&a<c)
results.push(s.z)
let co=fresh(b,2);co.v=s.v;run(co,240);assert(co.v<s.v&&co.v>0)
let z=s.z;run(s,1200,{brake:true,gas:true});assert(!s.v&&!s.fall)
if(fps===60)console.log(b.name,[v,a,c,s.z-z,co.v*3.6].map(x=>x.toFixed(2)).join(' | '))
}
assert(results.every(x=>x===results[0]))
}
let s=fresh(bikes[1])
assert(!choose(s,1))
run(s,240,gas);assert(choose(s,1));let w=s.w;assert(!choose(s,1)&&w===s.w)
run(s,45,gas);let off=structuredClone(s),br=structuredClone(s)
run(off,60);run(br,60,{brake:true});run(s,60,gas)
assert(s.pitch>off.pitch&&off.pitch>br.pitch)
run(off,180);assert(!off.pitch)
while(!s.fall&&s.t<10)step(s,gas)
assert(s.fall);run(s,150);assert(!s.fall&&!s.pitch&&!s.v)
s.v=NaN;step(s);assert(Number.isFinite(s.z+s.v))
s=fresh(bikes[7]);s.v=145/3.6;s.z=2098;run(s,5,gas);assert(s.fall)
s=fresh(bikes[1],1)
while(!s.air&&s.t<8){step(s,gas);if(s.z>36&&s.z<43)assert(s.y===ground(s.x,s.z,1)&&s.slope>0)}
assert(s.air&&!choose(s,1)&&choose(s,11));run(s,240,gas);assert(s.jumps)
for(let n=0;n<1000;n++){choose(s,2+n%9);run(s,6,gas);assert(Number.isFinite(s.v+s.pitch+s.x+s.y))}
