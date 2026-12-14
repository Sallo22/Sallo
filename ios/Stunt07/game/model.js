import * as T from 'three'
import {V,group,paint,mesh,bar,box,oval,align,label} from './world.js'
import {speed} from './ride.js'
export function model(scene,b,o){
const root=group(scene),frame=group(root),{l,h,r,f,ev}=b
let black=0x141519,rubber=0x1e1e21,white=0xf5f3ed,red=0xe42513,alloy=new T.MeshStandardMaterial({color:0xbac0c2,roughness:.36,metalness:.48})
let {top,pants,gloves,helmet,rims,shoes,body}=o
let wheels=[r,f].map((radius,j)=>{
let a=group(root,0,radius,-l*j),t=b.id==='sm'?.078:.058
function hoop(c,R,tube){mesh(a,new T.TorusGeometry(R,tube,10,52),c).rotation.y=Math.PI/2}
hoop(rubber,radius-t,t);hoop(rims,radius-2*t,.018);hoop(alloy,.096,.011)
bar(a,alloy,.038,[-.115,0,0],[.115,0,0])
for(let i=0;i<32;i++){
let theta=i*Math.PI/16,u=Math.sin(theta),v=Math.cos(theta)
bar(a,alloy,.003,[.025*(i%2?1:-1),0,0],[0,u*(radius-2*t),v*(radius-2*t)])
if(b.id!=='sm')box(a,black,(i%2?1:-1)*.012,u*(radius-.009),v*(radius-.009),.104,.026,.037).rotation.x=-theta
}
bar(a,alloy,.085,[.058,0,0],[.064,0,0])
if(!j)bar(a,0x53504a,.107,[-.081,0,0],[-.074,0,0])
return a})
for(let side of [-1,1]){
let x=side*.095
bar(frame,alloy,.032,[x,r,0],[x,.44,-.61])
bar(frame,body,b.id==='pit190'?.039:.024,[x,.4,-.54],[x,h,-l+.16])
bar(frame,black,.026,[x,.4,-.54],[x,h,.04])
bar(frame,alloy,.024,[x,f,-l],[x,h+.19,-l+.21])
bar(frame,0x413d38,.033,[x,.58,-l+.1],[x,h+.18,-l+.21])
bar(frame,black,.018,[0,.34,-.53],[side*.21,.34,-.53])
}
for(let y of [-.095,.095])bar(frame,0x706443,.011,[-.083,r+y,0],[-.083,.435+y*.5,-.59])
box(frame,red,.08,r+.09,-.05,.05,.083,.061,.012)
for(let i=0;i<8;i++)mesh(frame,new T.TorusGeometry(.053,.011,7,14),red,0,.45+i*.034,-.34+i*.015).rotation.x=1.57
if(ev){
box(frame,0x30373b,0,h-.19,-l*.56,.23,b.id==='light'?.37:.46,.31,.05).rotation.x=-.32
bar(frame,black,.13,[-.135,.425,-.54],[.135,.425,-.54])
}else{
bar(frame,alloy,.142,[-.14,.456,-.61],[.14,.456,-.61])
for(let y=.46;y<h-.06;y+=.03)box(frame,0x45464a,0,y,-.77,.254,.02,.17)
bar(frame,alloy,.071,[.15,h-.15,-.39],[.15,h-.043,.19])
bar(frame,black,.047,[.15,h-.043,.19],[.15,h-.039,.204])
}
box(frame,body,0,h-.02,-.31,ev?.18:.228,.104,ev?.86:1.04,.048).rotation.x=.109
box(frame,black,0,h+.033,-.44,.207,.097,.72,.041)
box(frame,body,0,h-.03,-l+.36,.288,.29,.41,.068).rotation.x=-.32
box(frame,body,0,h-.174,-l,.156,.044,.58,.021)
box(frame,black,0,h-.06,.172,.181,.1,.036,.012)
label(frame,o.number,0,h-.06,.193,.31,.106)
const bars=group(frame,0,h+.245,-l+.235)
let dash=paint(512,192,()=>{}),last=''
let screen=group(bars,0,.08,-.097);screen.rotation.x=-.65
box(screen,black,0,0,0,.246,.109,.04,.018)
mesh(screen,new T.PlaneGeometry(.225,.089),new T.MeshBasicMaterial({map:dash}),0,0,.021)
bar(bars,alloy,.012,[-.26,.068,0],[.26,.068,0])
bar(bars,black,.046,[-.137,.068,0],[.137,.068,0])
for(let side of [-1,1]){
const x=a=>side*a
bar(bars,alloy,.018,[0,-.045,0],[x(.145),-.045,0])
bar(bars,alloy,.018,[x(.145),-.045,0],[x(.249),.068,0])
bar(bars,black,.022,[x(.24),.068,0],[x(.43),.068,0])
for(let t of [.128,.263,.422])bar(bars,red,t<.2?.047:.027,[x(t),.068,0],[x(t+.006),.068,0])
box(bars,black,x(.086),-.038,0,.048,.077,.066,.01)
oval(bars,alloy,x(.086),.003,0,.011,.008,.011)
bar(bars,alloy,.008,[x(.235),.072,0],[x(.415),.075,-.084])
mesh(bars,new T.TubeGeometry(new T.CatmullRomCurve3([V(x(.25),.068,0),V(x(.17),.162,-.06),V(x(.05),.13,-.17),V(0,-.2,-.18)]),24,.004,6),black)
}
const trunk=group(frame),size=o.rider?1.06:1
trunk.scale.setScalar(size)
oval(trunk,pants,0,.016,0,.188,.139,.174)
let torso=mesh(trunk,new T.LatheGeometry([[.16,.015],[.198,.055],[.198,.077],[.208,.09],[.202,.12],[.222,.208],[.232,.376],[.243,.465],[.207,.522],[.12,.555],[0,.57]].map(a=>new T.Vector2(...a)),36),top)
torso.scale.z=.72
label(trunk,'Palm Angels',0,.323,.171,.395,.116, '#ffffff','bold 83px Georgia')
oval(trunk,top,0,.477,.108,.188,.102,.107)
let hood=mesh(trunk,new T.TorusGeometry(.155,.045,12,30),top,0,.491,.066);hood.rotation.x=1.18
let head=group(trunk,0,.686,-.047)
oval(head,black,0,-.02,0,.15,.166,.18)
oval(head,helmet,0,.03,.004,.161,.155,.19)
box(head,helmet,0,-.084,-.085,.296,.11,.286,.05)
box(head,black,0,.002,-.133,.319,.092,.146,.043)
box(head,helmet,0,.083,-.142,.337,.025,.27,.012).rotation.x=-.1
for(let y of [-.046,-.024])oval(head,y<-.04?red:black,0,y,.024,.153,.015,.165)
for(let j of [-1,1])box(head,black,j*.069,.079,.157,.046,.026,.025,.009).rotation.x=.45
function limb(c,r1,r2,stripes){
let node=group(frame)
let cloth=mesh(node,new T.LatheGeometry([[0,-.56],[r1*.84,-.51],[r1,-.38],[r1*.96,-.1],[r1,.055],[r1*.95,.105],[r1,.155],[r2,.46],[r2*.87,.53],[0,.57]].map(a=>new T.Vector2(...a)),24),c)
let lines=Array.from({length:stripes},()=>bar(node,white,.009,[0,0,0],[0,1,0]))
return (a,b,side)=>{
align(node,a,b)
let axis=b.clone().sub(a).normalize(),outside=V(side,.6,1)
outside.addScaledVector(axis,-outside.dot(axis)).normalize()
let across=V().crossVectors(axis,outside)
let inv=node.quaternion.clone().invert()
lines.forEach((line,i)=>{
let normal=outside.clone().multiplyScalar(.982).addScaledVector(across,stripes===1?0:(i-.5)*.49).applyQuaternion(inv)
let pos=(r,y)=>V(normal.x*r,y,normal.z*r)
align(line,pos(r1,-.5),pos(r2,.5))
})
}
}
let limbs=[-1,1].map(side=>{
let upper=limb(top,.09,.078,2),lower=limb(top,.081,.055,2),thigh=limb(pants,.099,.083,1),shin=limb(pants,.084,.057,1)
let hand=group(frame),shoe=group(frame)
oval(hand,gloves,0,.024,.018,.062,.032,.054)
let fingers=[]
for(let j=0;j<4;j++){
let x=(j-1.5)*.026
let finger=group(hand,x,.034,-.006);fingers.push(finger)
oval(finger,gloves,0,-.014,-.023,.014,.026,.017)
oval(finger,gloves,0,-.043,-.021,.013,.024,.015)
}
oval(hand,gloves,-side*.042,-.015,.026,.021,.017,.041)
box(hand,white,0,.055,.021,.058,.004,.015)
box(shoe,shoes,0,.05,-.05,.131,.126,.248,.053)
box(shoe,white,0,0,-.05,.137,.037,.253,.018)
return (s,p,hip)=>{
let shoulder=trunk.localToWorld(V(side*.208,.45,0));frame.worldToLocal(shoulder)
let target=frame.worldToLocal(bars.localToWorld(V(side*.35,.068,0)))
let free=p[4]+p[side===1?2:3]
target.lerp(shoulder.clone().add(V(side*.63,.14+free*.06,0)),free)
let elbow=shoulder.clone().lerp(target,.5).add(V(side*.18,-.116,.13).multiplyScalar(1-free*.85))
upper(shoulder,elbow,side);lower(elbow,target,side)
hand.position.copy(target);hand.rotation.set(side>0?-s.gas*.43:0,bars.rotation.y,side*free*1.25)
fingers.forEach((f,i)=>f.rotation.x=i<2?s.pressure*.88:0)
let start=hip.clone().add(V(side*.111,0,0)),foot=V(side*.175,.369,-.53),knee=V(side*.202,h-.16,-.805)
let kneel=side===1?p[6]:0
knee.y+=kneel*.29+p[5]*.078
foot.lerp(V(.105,h+.19,.063),kneel)
knee.lerp(V(.075,h+.153,-.406),kneel)
let can=p[9]-p[8],stretch=p[7]+Math.abs(can)+p[10]+p[11]
if(stretch){
let end=V((side*.894*p[7]+can*.81+side*.176*(p[10]+p[11]))/stretch,hip.y-.04+(p[11]*.21-p[10]*.16)/stretch,hip.z+(.825*p[11]-.84*p[10]-.19*Math.abs(can))/stretch)
foot.lerp(end,stretch);knee.lerp(start.clone().lerp(end,.51).add(V(0,.067,0)),stretch)
}
thigh(start,knee,side);shin(knee,foot,side);shoe.position.copy(foot);shoe.rotation.x=p[11]*1.3+p[10]*.65
}
})
let contact=mesh(scene,new T.PlaneGeometry(.84,2.4),new T.MeshBasicMaterial({transparent:true,depthWrite:false,map:paint(128,128,g=>{let a=g.createRadialGradient(64,64,2,64,64,64);a.addColorStop(0,'#000d');a.addColorStop(1,'#0000');g.fillStyle=a;g.fillRect(0,0,128,128)})}))
contact.rotation.order='YXZ';contact.rotation.x=-Math.PI/2;contact.castShadow=false
return {root,contact,head,bars,update(s,eye){
let p=s.pose
root.position.set(s.x,s.y+r,-s.z);root.rotation.set(s.pitch+s.slope,-s.dir,-s.lean-(s.fall?1.32:0),'YXZ')
frame.position.y=-r-s.shock+.032;frame.rotation.x=(s.shock-s.fork)/l
wheels[0].position.y=0;wheels[1].position.y=f-r
wheels[0].rotation.x=-s.rear;wheels[1].rotation.set(-s.front,-s.steer*.27,0,'YXZ')
bars.rotation.y=-s.steer*.27
trunk.visible=!eye
let hip=V(.07*(p[9]-p[8]),h+.167+.216*p[5]+.135*p[6]+.156*p[11],-.407+.072*s.pitch+.384*p[11]-.082*p[5])
trunk.position.copy(hip);trunk.rotation.x=-.215-.12*s.pressure-1.1*p[11]+s.pitch*.28
head.rotation.x=.18-s.pitch*.42
limbs.forEach(fn=>fn(s,p,hip))
contact.visible=!s.air&&!s.slope;contact.position.set(s.x+.42*Math.sin(s.dir),.008,-s.z-.42*Math.cos(s.dir));contact.rotation.y=-s.dir
let km=speed(s),ratio=km/b.max,gear=Math.min(5,1+Math.floor(ratio*5)),str=ev?'S  '+Math.round(s.battery)+'%':'G '+gear
if(last!==km+str){
last=km+str
let g=dash.image.getContext('2d');g.fillStyle='#131b21';g.fillRect(0,0,512,192);g.fillStyle='#efffff';g.font='italic 900 133px Arial';g.fillText(km,22,157);g.font='bold 52px Arial';g.fillText(str,268,114,225);g.font='32px Arial';g.fillText('KM/H',272,158);g.fillStyle='#ff5a20';g.fillRect(14,12,484*(ev?ratio:.18+.81*(5*ratio-gear+1)),18);dash.needsUpdate=true
}
}}
}
