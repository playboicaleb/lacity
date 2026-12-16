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
