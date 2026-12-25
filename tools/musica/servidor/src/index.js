import { DurableObject } from "cloudflare:workers";

const AUTORIZAR = "https://accounts.spotify.com/authorize";
const TOKEN = "https://accounts.spotify.com/api/token";
const API = "https://api.spotify.com/v1";
const PERMISOS = "user-read-currently-playing user-read-playback-state user-modify-playback-state";
const INVITACION_MS = 24 * 60 * 60 * 1000;
const ESTADO_MS = 10 * 60 * 1000;
const CACHE_MS = 3000;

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
  async spotify(id, metodo, ruta) {
    let cuenta = await this.ctx.storage.get(`c:${id}`);
    if (cuenta && cuenta.vence <= Date.now()) cuenta = await this.renovar(id, cuenta);
    if (!cuenta) return null;
    const llamar = () =>
      fetch(API + ruta, { method: metodo, headers: { Authorization: `Bearer ${cuenta.acceso}` } });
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
      const r = await this.spotify(id, "GET", "/me/player/currently-playing?additional_types=track,episode");
      let datos;
      if (!r) datos = { vinculado: false };
      else if (r.status === 204) datos = { vinculado: true, sonando: false };
      else if (!r.ok) return { status: 503, datos: { error: "spotify", codigo: r.status } };
      else {
        const s = await r.json();
        const i = s.item;
        datos = { vinculado: true, sonando: Boolean(s.is_playing && i) };
        if (i) {
          datos.cancion = {
            titulo: i.name,
            artista: i.artists?.map((a) => a.name).join(", ") ?? i.show?.name ?? "",
            album: i.album?.name ?? "",
            progreso: Math.floor((s.progress_ms ?? 0) / 1000),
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

  async controlar(id, accion) {
    if (this.esperarHasta > Date.now()) return { status: 503, datos: { error: "espera" } };
    try {
      const r = await this.spotify(id, ...ACCIONES[accion]);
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
