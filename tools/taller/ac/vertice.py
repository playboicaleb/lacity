"""Rediseño exterior de LaCity para la geometría compatible del piloto."""
import json
import math
from pathlib import Path

import bpy
import bmesh


def build(pieces, wheelbase):
    names = {p["mat"] for p in pieces}
    if not {"CSR2_CarPaint", "WINGAOAA", "RedTail"} <= names:
        raise ValueError("La malla no corresponde al piloto LaCity")
    remove = {"Bugatti-logo-2560x1440", "CSR2_Badge", "BADGE2", "buglogo", "rearbadeq",
              "RedTail", "csr2tailghts", "HEADLIGHTCOLR", "CSR2_Light", "EXT_PLATE.001"}
    finishes = {}
    for name, rgb in {"Car Paint": (.035,.28,.32), "Graphite": (.009,.014,.019),
                      "Titanium": (.16,.18,.2), "LED": (.75,.95,1), "Ruby": (1,.018,.009)}.items():
        mat = bpy.data.materials.new("LC " + name)
        mat.use_nodes = True
        mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (*rgb, 1)
        mat["paint"] = name == "Car Paint"
        mat["ac_rough"] = .26
        mat["ac_metal"] = .55 if mat["paint"] else .25
        finishes[name] = mat
    result = []
    for obj in pieces:
        name = obj["mat"]
        if name in remove or (name == "HEADLIGHTGLASS" and max(v.co.y for v in obj.data.vertices) < -wheelbase*.55):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        if name in {"paint2","DOORPAINT","MIRRIRPIAMT","WINGAOAA","CSR2_CarPaint"}:
            obj.active_material["paint"] = True
        if name in {"frontbagde","clogo","rimcneter","CENTERLET","chromeloh"}:
            obj.active_material = finishes["Graphite"]
            obj["mat"] = obj.active_material.name
        result.append(obj)
    scale = wheelbase / 9.6
    panels = json.loads(Path(__file__).with_name("vertice.json").read_text())
    for role, finish, depth, outline in panels:
        front = [(-x*scale, z*scale, y*scale) for x,y,z in outline]
        back = [(x,y-math.copysign(depth*scale,y),z) for x,y,z in front]
        n = len(front)
        faces = [tuple(range(n)), tuple(reversed(range(n,2*n)))]
        faces.extend((i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n))
        mesh = bpy.data.meshes.new(role)
        mesh.from_pydata(front+back, [], faces)
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(role, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.data.materials.append(finishes[finish])
        obj["role"], obj["mat"] = role, finishes[finish].name
        result.append(obj)
    return result
