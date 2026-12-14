let ctx,gain,motor
export function unlock(){
if(!ctx){
ctx=new AudioContext()
gain=ctx.createGain();gain.gain.value=0;gain.connect(ctx.destination)
motor=ctx.createOscillator();motor.connect(gain);motor.start()
}
ctx.resume()
}
export function audio(s){
if(!ctx)return
gain.gain.setTargetAtTime(s?(.012+.026*s.gas):0,ctx.currentTime,.04)
if(!s)return
let rpm=s.v*3.6/s.b.max
motor.type=s.b.ev?'sine':'sawtooth'
motor.frequency.setTargetAtTime(s.b.hz*(s.b.ev?.24+rpm*2:.7+rpm*1.6+(rpm*5%1)*.52),ctx.currentTime,.035)
}
