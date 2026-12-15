"""Read verified records from stdin, optionally from gh REST. No writes."""
import argparse,json,sys,subprocess,re,statistics,math
from collections import defaultdict
p=argparse.ArgumentParser()
p.add_argument('tipo')
p.add_argument('nivel',type=int,choices=[1,2,3])
p.add_argument('--riesgo',type=int,choices=[1,2,3],default=1)
p.add_argument('--candidatos',nargs='+',required=True)
p.add_argument('--baja',nargs='*',default=[])
p.add_argument('--issue',action='append',default=[])
p.add_argument('--semanal', action='store_true',
               help='Leer por entrada estándar dos líneas privadas antes de los resultados')
p.add_argument('--prioridad', choices=['normal', 'importante', 'emergencia'], default='normal')
a=p.parse_args()


def disponibilidad():
    """Leer solo en memoria. Una fila por proveedor, porcentaje restante y días."""
    disponibles = {}
    prioridad = max(int(a.riesgo == 3), ['normal', 'importante', 'emergencia'].index(a.prioridad))
    for agente in ('codex', 'claude'):
        if sys.stdin.isatty():
            print(agente, '(% restante y días hasta renovar, o ?):', file=sys.stderr)
        fila = sys.stdin.readline().strip()
        if fila == '?':
            continue
        try:
            saldo, dias = map(float, fila.split())
            if not (0 <= saldo <= 100 and 0 < dias <= 7):
                raise ValueError
        except ValueError:
            p.error('Revisa la cuota de ' + agente + ' y los días hasta renovar.')
        minimo = 2 if saldo < 10 else 1 if saldo < 25 else 0
        if saldo and prioridad >= minimo and agente not in a.baja:
            disponibles[agente] = (saldo, (saldo - (0 if prioridad == 2 else 10)) / max(1, dias))
    if prioridad and len(disponibles) < 2:
        print('Falta segunda opinión. Dejar relevo AB1 antes de decidir.')
    return disponibles


cuotas = disponibilidad() if a.semanal else None

def lines():
    if not a.issue:
        yield from sys.stdin
    for ref in a.issue:
        if not re.fullmatch(r'[\w.-]+/[\w.-]+#[1-9]\d*',ref): raise SystemExit("Issue inválido")
        repo,num=ref.split('#')
        route=f'repos/{repo}/issues/{num}'
        for suffix,query in [('', '.body'),('/comments','.[] | select(.author_association=="OWNER" or .author_association=="MEMBER" or .author_association=="COLLABORATOR") | .body')]:
            if not suffix: query='select(.author_association=="OWNER" or .author_association=="MEMBER" or .author_association=="COLLABORATOR") | .body'
            yield from subprocess.check_output(['gh','api','--method','GET','--paginate',route+suffix,'--jq',query],text=True).splitlines()
rows={}
for line in lines():
    if not line.startswith('AB_RESULT '): continue
    d=json.loads(line[10:])
    if d['tipo']==a.tipo and d['nivel']==a.nivel:
        rows[d['id'],d['candidato']]=d
if a.riesgo==3: print('Dos opiniones independientes antes de decidir. Un ejecutor.')
groups=defaultdict(list)
for (_,k),d in rows.items():
    if d['resultado'] in ('ok','corregido','fallo','revertido'): groups[k].append(d)
stats={}
for k in a.candidatos:
    if k.split('/')[0] in a.baja: continue
    if cuotas is not None and k.split('/')[0] not in cuotas:
        continue
    g=groups[k][-8:]
    n=len(g)
    ok=sum(d['resultado'] in ('ok','corregido') for d in g)
    first=sum(d['resultado']=='ok' for d in g)
    def complete(field):
        return all(type(d.get(field)) in (int,float) and math.isfinite(d[field]) and d[field]>0 for d in g)
    cost=sum(d['llamadas'] for d in g)/ok if ok and complete('llamadas') else None
    time=statistics.median(d['min'] for d in g) if n and complete('min') else None
    print(k,'aceptadas',ok,'/',n,'primera',first,'llamadas/éxito',cost,'min',time)
    if n>=3 and (ok/n<0.75 or any(d['resultado']=='revertido' for d in g[-3:])): continue
    stats[k]=(n,ok/max(n,1),first/max(n,1),cost,time)
if not stats: sys.exit('Pausa. Sin candidato disponible que pase el filtro.')
if cuotas is not None:
    margenes = {k: cuotas[k.split('/')[0]] for k in stats}
    if any(saldo <= 50 for saldo, _ in margenes.values()):
        mejor = max(valor for _, valor in margenes.values())
        stats = {k: v for k, v in stats.items() if margenes[k][1] == mejor}
if min(v[0] for v in stats.values())<3:
    if a.riesgo>1: sys.exit('Evidencia insuficiente. Revisar antes de asignar.')
    print('Calibración, alternar:',min(stats,key=lambda k:stats[k][0]))
else:
    keys=[1,2]+[i for i in [3,4] if all(v[i]!=None for v in stats.values())]
    print('Sugerencia:',min(stats,key=lambda k:tuple(stats[k][i]*(-1 if i<3 else 1) for i in keys)))
