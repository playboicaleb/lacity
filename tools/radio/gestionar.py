#!/usr/bin/env python3
"""Radio Studio: deterministic catalog editor, no AI."""
import argparse, json, math, os, pathlib, re, subprocess, tempfile, time
ROOT = pathlib.Path(__file__).resolve().parents[2]
CAT = ROOT / "tools/radio/catalog.json"
DIAL = ROOT / "src/shared/RadioDial.luau"
BEGIN = "-- BEGIN RADIO STUDIO CATALOG\n"
END = "-- END RADIO STUDIO CATALOG\n"
ASSET = re.compile(r"rbxassetid://[1-9][0-9]{0,19}\Z")
SOURCE = re.compile(r"radio/[a-f0-9-]{36}\.(mp3|wav|ogg|flac)\Z")
PRIVATE = "playboicaleb/lacity-radio-private"
MIME = {"mp3":"audio/mpeg", "wav":"audio/wav", "ogg":"audio/ogg", "flac":"audio/flac"}

def require(ok, message):
    if not ok:
        raise ValueError(message)

def string(v, limit=100, empty=False):
    require(isinstance(v,str) and len(v)<=limit and (empty or bool(v.strip())) and
            not any(ord(c)<32 or 127<=ord(c)<160 for c in v), "Texto inválido")
    return v

def number(v, lo, hi):
    require(type(v) in (float,int) and math.isfinite(v) and lo<=v<=hi, "Número fuera de rango")
    return v

def song(s, pending=False):
    require(isinstance(s,dict), "Canción inválida")
    out = {"track":string(s.get("track")), "artist":string(s.get("artist",""),empty=True)}
    a=s.get("audio","")
    require((pending and a=="") or (isinstance(a,str) and ASSET.fullmatch(a)), "ID de Roblox inválido")
    out.update(audio=a, duration=number(s.get("duration",0),0,86400),
               gain=number(s.get("gain",1),0,24), startAt=number(s.get("startAt",0),0,86400))
    require(out["duration"]==0 or out["startAt"]<out["duration"], "Inicio fuera de la canción")
    if s.get("endAt") is not None:
        out["endAt"]=number(s["endAt"],0,86400)
        require(out["endAt"]>out["startAt"] and (out["duration"]==0 or out["endAt"]<=out["duration"]), "Final inválido")
    require(type(s.get("enabled",True)) is bool, "Estado inválido")
    out["enabled"]=s.get("enabled",True)
    return out

def artist_key(name):
    return name.strip().casefold()

def artist_hidden(c, name):
    return artist_key(name) in {artist_key(a) for a in c.get("hiddenArtists", [])}

def in_rotation(c, s):
    return s.get("enabled", True) and not artist_hidden(c, s.get("artist", ""))

def validate(c):
    number(c["volume"],0,10)
    hidden = c.get("hiddenArtists", [])
    require(isinstance(hidden,list), "Lista de artistas ocultos inválida")
    keys = [artist_key(string(a)) for a in hidden]
    require(len(keys)==len(set(keys)), "Artista oculto duplicado")
    require(0<=len(c["stations"])<=12, "Máximo de 12 emisoras")
    names=set()
    for st in c["stations"]:
        n=string(st["name"],40)
        require(n.casefold() not in names,"Emisora duplicada")
        names.add(n.casefold())
        require(isinstance(st["songs"],list),"Lista inválida")
        if "description" in st: string(st["description"], 250, empty=True)
        if "logo" in st:
            require(isinstance(st["logo"], str) and ASSET.fullmatch(st["logo"]), "Logo inválido")
        require(type(st.get("ordered", False)) is bool, "Orden inválido")
        ids=set()
        for item in st["songs"]:
            s=song(item)
            require(s["audio"] not in ids,"ID repetido en la misma emisora")
            ids.add(s["audio"])
    return c

def lua(v):
    return json.dumps(v,ensure_ascii=False) if isinstance(v,str) else str(v)

def render(c):
    validate(c)
    lines=["Dial.VOLUME = "+str(c["volume"]), "Dial.stations = {"]
    for st in c["stations"]:
        lines += ["\t{","\t\tname = "+lua(st["name"])+","]
        for key in ("logo", "description", "ordered"):
            if st.get(key):
                lines.append("\t\t" + key + " = " + (lua(st[key]) if key != "ordered" else "true") + ",")
        if not any(in_rotation(c,x) for x in st["songs"]):
            lines += ["\t\tsongs = {},","\t},"]
            continue
        lines += ["\t\tsongs = {"]
        for item in st["songs"]:
            s=song(item)
            if not in_rotation(c,s): continue
            lines += ["\t\t\t{"]
            for k in ("track","artist","audio","duration","gain","startAt","endAt"):
                if k in s and not (k=="gain" and s[k]==1) and not (k=="startAt" and s[k]==0):
                    lines += ["\t\t\t\t"+k+" = "+lua(s[k])+","]
            lines += ["\t\t\t},"]
        lines += ["\t\t},","\t},"]
    return "\n".join(lines+["}",""])

def apply(c,p,uploaded=None):
    validate(c)
    act=p.get("action")
    if act=="volume":
        c["volume"]=number(p["volume"],0,10)
    elif act=="artist_visibility":
        artist=string(p["artist"]).strip()
        require(type(p.get("hidden")) is bool,"Estado de artista inválido")
        require(any(artist_key(x.get("artist",""))==artist_key(artist) for st in c["stations"] for x in st["songs"]),"Artista no encontrado")
        hidden=[a for a in c.get("hiddenArtists",[]) if artist_key(a)!=artist_key(artist)]
        if p["hidden"]: hidden.append(artist)
        c["hiddenArtists"]=hidden
    elif act=="station":
        name=string(p["name"],40)
        old=p.get("old")
        if old:
            st=next((s for s in c["stations"] if s["name"]==old),None)
            require(st is not None,"Emisora no encontrada")
            st["name"]=name
        else:
            c["stations"].append({"name":name,"songs":[]})
    elif act=="upsert":
        st=next((s for s in c["stations"] if s["name"]==p["station"]),None)
        require(type(p.get("createStation",False)) is bool,"createStation inválido")
        if st is None and p.get("createStation"):
            st={"name":string(p["station"],40),"songs":[]}
            c["stations"].append(st)
        require(st is not None,"Emisora no encontrada")
        new=song(p["song"],pending=bool(p.get("source")))
        old=p.get("old")
        if uploaded: new["audio"]=uploaded
        if old:
            require(isinstance(old,str) and ASSET.fullmatch(old),"ID anterior inválido")
            matches=[(s,i) for s in c["stations"] for i,x in enumerate(s["songs"]) if x["audio"]==old]
            require(len(matches)==1,"Canción anterior no encontrada")
            prior,i=matches[0]
            if prior is st: prior["songs"][i]=new
            else:
                prior["songs"].pop(i); st["songs"].append(new)
        else:
            require(not any(x["audio"]==new["audio"] for st in c["stations"] for x in st["songs"]),
                    "ID existente. Usa la biblioteca para asignarlo a otra emisora")
            st["songs"].append(new)
    else:
        raise ValueError("Acción desconocida")
    return validate(c)

def run(args, **kw):
    return subprocess.run(args,check=True,capture_output=True,**kw).stdout

def gh_private(args, **kw):
    token=os.environ.get("RADIO_SOURCE_TOKEN")
    require(bool(token),"Falta RADIO_SOURCE_TOKEN")
    env=dict(os.environ,GH_TOKEN=token)
    return run(["gh","api",*args],env=env,**kw)

def roblox(method,path,extra=()):
    key=os.environ.get("ROBLOX_API_KEY")
    require(bool(key),"Falta ROBLOX_API_KEY")
    # curl errors are deliberately not echoed; no credentials or raw file data in logs.
    raw=run(["curl","-fsS","--max-time","90","-X",method,
             "-H","x-api-key: "+key,"https://apis.roblox.com/"+path,*extra])
    return json.loads(raw)

def upload(p):
    require(p.get("rights") is True,"Confirma que tienes derechos de uso")
    source=p["source"]
    require(isinstance(source,str) and SOURCE.fullmatch(source),"Ruta de fuente inválida")
    require(json.loads(gh_private(["repos/"+PRIVATE]))["private"] is True,"La fuente debe ser privada")
    ext=source.rsplit(".",1)[1]
    with tempfile.TemporaryDirectory() as tmp:
        path=pathlib.Path(tmp)/("audio."+ext)
        path.write_bytes(gh_private(["repos/"+PRIVATE+"/contents/"+source,"-H","Accept: application/vnd.github.raw+json"]))
        require(0<path.stat().st_size<20_000_000,"El audio debe pesar menos de 20 MB")
        seconds=float(run(["ffprobe","-v","error","-show_entries","format=duration","-of","default=nw=1:nk=1",str(path)]))
        require(0<seconds<420,"El audio debe durar menos de siete minutos")
        s=p["song"]
        require(s.get("startAt",0)<seconds and (s.get("endAt") is None or s["endAt"]<=seconds),"Recorte fuera del audio")
        if p.get("autoGain"):
            r=subprocess.run(["ffmpeg","-hide_banner","-i",str(path),"-af","loudnorm=I=-14:TP=-1:LRA=11:print_format=json","-f","null","-"],capture_output=True,text=True,check=True)
            m=re.search(r'\{\s*"input_i"[\s\S]*?\}',r.stderr)
            require(m is not None,"No se pudo medir sonoridad")
            stats=json.loads(m.group())
            i,tp=float(stats["input_i"]),float(stats["input_tp"])
            require(math.isfinite(i) and math.isfinite(tp),"Audio silencioso o no medible")
            s["gain"]=round(min(24,max(0,10**(min(-14-i,-1-tp)/20))),4)
            print("Ganancia recomendada aplicada:",s["gain"])
        request={"assetType":"Audio","displayName":s["track"],"description":"LaCity Radio Studio",
                 "creationContext":{"creator":{"userId":"402034317"}}}
        result=roblox("POST","assets/v1/assets",["--form-string","request="+json.dumps(request,ensure_ascii=False),
                       "-F","fileContent=@"+str(path)+";type="+MIME[ext]])
        op=result.get("path","")
        require(re.fullmatch(r"operations/[A-Za-z0-9_-]+",op),"Roblox no devolvió una operación")
        # Capture operation before polling; on failure do not blindly repeat the upload.
        print("Operación Roblox:",op,flush=True)
        for _ in range(60):
            result=roblox("GET","assets/v1/"+op)
            if result.get("done"):
                asset=str(result.get("response",{}).get("assetId",""))
                require(re.fullmatch(r"[1-9][0-9]{0,19}",asset),"Roblox no creó el audio; revisar moderación/permisos")
                print("Audio creado:",asset,flush=True)
                s["duration"]=0 # actual TimeLength is measured by RadioService
                return "rbxassetid://"+asset
            time.sleep(4)
        raise ValueError("Operación pendiente; revisa el ID de operación antes de reintentar")

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("mode",choices=["check","apply"])
    ap.add_argument("request",nargs="?")
    a=ap.parse_args()
    c=json.loads(CAT.read_text())
    d=DIAL.read_text()
    if a.mode=="check":
        require(d.split(BEGIN,1)[1].split(END,1)[0]==render(c),"Catálogo Luau desactualizado")
        print("Catálogo válido:",sum(len(s["songs"]) for s in c["stations"]),"canciones")
        return
    p=json.loads(pathlib.Path(a.request).read_text())
    require(isinstance(p,dict),"Pedido inválido")
    asset=None
    if p.get("source"):
        require(type(p.get("autoGain",False)) is bool,"autoGain inválido")
        require(p.get("action")=="upsert" and not p.get("old") and p["song"].get("audio","")=="","Subida solo para nuevas canciones")
        # Validate all fields and target station before any remote side effect.
        trial=json.loads(json.dumps(p)); trial["song"]["audio"]="rbxassetid://99999999999999999999"; trial.pop("source")
        apply(json.loads(json.dumps(c)),trial)
        asset=upload(p)
    apply(c,p,asset)
    CAT.write_text(json.dumps(c,ensure_ascii=False,indent=2)+"\n")
    before,rest=d.split(BEGIN,1); _,after=rest.split(END,1)
    DIAL.write_text(before+BEGIN+render(c)+END+after)
    print("Catálogo actualizado. Revisa el PR antes de fusionar.")

if __name__=="__main__":
    try: main()
    except (ValueError, KeyError, TypeError, subprocess.CalledProcessError, OSError) as e:
        # Never print subprocess arguments (they may contain credentials).
        print("Error:",str(e) if isinstance(e,(ValueError,KeyError,TypeError)) else type(e).__name__)
        raise SystemExit(1)
