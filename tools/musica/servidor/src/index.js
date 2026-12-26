import { DurableObject } from "cloudflare:workers";

const AUTORIZAR = "https://accounts.spotify.com/authorize";
const TOKEN = "https://accounts.spotify.com/api/token";
const API = "https://api.spotify.com/v1";
const PERMISOS =
  "user-read-currently-playing user-read-playback-state user-modify-playback-state " +
  "playlist-read-private playlist-read-collaborative user-read-recently-played";
// Mezcla del DJ de Spotify. No es oficial en la API: si Spotify no lo acepta, avisa "dj".
const DJ = "spotify:playlist:37i9dQZF1EYkqdzj48dyYq";
const BIBLIOTECA_MS = 60 * 1000;
const ES_PLAYLIST = /^[A-Za-z0-9]{10,40}$/;
const INVITACION_MS = 24 * 60 * 60 * 1000;
const ESTADO_MS = 10 * 60 * 1000;
const CACHE_MS = 1000;

const ACCIONES = {
  reproducir: ["PUT", "/me/player/play"],
  pausar: ["PUT", "/me/player/pause"],
  siguiente: ["POST", "/me/player/next"],
  anterior: ["POST", "/me/player/previous"],
};

const json = (datos, status = 200) =>
  Response.json(datos, { status, headers: { "Cache-Control": "no-store" } });

const escapar = (s) =>
  String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

function pagina(titulo, cuerpo, status = 200, extra = {}) {
  return new Response(
    `<!doctype html><html lang="es"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>${escapar(titulo)}</title>
<style>body{font:17px/1.5 system-ui,sans-serif;max-width:32rem;margin:12vh auto;padding:0 1.25rem;color:#16181d;background:#fff}
h1{font-size:1.6rem;line-height:1.2}a{color:#0b57d0}
button,.boton{display:inline-block;font:inherit;font-weight:600;padding:.7rem 1.2rem;border:0;border-radius:.5rem;background:#16181d;color:#fff;text-decoration:none;cursor:pointer}
input{font:inherit;display:block;width:100%;box-sizing:border-box;padding:.6rem;margin:.3rem 0 1rem;border:1px solid #8a8f98;border-radius:.4rem}
code{word-break:break-all}</style><h1>${escapar(titulo)}</h1>${cuerpo}</html>`,
    {
      status,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-store",
        "Referrer-Policy": "no-referrer",
        "X-Robots-Tag": "noindex",
        "Content-Security-Policy":
          "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",
        ...extra,
      },
    },
  );
}

// ---------- firmas ----------
const texto = new TextEncoder();
const b64 = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
const desdeB64 = (s) =>
  Uint8Array.from(atob(s.replaceAll("-", "+").replaceAll("_", "/")), (c) => c.charCodeAt(0));

const llave = (secreto) =>
  crypto.subtle.importKey("raw", texto.encode(secreto), { name: "HMAC", hash: "SHA-256" }, false, ["sign", "verify"]);

async function firmar(secreto, datos) {
  const cuerpo = b64(texto.encode(JSON.stringify(datos)));
  return `${cuerpo}.${b64(await crypto.subtle.sign("HMAC", await llave(secreto), texto.encode(cuerpo)))}`;
}

async function verificar(secreto, ficha, tipo) {
  try {
    const [cuerpo, firma] = String(ficha).split(".");
    const vale = await crypto.subtle.verify("HMAC", await llave(secreto), desdeB64(firma), texto.encode(cuerpo));
    if (!vale) return null;
    const datos = JSON.parse(new TextDecoder().decode(desdeB64(cuerpo)));
    return datos.tipo === tipo && datos.vence > Date.now() ? datos : null;
  } catch {
    return null;
  }
}

async function iguales(a, b) {
  if (!a || !b) return false;
  const [x, y] = await Promise.all([a, b].map((s) => crypto.subtle.digest("SHA-256", texto.encode(s))));
  return crypto.subtle.timingSafeEqual(x, y);
}

const esIdRoblox = (s) => /^[1-9]\d{0,15}$/.test(s ?? "");

// ---------- cuentas vinculadas ----------
export class Cuentas extends DurableObject {
  cache = new Map();
  renovando = new Map();
  esperarHasta = 0;

  async hayCupo(id) {
    const cuentas = await this.ctx.storage.list({ prefix: "c:" });
    cuentas.delete(`c:${id}`);
    return cuentas.size < Number(this.env.MAX_CUENTAS);
  }

  async vincular(id, codigo, redirectUri) {
    if (!(await this.hayCupo(id))) return "lleno";
    const r = await this.pedirToken({ grant_type: "authorization_code", code: codigo, redirect_uri: redirectUri });
    if (!r.ok) return "error";
    const t = await r.json();
    // Se vuelve a contar: otra persona pudo entrar mientras Spotify respondía.
    if (!(await this.hayCupo(id))) return "lleno";
    await this.guardar(id, t);
    return "listo";
  }

  async desvincular(id) {
    this.cache.delete(id);
    await this.ctx.storage.delete(`c:${id}`);
  }

  async guardar(id, t, anterior) {
    const cuenta = {
      acceso: t.access_token,
      renovar: t.refresh_token ?? anterior?.renovar,
      vence: Date.now() + (t.expires_in - 60) * 1000,
    };
    await this.ctx.storage.put(`c:${id}`, cuenta);
    this.cache.delete(id);
    return cuenta;
  }

  pedirToken(campos) {
    return fetch(TOKEN, {
      method: "POST",
      headers: { Authorization: `Basic ${btoa(`${this.env.SPOTIFY_CLIENT_ID}:${this.env.SPOTIFY_CLIENT_SECRET}`)}` },
      body: new URLSearchParams(campos),
    });
  }

  // Una sola renovación a la vez por cuenta.
  renovar(id, cuenta) {
    if (!this.renovando.has(id)) {
      const tarea = (async () => {
        const r = await this.pedirToken({ grant_type: "refresh_token", refresh_token: cuenta.renovar });
        if (r.ok) {
          const t = await r.json();
          // Si se desvinculó durante la espera, no se vuelve a guardar.
          if (!(await this.ctx.storage.get(`c:${id}`))) return null;
          return this.guardar(id, t, cuenta);
        }
        const { error } = await r.json().catch(() => ({}));
        if (error === "invalid_grant") {
          await this.desvincular(id);
          return null;
        }
        throw new Error(`token ${r.status}`);
      })().finally(() => this.renovando.delete(id));
      this.renovando.set(id, tarea);
    }
    return this.renovando.get(id);
  }

  // null = la cuenta no está vinculada.
  async spotify(id, metodo, ruta, cuerpo) {
    let cuenta = await this.ctx.storage.get(`c:${id}`);
    if (cuenta && cuenta.vence <= Date.now()) cuenta = await this.renovar(id, cuenta);
    if (!cuenta) return null;
    const llamar = () =>
      fetch(API + ruta, {
        method: metodo,
        headers: { Authorization: `Bearer ${cuenta.acceso}`, ...(cuerpo ? { "Content-Type": "application/json" } : {}) },
        body: cuerpo ? JSON.stringify(cuerpo) : undefined,
      });
    let r = await llamar();
    if (r.status === 401) {
      cuenta = await this.renovar(id, cuenta);
      if (!cuenta) return null;
      r = await llamar();
    }
    if (r.status === 429) {
      this.esperarHasta = Date.now() + (Number(r.headers.get("Retry-After")) || 30) * 1000;
    }
    return r;
  }

  async sonando(id) {
    if (this.esperarHasta > Date.now()) return { status: 503, datos: { error: "espera" } };
    const previo = this.cache.get(id);
    if (previo && previo.hasta > Date.now()) return previo.valor;
    try {
      const r = await this.spotify(id, "GET", "/me/player?additional_types=track,episode");
      let datos;
      if (!r) datos = { vinculado: false };
      else if (r.status === 204) datos = { vinculado: true, sonando: false };
      else if (!r.ok) return { status: 503, datos: { error: "spotify", codigo: r.status } };
      else {
        const s = await r.json();
        const i = s.item;
        datos = {
          vinculado: true,
          sonando: Boolean(s.is_playing && i),
          aleatorio: s.shuffle_state === true,
          contexto: s.context?.uri ?? null,
          // Dónde suena: el juego lo enseña para que se sepa si sale por el teléfono o por otro aparato.
          dispositivo: s.device ? { nombre: s.device.name, tipo: s.device.type } : null,
        };
        if (i) {
          datos.cancion = {
            titulo: i.name,
            artista: i.artists?.map((a) => a.name).join(", ") ?? i.show?.name ?? "",
            album: i.album?.name ?? "",
            progreso: Math.floor((s.progress_ms ?? 0) / 1000),
            // Momento de la lectura: el juego cuenta el tiempo desde aquí y no salta.
            momento: Date.now() / 1000,
            duracion: Math.floor(i.duration_ms / 1000),
          };
        }
      }
      const valor = { status: 200, datos };
      this.cache.set(id, { valor, hasta: Date.now() + CACHE_MS });
      return valor;
    } catch {
      return { status: 503, datos: { error: "spotify" } };
    }
  }

  controlar(id, accion) {
    return this.cambio(id, ...ACCIONES[accion]);
  }


  // Respuesta común para llamadas que solo cambian la reproducción.
  async cambio(id, metodo, ruta, cuerpo) {
    if (this.esperarHasta > Date.now()) return { status: 503, datos: { error: "espera" } };
    try {
      let r = await this.spotify(id, metodo, ruta, cuerpo);
      // 404 = Spotify está abierto pero sin un dispositivo activo: se elige uno y se repite.
      if (r?.status === 404) {
        const d = await this.spotify(id, "GET", "/me/player/devices");
        const lista = d?.ok ? (await d.json()).devices ?? [] : [];
        // Solo el teléfono: nunca mandar la música a una TV o un altavoz de casa.
        const disp = lista.find((x) => x.is_active && x.type === "Smartphone") ?? lista.find((x) => x.type === "Smartphone");
        if (disp) r = await this.spotify(id, metodo, `${ruta}${ruta.includes("?") ? "&" : "?"}device_id=${disp.id}`, cuerpo);
      }
      this.cache.delete(id);
      if (!r) return { status: 200, datos: { ok: false, error: "sin_vincular" } };
      if (r.ok) return { status: 200, datos: { ok: true } };
      const error = { 403: "no_permitido", 404: "sin_dispositivo" }[r.status];
      return error
        ? { status: 200, datos: { ok: false, error } }
        : { status: 503, datos: { error: "spotify", codigo: r.status } };
    } catch {
      return { status: 503, datos: { error: "spotify" } };
    }
  }

  // Tus playlists y las que sonaron hace poco (solo playlists, sin repetir).
  async biblioteca(id) {
    if (this.esperarHasta > Date.now()) return { status: 503, datos: { error: "espera" } };
    const previo = this.bibliotecas?.get(id);
    if (previo && previo.hasta > Date.now()) return previo.valor;
    try {
      const [rp, rr] = await Promise.all([
        this.spotify(id, "GET", "/me/playlists?limit=50"),
        this.spotify(id, "GET", "/me/player/recently-played?limit=50"),
      ]);
      if (!rp) return { status: 200, datos: { vinculado: false } };
      // 403 = la cuenta se conectó antes de pedir estos permisos.
      if (rp.status === 403 || rr?.status === 403) return { status: 200, datos: { vinculado: true, reconectar: true } };
      if (!rp.ok) return { status: 503, datos: { error: "spotify", codigo: rp.status } };
      const playlist = (p) => ({ id: p.id, nombre: p.name, canciones: p.tracks?.total ?? 0 });
      const mias = ((await rp.json()).items ?? []).filter(Boolean).map(playlist);
      const porId = new Map(mias.map((p) => [p.id, p]));
      const recientes = [];
      if (rr?.ok) {
        for (const item of (await rr.json()).items ?? []) {
          const uri = item.context?.type === "playlist" ? item.context.uri : null;
          const pid = uri?.split(":")[2];
          if (!pid || recientes.some((p) => p.id === pid)) continue;
          let p = porId.get(pid);
          if (!p) {
            const r = await this.spotify(id, "GET", `/playlists/${pid}?fields=id,name,tracks.total`);
            if (!r?.ok) continue; // Spotify ya no deja leer algunas de sus playlists
            p = playlist(await r.json());
          }
          recientes.push(p);
          if (recientes.length >= 10) break;
        }
      }
      const valor = { status: 200, datos: { vinculado: true, recientes, playlists: mias } };
      this.bibliotecas ??= new Map();
      this.bibliotecas.set(id, { valor, hasta: Date.now() + BIBLIOTECA_MS });
      return valor;
    } catch {
      return { status: 503, datos: { error: "spotify" } };
    }
  }

  async canciones(id, pid) {
    if (this.esperarHasta > Date.now()) return { status: 503, datos: { error: "espera" } };
    try {
      const r = await this.spotify(
        id,
        "GET",
        `/playlists/${pid}/tracks?limit=100&fields=items(track(name,artists(name)))`,
      );
      if (!r) return { status: 200, datos: { vinculado: false } };
      if (!r.ok) return { status: 200, datos: { vinculado: true, canciones: [], error: r.status === 403 ? "reconectar" : "spotify" } };
      const canciones = ((await r.json()).items ?? [])
        .map((x) => x.track)
        .filter(Boolean)
        .map((c) => ({ titulo: c.name, artista: (c.artists ?? []).map((a) => a.name).join(", ") }));
      return { status: 200, datos: { vinculado: true, canciones } };
    } catch {
      return { status: 503, datos: { error: "spotify" } };
    }
  }

  // Pone una playlist (o el DJ), desde una canción o en aleatorio.
  async poner(id, { playlist, posicion, aleatorio }) {
    const uri = playlist === "dj" ? DJ : `spotify:playlist:${playlist}`;
    if (typeof aleatorio === "boolean") {
      await this.cambio(id, "PUT", `/me/player/shuffle?state=${aleatorio}`);
    }
    const cuerpo = { context_uri: uri };
    if (Number.isInteger(posicion) && posicion >= 0) cuerpo.offset = { position: posicion };
    const r = await this.cambio(id, "PUT", "/me/player/play", cuerpo);
    if (playlist === "dj" && r.status === 503) return { status: 200, datos: { ok: false, error: "dj" } };
    return r;
  }

}

// ---------- Last.fm: lo que suena en la app de cada jugador (para todos) ----------
// Solo lectura: el jugador pausa y salta desde su propia app. Last.fm no pide inicio de
// sesión para leer lo que un usuario escucha, basta su nombre.
const ES_USUARIO_LASTFM = /^[A-Za-z][\w-]{1,14}$/;
const LASTFM_CACHE_MS = 8000;
const cacheLastfm = new Map();

async function lastfm(env, usuario) {
  if (!env.LASTFM_KEY) return { status: 503, datos: { error: "sin_clave" } };
  const clave = usuario.toLowerCase();
  const previo = cacheLastfm.get(clave);
  if (previo && previo.hasta > Date.now()) return previo.valor;
  const q = new URLSearchParams({
    method: "user.getrecenttracks", user: usuario, limit: "1", format: "json", api_key: env.LASTFM_KEY,
  });
  let r;
  try {
    r = await fetch(`https://ws.audioscrobbler.com/2.0/?${q}`);
  } catch {
    return { status: 503, datos: { error: "lastfm" } };
  }
  const d = await r.json().catch(() => ({}));
  let datos;
  if (d.error === 6) datos = { existe: false };
  else if (!r.ok || d.error) return { status: 503, datos: { error: "lastfm", codigo: d.error ?? r.status } };
  else {
    const lista = d.recenttracks?.track;
    const t = Array.isArray(lista) ? lista[0] : lista;
    const sonando = t?.["@attr"]?.nowplaying === "true";
    datos = { existe: true, sonando };
    if (t && sonando) {
      datos.cancion = { titulo: String(t.name ?? ""), artista: String(t.artist?.["#text"] ?? t.artist?.name ?? "") };
    }
  }
  const valor = { status: 200, datos };
  cacheLastfm.set(clave, { valor, hasta: Date.now() + LASTFM_CACHE_MS });
  if (cacheLastfm.size > 5000) cacheLastfm.clear();
  return valor;
}

// ---------- rutas ----------
const NO_VALE = () =>
  pagina("Este enlace ya no sirve", "<p>Pide uno nuevo a quien te invitó a la prueba.</p>", 400);

async function rutaJuego(request, env, url, cuentas) {
  if (!(await iguales(request.headers.get("x-lacity-clave"), env.CLAVE_ROBLOX))) return json({ error: "clave" }, 401);
  if (env.SPOTIFY_ACTIVO !== "si") return json({ error: "apagado" }, 503);
  const [, , , id, recurso] = url.pathname.split("/");
  if (!esIdRoblox(id)) return json({ error: "jugador" }, 400);

  if (request.method === "GET" && recurso === "sonando") {
    const r = await cuentas.sonando(id);
    return json(r.datos, r.status);
  }
  if (request.method === "POST" && recurso === "control") {
    const { accion } = await request.json().catch(() => ({}));
    if (!Object.hasOwn(ACCIONES, accion ?? "")) return json({ error: "accion" }, 400);
    const r = await cuentas.controlar(id, accion);
    return json(r.datos, r.status);
  }
  if (request.method === "GET" && recurso === "biblioteca") {
    const r = await cuentas.biblioteca(id);
    return json(r.datos, r.status);
  }
  if (request.method === "GET" && recurso === "playlist") {
    const pid = url.searchParams.get("id") ?? "";
    if (!ES_PLAYLIST.test(pid)) return json({ error: "playlist" }, 400);
    const r = await cuentas.canciones(id, pid);
    return json(r.datos, r.status);
  }
  if (request.method === "POST" && recurso === "poner") {
    const { playlist, posicion, aleatorio } = await request.json().catch(() => ({}));
    if (playlist !== "dj" && !ES_PLAYLIST.test(playlist ?? "")) return json({ error: "playlist" }, 400);
    const r = await cuentas.poner(id, { playlist, posicion, aleatorio });
    return json(r.datos, r.status);
  }
  if (request.method === "POST" && recurso === "aleatorio") {
    const { activo } = await request.json().catch(() => ({}));
    if (typeof activo !== "boolean") return json({ error: "aleatorio" }, 400);
    const r = await cuentas.cambio(id, "PUT", `/me/player/shuffle?state=${activo}`);
    return json(r.datos, r.status);
  }
  if (request.method === "POST" && recurso === "desvincular") {
    await cuentas.desvincular(id);
    return json({ ok: true });
  }
  return json({ error: "ruta" }, 404);
}

const FORMULARIO = `<form method="post" action="/admin"><label>Tu clave de administrador<input name="clave" type="password" required autocomplete="current-password"></label>
<label>ID de Roblox del tester<input name="roblox" inputmode="numeric" pattern="[0-9]+" required></label><button>Crear enlace</button></form>`;

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const cuentas = env.CUENTAS.get(env.CUENTAS.idFromName("todas"));
    const redirectUri = `${url.origin}/callback`;
    const ruta = `${request.method} ${url.pathname}`;

    if (url.pathname.startsWith("/v1/lastfm/")) {
      if (!(await iguales(request.headers.get("x-lacity-clave"), env.CLAVE_ROBLOX))) return json({ error: "clave" }, 401);
      const usuario = decodeURIComponent(url.pathname.split("/")[3] ?? "");
      if (request.method !== "GET" || !ES_USUARIO_LASTFM.test(usuario)) return json({ error: "usuario" }, 400);
      const r = await lastfm(env, usuario);
      return json(r.datos, r.status);
    }
    if (url.pathname.startsWith("/v1/jugadores/")) return rutaJuego(request, env, url, cuentas);

    if (ruta === "GET /admin") return pagina("Invitar a un tester", FORMULARIO);

    if (ruta === "POST /admin") {
      const f = await request.formData();
      if (!(await iguales(f.get("clave"), env.CLAVE_ADMIN))) return pagina("Clave incorrecta", FORMULARIO, 401);
      const roblox = String(f.get("roblox") ?? "").trim();
      if (!esIdRoblox(roblox)) return pagina("Ese ID no es válido", FORMULARIO, 400);
      const ficha = await firmar(env.CLAVE_FIRMA, { tipo: "invitacion", roblox, vence: Date.now() + INVITACION_MS });
      return pagina(
        "Enlace creado",
        `<p>Es para la cuenta de Roblox ${roblox} y sirve 24 horas. Mándalo en privado a esa persona, nunca dentro de Roblox.</p><p><code>${url.origin}/conectar?i=${ficha}</code></p>`,
      );
    }

    if (ruta === "GET /conectar") {
      const ficha = url.searchParams.get("i");
      const inv = await verificar(env.CLAVE_FIRMA, ficha, "invitacion");
      if (!inv) return NO_VALE();
      return pagina(
        "Conecta tu Spotify a LaCity",
        `<p>Se vinculará a la cuenta de Roblox con ID <strong>${inv.roblox}</strong>. LaCity podrá ver qué canción suena y ponerla en pausa, seguir o cambiarla. La música sigue sonando en tu app de Spotify.</p>
<p>LaCity no es un producto de Spotify. Lee la <a href="/privacidad">política de privacidad</a>.</p>
<p><a class="boton" href="/entrar?i=${encodeURIComponent(ficha)}">Continuar en Spotify</a></p>`,
      );
    }

    if (ruta === "GET /entrar") {
      const inv = await verificar(env.CLAVE_FIRMA, url.searchParams.get("i"), "invitacion");
      if (!inv) return NO_VALE();
      const nonce = crypto.randomUUID();
      const state = await firmar(env.CLAVE_FIRMA, {
        tipo: "estado", roblox: inv.roblox, nonce, vence: Date.now() + ESTADO_MS,
      });
      const destino = `${AUTORIZAR}?${new URLSearchParams({
        response_type: "code", client_id: env.SPOTIFY_CLIENT_ID, scope: PERMISOS, redirect_uri: redirectUri, state,
      })}`;
      return new Response(null, {
        status: 302,
        headers: {
          Location: destino,
          "Cache-Control": "no-store",
          "Set-Cookie": `lacity=${nonce}; Max-Age=600; Path=/callback; HttpOnly; Secure; SameSite=Lax`,
        },
      });
    }

    if (ruta === "GET /callback") {
      const estado = await verificar(env.CLAVE_FIRMA, url.searchParams.get("state"), "estado");
      const cookie = /(?:^|;\s*)lacity=([^;]+)/.exec(request.headers.get("Cookie") ?? "")?.[1];
      if (!estado || cookie !== estado.nonce) return NO_VALE();
      const borrar = { "Set-Cookie": "lacity=; Max-Age=0; Path=/callback; HttpOnly; Secure; SameSite=Lax" };
      const codigo = url.searchParams.get("code");
      if (!codigo) return pagina("No se conectó", "<p>Cancelaste el permiso en Spotify. Puedes abrir tu enlace otra vez.</p>", 200, borrar);
      const r = await cuentas.vincular(estado.roblox, codigo, redirectUri);
      if (r === "lleno") return pagina("La prueba está llena", "<p>Ya no quedan cupos para conectar cuentas.</p>", 409, borrar);
      if (r === "error") return pagina("Spotify no aceptó la conexión", "<p>Abre tu enlace e inténtalo otra vez.</p>", 502, borrar);
      return pagina("Listo", "<p>Tu Spotify quedó conectado. Ya puedes volver a LaCity.</p>", 200, borrar);
    }

    if (ruta === "GET /privacidad") {
      return pagina(
        "Política de privacidad",
        `<p>Para mostrar tu música en LaCity guardamos tu ID de Roblox y el permiso que da Spotify para tu cuenta. No guardamos tu contraseña, tu correo ni un historial de lo que escuchas.</p>
<p>La canción actual se consulta mientras juegas, se muestra solo a ti y no se vende ni se comparte.</p>
<p>Para borrar todo, abre Música en LaCity y pulsa Desconectar Spotify. Se borra en ese momento. También puedes quitar el acceso desde la página de aplicaciones de tu cuenta de Spotify.</p>`,
      );
    }

    return pagina("Página no encontrada", "", 404);
  },
};
