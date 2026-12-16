import * as T from './lib/three.js'

// Authored panel outlines in chassis coordinates, normalized to a 9.6 stud wheelbase.
const panels = [
  ["BumperFront","Car Paint",0.42,[[0,0.85,-8.09],[-0.88,0.76,-7.94],[-1.16,0.51,-7.76],[-0.91,-0.53,-7.94],[0,-0.61,-8.09]]],
  ["Grille","Graphite",0.15,[[-0.08,0.43,-8.15],[-1.04,0.32,-7.96],[-0.82,-0.41,-8.02],[-0.18,-0.5,-8.14]]],
  ["Grille","Titanium",0.09,[[-0.17,0.23,-8.18],[-0.93,0.16,-8.035],[-0.92,0.13,-8.035],[-0.17,0.2,-8.18]]],
  ["Grille","Titanium",0.09,[[-0.17,0.093,-8.18],[-0.898,0.023,-8.035],[-0.888,-0.007,-8.035],[-0.17,0.063,-8.18]]],
  ["Grille","Titanium",0.09,[[-0.17,-0.044,-8.18],[-0.866,-0.114,-8.035],[-0.856,-0.144,-8.035],[-0.17,-0.074,-8.18]]],
  ["Grille","Titanium",0.09,[[-0.17,-0.181,-8.18],[-0.834,-0.251,-8.035],[-0.824,-0.281,-8.035],[-0.17,-0.211,-8.18]]],
  ["Grille","Titanium",0.09,[[-0.17,-0.318,-8.18],[-0.802,-0.388,-8.035],[-0.792,-0.418,-8.035],[-0.17,-0.348,-8.18]]],
  ["LampFL","Graphite",0.36,[[-1.28,0.96,-7.36],[-2.99,1.16,-6.73],[-3.25,1.02,-6.53],[-3.08,0.59,-6.64],[-1.6,0.61,-7.26]]],
  ["LampFL","LED",0.07,[[-1.39,0.91,-7.4],[-3.04,1.102,-6.79],[-3.16,1.035,-6.68],[-1.57,0.83,-7.34]]],
  ["LampFL","LED",0.11,[[-2.42,0.85,-7.09],[-2.56,0.87,-7.04],[-2.445,0.66,-7.09],[-2.36,0.66,-7.12]]],
  ["LampFL","LED",0.11,[[-2.65,0.85,-7.005],[-2.79,0.87,-6.955],[-2.675,0.66,-7.005],[-2.59,0.66,-7.035]]],
  ["LampFL","LED",0.11,[[-2.88,0.85,-6.92],[-3.02,0.87,-6.87],[-2.905,0.66,-6.92],[-2.82,0.66,-6.95]]],
  ["BumperFront","Graphite",0.4,[[0,-0.57,-8.16],[-3.15,-0.59,-7.08],[-3.28,-0.73,-7.03],[0,-0.74,-8.18]]],
  ["LampRL","Graphite",0.38,[[0,1.6,8.05],[-2.97,1.49,7.45],[-3.17,1.11,7.26],[-2.85,0.95,7.48],[0,1.05,8.05]]],
  ["LampRL","Ruby",0.1,[[-0.46,1.5,8.04],[-2.94,1.42,7.56],[-2.83,1.34,7.58],[-0.58,1.4,8.02]]],
  ["LampRL","Ruby",0.13,[[-1.12,1.28,7.94],[-1.28,1.27,7.91],[-1.15,1.1,7.93],[-1.01,1.11,7.96]]],
  ["LampRL","Ruby",0.13,[[-1.4,1.28,7.886],[-1.56,1.27,7.856],[-1.43,1.1,7.876],[-1.29,1.11,7.906]]],
  ["LampRL","Ruby",0.13,[[-1.68,1.28,7.832],[-1.84,1.27,7.802],[-1.71,1.1,7.822],[-1.57,1.11,7.852]]],
  ["LampRL","Ruby",0.13,[[-1.96,1.28,7.778],[-2.12,1.27,7.748],[-1.99,1.1,7.768],[-1.85,1.11,7.798]]],
  ["LampRL","Ruby",0.13,[[-2.24,1.28,7.724],[-2.4,1.27,7.694],[-2.27,1.1,7.714],[-2.13,1.11,7.744]]],
  ["LampRL","Ruby",0.13,[[-2.52,1.28,7.67],[-2.68,1.27,7.64],[-2.55,1.1,7.66],[-2.41,1.11,7.69]]],
  ["BumperFront","Car Paint",0.42,[[0,0.85,-8.09],[0.88,0.76,-7.94],[1.16,0.51,-7.76],[0.91,-0.53,-7.94],[0,-0.61,-8.09]]],
  ["Grille","Graphite",0.15,[[0.08,0.43,-8.15],[1.04,0.32,-7.96],[0.82,-0.41,-8.02],[0.18,-0.5,-8.14]]],
  ["Grille","Titanium",0.09,[[0.17,0.23,-8.18],[0.93,0.16,-8.035],[0.92,0.13,-8.035],[0.17,0.2,-8.18]]],
  ["Grille","Titanium",0.09,[[0.17,0.093,-8.18],[0.898,0.023,-8.035],[0.888,-0.007,-8.035],[0.17,0.063,-8.18]]],
  ["Grille","Titanium",0.09,[[0.17,-0.044,-8.18],[0.866,-0.114,-8.035],[0.856,-0.144,-8.035],[0.17,-0.074,-8.18]]],
  ["Grille","Titanium",0.09,[[0.17,-0.181,-8.18],[0.834,-0.251,-8.035],[0.824,-0.281,-8.035],[0.17,-0.211,-8.18]]],
  ["Grille","Titanium",0.09,[[0.17,-0.318,-8.18],[0.802,-0.388,-8.035],[0.792,-0.418,-8.035],[0.17,-0.348,-8.18]]],
  ["LampFR","Graphite",0.36,[[1.28,0.96,-7.36],[2.99,1.16,-6.73],[3.25,1.02,-6.53],[3.08,0.59,-6.64],[1.6,0.61,-7.26]]],
  ["LampFR","LED",0.07,[[1.39,0.91,-7.4],[3.04,1.102,-6.79],[3.16,1.035,-6.68],[1.57,0.83,-7.34]]],
  ["LampFR","LED",0.11,[[2.42,0.85,-7.09],[2.56,0.87,-7.04],[2.445,0.66,-7.09],[2.36,0.66,-7.12]]],
  ["LampFR","LED",0.11,[[2.65,0.85,-7.005],[2.79,0.87,-6.955],[2.675,0.66,-7.005],[2.59,0.66,-7.035]]],
  ["LampFR","LED",0.11,[[2.88,0.85,-6.92],[3.02,0.87,-6.87],[2.905,0.66,-6.92],[2.82,0.66,-6.95]]],
  ["BumperFront","Graphite",0.4,[[0,-0.57,-8.16],[3.15,-0.59,-7.08],[3.28,-0.73,-7.03],[0,-0.74,-8.18]]],
  ["LampRR","Graphite",0.38,[[0,1.6,8.05],[2.97,1.49,7.45],[3.17,1.11,7.26],[2.85,0.95,7.48],[0,1.05,8.05]]],
  ["LampRR","Ruby",0.1,[[0.46,1.5,8.04],[2.94,1.42,7.56],[2.83,1.34,7.58],[0.58,1.4,8.02]]],
  ["LampRR","Ruby",0.13,[[1.12,1.28,7.94],[1.28,1.27,7.91],[1.15,1.1,7.93],[1.01,1.11,7.96]]],
  ["LampRR","Ruby",0.13,[[1.4,1.28,7.886],[1.56,1.27,7.856],[1.43,1.1,7.876],[1.29,1.11,7.906]]],
  ["LampRR","Ruby",0.13,[[1.68,1.28,7.832],[1.84,1.27,7.802],[1.71,1.1,7.822],[1.57,1.11,7.852]]],
  ["LampRR","Ruby",0.13,[[1.96,1.28,7.778],[2.12,1.27,7.748],[1.99,1.1,7.768],[1.85,1.11,7.798]]],
  ["LampRR","Ruby",0.13,[[2.24,1.28,7.724],[2.4,1.27,7.694],[2.27,1.1,7.714],[2.13,1.11,7.744]]],
  ["LampRR","Ruby",0.13,[[2.52,1.28,7.67],[2.68,1.27,7.64],[2.55,1.1,7.66],[2.41,1.11,7.69]]],
  ["Body","Titanium",0.06,[[-0.23,1.42,8.11],[0.23,1.42,8.11],[0.16,1.22,8.11],[-0.16,1.22,8.11]]]
]
const remove = new Set(['Bugatti-logo-2560x1440','CSR2_Badge','BADGE2','buglogo','rearbadeq','RedTail','csr2tailghts','HEADLIGHTCOLR','CSR2_Light','EXT_PLATE.001'])
const paint = new Set(['CSR2_CarPaint','paint2','DOORPAINT','MIRRIRPIAMT','WINGAOAA'])
const trim = new Set(['frontbagde','clogo','rimcneter','CENTERLET','chromeloh'])
export function compatible(check){
  const names = new Set(check.live.flatMap(row => [row.o.material].flat().map(m => m?.name)))
  return ['CSR2_CarPaint','bug_chiron_rim','frontbagde','RedTail','WINGAOAA'].every(name => names.has(name))
}
function panelGeometry(points,depth,scale){
  const vertices = points.flat()
  for(const [x,y,z] of points)vertices.push(x,y,z-Math.sign(z)*depth)
  const count = points.length
  const faces = []
  for(let i=1;i<count-1;i++)faces.push(0,i,i+1,count,count+i+1,count+i)
  for(let i=0;i<count;i++){
    const next=(i+1)%count
    faces.push(i,next,next+count,i,next+count,i+count)
  }
  const geometry = new T.BufferGeometry()
  geometry.setAttribute('position',new T.Float32BufferAttribute(vertices,3))
  geometry.setIndex(faces)
  geometry.scale(scale,scale,scale)
  const flat=geometry.toNonIndexed()
  geometry.dispose()
  flat.computeVertexNormals()
  return flat
}
export function buildPilot(car,wheelbase){
  const make=(color,metalness,roughness,emissive=0)=>new T.MeshStandardMaterial({
    color,metalness,roughness,emissive,side:T.DoubleSide
  })
  const finishes={
    'Car Paint':make(0x359098,.68,.21),
    Graphite:make(0x171f25,.38,.28),
    Titanium:make(0x6f767c,.8,.28),
    LED:make(0xf4ffff,0,.2,0xbdefff),
    Ruby:make(0xc91814,0,.2,0xfa1209)
  }
  for(const [name,material] of Object.entries(finishes))material.name=name
  finishes['Car Paint'].userData.paint=true
  for(const mesh of [...car.children]){
    const name=mesh.material.name
    if(remove.has(name)||name==='HEADLIGHTGLASS'&&mesh.position.z < -wheelbase*.55){
      car.remove(mesh)
      mesh.geometry.dispose()
      continue
    }
    if(paint.has(name))mesh.material=finishes['Car Paint']
    else if(trim.has(name))mesh.material=finishes.Graphite
    else continue
    mesh.userData.preview=true
  }
  const counts={}
  for(const [role,finish,depth,points] of panels){
    const mesh=new T.Mesh(panelGeometry(points,depth,wheelbase/9.6),finishes[finish])
    counts[role]=(counts[role]||700)+1
    mesh.name=role+'_'+counts[role]
    mesh.userData.preview=true
    mesh.geometry.computeBoundingBox()
    mesh.geometry.boundingBox.getCenter(mesh.position)
    mesh.geometry.translate(-mesh.position.x,-mesh.position.y,-mesh.position.z)
    car.add(mesh)
  }
  return car
}
