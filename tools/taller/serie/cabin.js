import * as T from './lib/three.js'
import {profiles,wheelbase} from './adapt.js?v=studio185'

export function anchors(check,index,[x,y,z,eye],place=0){
 const bounds=r=>r.o.geometry.boundingBox.clone().applyMatrix4(check.transform.clone().multiply(r.o.matrixWorld))
 const wheel=bounds(check.groups.Steering[0]).getCenter(new T.Vector3())
 const base=wheelbase(index),radius=bounds(check.groups.FL[0]).getSize(new T.Vector3()).y/2
 const seat=new T.Vector3(wheel.x+x,-radius+.1*base+y,wheel.z+.24*base+z)
 if(place%2)seat.x*=-1
 if(place>1)seat.z+=3.24
 const roof=Math.max(...check.live.map(r=>bounds(r).max.y))-seat.y
 const grip=wheel.clone().sub(seat)
 const ceiling=Math.max(1.05,roof-.68)
 const height=T.MathUtils.clamp(Math.min(ceiling,Math.max(grip.y+.92,roof-1.05))+eye,1.05,ceiling)
 return {seat,grip,roof,floor:-radius-seat.y+.28,eye:new T.Vector3(0,height,T.MathUtils.clamp(grip.z*.25,-.68,-.22))}
}
export function cameraAt(api,pose){
 const inv=api.check.transform.clone().invert()
 const at=pose.eye.clone().add(pose.seat)
 api.camera.position.copy(at).applyMatrix4(inv)
 api.orbit.target.copy(at).add(new T.Vector3(0,-.12,-2)).applyMatrix4(inv)
 api.orbit.update();api.render()
}

export function fitSeat(check,index){
 const pose=anchors(check,index,[0,0,0,0])
 // Preserve at least .24 studs above the estimated footwell.
 const drop=Math.max(0,Math.min(.6,-pose.floor-.24,3.38-pose.roof))
 return [0,-Math.floor(drop*100+.0001)/100,0,0]
}
