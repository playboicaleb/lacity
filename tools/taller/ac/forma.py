"""Misma transformación que serie/forma.js. Frente -Y, altura Z."""
def apply_shape(pieces, base, v):
    if not isinstance(v, list) or len(v) != 16 or not all(type(x) is int and abs(x) <= 100 for x in v) or max(map(abs, v)) < 1:
        raise ValueError("Diseño LaCity no válido")
    for piece in pieces:
        if piece["role"] in ("FL","FR","RL","RR","Brake","Steering","Engine","Interior"):
            continue
        for vertex in piece.data.vertices:
            p = vertex.co
            x, z, y = -p.x/base, p.y/base, p.z/base
            t = min(1, (abs(z)-.52)/.25)
            if t <= 0:
                continue
            s, i = (-1, 0) if z < 0 else (1, 8)
            a = base*.00023*t*t*(3-2*t)
            u, h = min(1, abs(x)/.36), max(-1, min(1, (y-.08)*6))
            ridge, edge = 4*u*(1-u), u*u
            p.x -= a*(x/.36)*(v[i]+v[i+1]*h)
            p.z += a*(v[i+2]*edge+v[i+3]*ridge+v[i+4]*(1-edge))
            p.y += s*a*(v[i+5]*(1-edge)+v[i+6]*edge+v[i+7]*h)
        piece.data.update()


def add_details(pieces, base, lines):
    """Trazos originales ajustados por el visor, en diezmilésimas de batalla."""
    import bpy
    from mathutils import Vector
    from math import pi, cos, sin

    colors = dict(LampFL=0xe0faff, LampFR=0xe0faff, LampRL=0xee2330, LampRR=0xee2330,
                  Grille=0x42494d, BumperFront=0x212427, BumperRear=0x212427,
                  Interior=0x96b6b7, Engine=0x58626a)
    if not isinstance(lines, list) or len(lines) > 16:
        raise ValueError("Demasiados detalles")
    for role, radius, points in lines:
        if role not in colors or type(radius) is not int or not 12 <= radius <= 45:
            raise ValueError("Detalle no válido")
        if not isinstance(points, list) or not 5 <= len(points) <= 21:
            raise ValueError("Longitud de detalle no válida")
        centers = []
        for p in points:
            if not isinstance(p, list) or len(p) != 3 or not all(type(n) is int and abs(n) <= 16000 for n in p):
                raise ValueError("Punto de detalle inválido")
            c = Vector((-p[0], p[2], p[1])) * (base / 10000)
            if centers and not 0 < (c - centers[-1]).length <= base * .066:
                raise ValueError("Detalle discontinuo")
            centers.append(c)
        if not any(ob["role"] == role for ob in pieces):
            if not (role.startswith("Lamp") and any(ob["role"].startswith("Lamp") for ob in pieces)):
                continue
        vertices, faces = [], []
        for i, c in enumerate(centers):
            t = (centers[min(i+1, len(centers)-1)] - centers[max(0, i-1)]).normalized()
            a = t.cross(Vector((0, 0, 1))).normalized()
            b = t.cross(a)
            for j in range(6):
                angle = j * pi / 3
                vertices.append(c + (a*cos(angle) + b*sin(angle))*(base*radius/10000))
                if i:
                    u, v = 6*i+j, 6*i+(j+1)%6
                    faces.append((u-6, v-6, v, u))
        name = "LC_Trim_" + role
        me = bpy.data.meshes.new(name)
        me.from_pydata(vertices, [], faces)
        me.update()
        mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
        mat.use_nodes = True
        shader = mat.node_tree.nodes.get("Principled BSDF")
        color = [(((colors[role] >> shift) & 255)/255)**2.2 for shift in (16,8,0)] + [1]
        shader.inputs["Base Color"].default_value = color
        shader.inputs["Metallic"].default_value = .42
        shader.inputs["Roughness"].default_value = .32
        if role.startswith("Lamp") and shader.inputs.get("Emission Color"):
            shader.inputs["Emission Color"].default_value = color
            shader.inputs["Emission Strength"].default_value = .46
        me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        ob["role"], ob["mat"] = role, mat.name
        pieces.append(ob)


def replace_front(pieces, base, kit, paint):
    """Reproduce el corte y los paneles del visor, sobre el modelo original."""
    import bpy
    import bmesh
    import re

    import json
    import subprocess
    from pathlib import Path

    # Solo se admiten parámetros numéricos. El generador es el del repositorio.
    spec = kit.get("spec")
    result = subprocess.run(["node",
                             str(Path(__file__).with_name("frente.mjs"))],
                            input=json.dumps({"spec": spec, "v": kit["v"]}), text=True,
                            capture_output=True, timeout=25, check=True)
    kit = json.loads(result.stdout)
    cut = kit.get("cut")
    panels = kit.get("panels")
    if type(cut) is not int or not 6300 <= cut <= 14000 or not isinstance(panels, list) or len(panels) != 8:
        raise ValueError("Frente incompatible")
    if not isinstance(paint, str) or not re.fullmatch("#[0-9a-fA-F]{6}", paint):
        raise ValueError("Pintura inválida")
    colors = dict(paint=int(paint[1:],16), graphite=0x42474e, dark=0x101217, lens=0x141923, led=0xe8fbff)
    plane = -base*cut/10000
    for o in list(pieces):
        if o["role"] in ("FL","FR","RL","RR","Brake","Steering"):
            continue
        if all(v.co.y >= plane for v in o.data.vertices):
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                               plane_co=(0,plane,0), plane_no=(0,1,0), clear_inner=True, dist=1e-6)
        if not bm.faces:
            pieces.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)
        else:
            bm.to_mesh(o.data)
            o.data.update()
        bm.free()
    for role, finish, coords, indices in panels:
        if role not in ("BumperFront","Grille","LampFL","LampFR") or finish not in colors:
            raise ValueError("Panel no permitido")
        if not isinstance(coords,list) or not 9 <= len(coords) <= 2500 or len(coords)%3:
            raise ValueError("Coordenadas de frente inválidas")
        if not all(type(i) is int and abs(i)<=16000 for i in coords):
            raise ValueError("Dimensiones del frente inválidas")
        if not all(-cut-3500 <= y <= -cut+150 for y in coords[2::3]):
            raise ValueError("Panel fuera del frente")
        if not isinstance(indices,list) or not 3 <= len(indices)<=3600 or len(indices)%3 or not all(type(i) is int and 0<=i<len(coords)//3 for i in indices):
            raise ValueError("Caras no válidas")
        unit = base/10000
        verts=[(-x*unit,z*unit,y*unit) for x,y,z in zip(coords[::3],coords[1::3],coords[2::3])]
        faces=list(zip(indices[::3],indices[1::3],indices[2::3]))
        name="LC_Front_"+finish
        me=bpy.data.meshes.new(name)
        me.from_pydata(verts,[],faces)
        me.validate()
        me.update()
        mat=bpy.data.materials.get(name) or bpy.data.materials.new(name)
        mat.use_nodes=True
        shader=mat.node_tree.nodes.get("Principled BSDF")
        color=[(((colors[finish]>>shift)&255)/255)**2.2 for shift in (16,8,0)]+[1]
        shader.inputs["Base Color"].default_value=color
        shader.inputs["Metallic"].default_value=.48
        shader.inputs["Roughness"].default_value=.24
        if finish=="paint":
            mat["paint"]=True
        if finish=="led" and shader.inputs.get("Emission Color"):
            shader.inputs["Emission Color"].default_value=color
            shader.inputs["Emission Strength"].default_value=1.3
        me.materials.append(mat)
        o=bpy.data.objects.new(name,me)
        bpy.context.scene.collection.objects.link(o)
        o["role"],o["mat"]=role,mat.name
        pieces.append(o)
    print("Frente LaCity reconstruido:",len(panels),"paneles")
