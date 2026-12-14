export const bikes=[
['mini','Mini 85',66,58,1.04,.245,.26,.70,4.4,6.8,.87,94],
['pit125','Pit 125',88,72,1.18,.27,.29,.78,5,7.3,.96,77],
['pit140','Pit 140',99,76,1.21,.28,.30,.81,5.6,7.7,.98,73],
['pit160','Pit 160',108,74,1.23,.29,.31,.83,6.1,8,1,80],
['pit190','Pit 190 R',118,85,1.27,.30,.32,.86,6.7,8.4,1.04,62],
['light','Sur-Ron Light Bee X',76,56,1.25,.285,.30,.82,6.4,7.4,.94,340,true],
['ultra','Sur-Ron Ultra Bee',94,87,1.38,.32,.34,.90,7.1,8.3,1.02,290,true],
['sm','Supermoto 450',145,112,1.47,.31,.31,.91,7.8,9,1.14,53]
].map(([id,name,max,m,l,r,f,h,a,brake,grip,hz,ev=false])=>({id,name,max,m,l,r,f,h,a,brake,grip,hz,ev,I:(m+75)*l*l/5,weight:ev?.46:.49+(l-1.2)*.08,k:14500+m*70,d:940+m*6,drag:.31+h*.09}))
export const names=['Сесть','Вили','Одна левая','Одна правая','Без рук','Стойка','На колене','Шпагат','Кан-кан ←','Кан-кан →','Ноги вперёд','Супермен']
export const dt=1/120
export function fresh(b,park=0){
return {b,park,x:park===1?10:0,z:0,y:0,vy:0,v:0,dir:0,lean:0,steer:0,air:false,pitch:0,w:0,slope:0,t:0,gas:0,pressure:0,battery:100,front:0,rear:0,spin:0,omega:0,fork:0,shock:0,df:0,ds:0,arm:0,leg:0,pose:names.map(()=>0),wheelie:0,score:0,bank:0,fall:0,used:{},combo:'',hold:0,dist:0,jumps:0}
}
export function reason(s,n){
if(s.fall)return 'Восстановление'
if(n&&s.v<2)return 'Сначала разгонись'
if(n===1&&(s.air||s.pitch||s.w))return 'Нужны два колеса на дороге'
if(n===11&&(!s.air||s.vy< -3))return 'Только в прыжке'
return ''
}
export function choose(s,n){
if(reason(s,n))return false
if(n===1)s.w=2.1+.2/s.b.l
else if(!n)s.arm=s.leg=0
else if(n<=4){s.arm=n;if(s.leg===11||n===4&&s.leg)s.leg=0}
else {s.leg=n;if(n===11||s.arm===4)s.arm=0}
return true
}
export function obstacles(park){
let list=[[0,-40,112,.15],[0,2100,112,.15],[-56,1030,.15,2140],[56,1030,.15,2140]]
if(park!==2)for(let z=9;z<2050;z+=36)list.push([-9,z,2,3],[21,z,2,3],[-25,z+6,3,12])
return list
}
const maps=[0,1,2].map(obstacles)
// Segment versus expanded horizontal rectangles
export function sweep(park,x,z,X,Z,r){
let limit=1
for(let [cx,cz,w,d] of maps[park]){
let a=w/2+r,b=d/2+r
if(Math.abs(cz-z)>b+Math.abs(Z-z)||Math.abs(cx-x)>a+Math.abs(X-x))continue
let dx=X-x||1e-12,dz=Z-z||1e-12
let p=(cx-a-x)/dx,q=(cx+a-x)/dx,u=(cz-b-z)/dz,v=(cz+b-z)/dz
let near=Math.max(0,Math.min(p,q),Math.min(u,v))
if(near<=Math.min(Math.max(p,q),Math.max(u,v)))limit=Math.min(limit,near)
}
return limit
}
export function ground(x,z,park){
let u=(z+100)%100
return park!==2&&Math.abs(x-10)<=3&&u>=35&&u<45?(u-35)*.32:0
}
function spring(s,key,vel,load,k,d,m){
let a=s[key],v=s[vel]
s[vel]+=dt*(load-k*a*(1+35*a*a)-d*v*(v<0?1.18:1))/m
s[key]=Math.max(0,Math.min(.095,a+dt*s[vel]))
}
export function step(s,i={}){
let {b,park}=s
if(!Number.isFinite(s.x+s.z+s.v+s.y+s.dir+s.pitch+s.w+s.vy+s.lean+s.fork+s.shock))Object.assign(s,fresh(b,park))
s.t+=dt
if(s.fall){if((s.fall-=dt)<=0)Object.assign(s,fresh(b,park),{t:s.t,score:s.score,dist:s.dist,wheelie:s.wheelie,jumps:s.jumps,used:s.used,battery:s.battery});return}
if(s.v<1||s.leg===11&&(!s.air||s.vy< -4))choose(s,0)
const p=s.pose
let releasing=p.some((a,n)=>a>.03&&n!==s.arm&&n!==s.leg)
for(let n=2;n<p.length;n++){
if(n===s.arm||n===s.leg){if(!releasing)p[n]=Math.min(1,p[n]+dt*3.8)}
else p[n]=Math.max(0,p[n]-dt*5)
}
const m=b.m+75,cm=(b.m*b.weight+75*(.48-.22*p[11]-.07*p[6]+.09*p[10]))/m
let height=(b.m*.44+75*(b.h+.19+.22*p[5]))/m
let grip=b.grip*(park!==2&&s.x>28?.59:1)
s.gas+=((i.gas&&!i.brake?1:0)-s.gas)*dt*(b.ev?18:8)
s.pressure+=((i.brake?1:0)-s.pressure)*dt*18
let top=b.max/3.6,k=s.v/top,c=b.drag/m,drag=c*s.v*s.v*(1+.22*p[4]+.16*p[5]+.1*p[7]+.05*(p[2]+p[3]))
let drive=(b.a*(1-k*k)+.21+c*s.v*s.v)*s.gas*(b.ev?Math.min(1,s.battery/10):1)
let regen=b.ev&&!i.gas&&!s.air?Math.min(.8,s.v*.2,(100-s.battery)*2):0
let accel=s.air?0:Math.min(grip*8,i.brake?0:drive)-.21-drag-regen-b.brake*s.pressure*grip-9.81*Math.sin(s.slope)
s.battery=Math.max(0,Math.min(100,s.battery+dt*s.v*(regen*.004-s.gas*.009)))
s.v=Math.max(0,s.v+accel*dt)
s.steer+=((Number(!!i.right)-Number(!!i.left))*(1-p[4])-s.steer)*dt*9/(1+s.v*.027)
let yaw=s.steer*Math.min(s.v*.42/b.l,12*grip/(s.v+4))*(s.pitch?.62:1)
if(!s.air)s.dir+=yaw*dt
s.lean+=(Math.atan(yaw*s.v/9.81)*.78+.07*(p[8]-p[9]+p[2]-p[3])-s.lean)*dt*7
let sn=Math.sin(s.dir),cs=Math.cos(s.dir),ds=s.v*dt*Math.cos(s.slope),X=s.x+sn*ds,Z=s.z+cs*ds
function crash(){s.fall=1.2;s.v=s.bank=s.w=s.gas=0}
for(let offset of [0,b.l*.5,b.l]){
let a=offset*sn,d=offset*cs
if(sweep(park,s.x+a,s.z+d,X+a,Z+d,.34)<1){crash();return}
}
let floor=ground(X,Z,park),front=ground(X+sn*b.l,Z+cs*b.l,park)
if(floor>s.y+.13||!s.air&&front-floor>.55){crash();return}
s.x=X;s.z=Z;s.dist+=ds
if(s.air){
s.vy-=9.81*dt;s.y+=s.vy*dt;s.slope+=(Math.atan2(s.vy,s.v||.01)*.5-s.slope)*dt*5
if(s.y<=floor){s.air=false;s.jumps++;s.ds=s.df=-s.vy*.24;if(s.vy< -14||p[11]>.6)crash();s.vy=0;s.y=floor;s.slope=0}
}else if(floor<s.y-.1){
s.air=true;s.vy=s.v*Math.sin(s.slope);s.v*=Math.cos(s.slope)
}else{
s.y=floor
s.slope=Math.atan2(front<floor?floor-ground(X-sn*.1,Z-cs*.1,park):front-floor,front<floor?.1:b.l)
}
if(s.w||s.pitch){
let torque=2.65*s.gas-2.24-5*s.pressure+.74*s.pitch+s.slope+(0.49-cm)*3
s.w+=dt*(torque*43/b.I-3.5*s.w)
s.pitch+=s.w*dt
if(s.pitch>1.17){crash();return}
if(s.pitch<=0||s.v<.7){s.df=Math.abs(s.w)*.32;s.pitch=s.w=0}
if(!s.air&&s.pitch>.1)s.wheelie+=ds
}
let load=s.pitch?0:Math.max(0,Math.min(1,cm-accel*height/(9.81*b.l)))
spring(s,'fork','df',s.air?0:m*9.81*load,b.k,b.d,m*.45)
spring(s,'shock','ds',s.air?0:m*9.81*(1-load),b.k*1.22,b.d*1.1,m*.55)
s.spin=s.air?s.spin*.999:s.v/b.r
s.omega=s.air||s.pitch?s.omega*.999:s.v/b.f
s.rear+=dt*s.spin;s.front+=dt*s.omega
let key=[s.pitch>.1?1:0,s.arm,s.leg].filter(Boolean).join('+')
if(key!==s.combo){s.hold=0;s.combo=key}
if(key&&s.v>2&&!s.fall){
if((s.hold+=dt)>.35){
if(!s.counted){s.used[key]=(s.used[key]||0)+1;s.counted=key}
s.bank+=(dt*18+ds)*key.split('+').length/Math.sqrt(s.used[key]||1)
}
}else if(!s.air&&!s.fall){s.score+=Math.round(s.bank*1.2);s.bank=0;s.counted=''}
}
export function clock(){
let acc=0
return (t,fn)=>{acc+=Math.min(.1,t);while(acc>=dt){fn();acc-=dt}return acc/dt}
}
export const speed=s=>Math.round(s.v*3.6)
