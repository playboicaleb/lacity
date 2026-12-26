import { test, before, after, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { Miniflare, Response } from "miniflare";

const BASE = "https://lacity.test";
const S = {
  SPOTIFY_CLIENT_ID: "cid", SPOTIFY_CLIENT_SECRET: "cs", CLAVE_ROBLOX: "kr", CLAVE_ADMIN: "ka", CLAVE_FIRMA: "kf",
};
let mf, spotify;

async function crear(vars = {}) {
  return new Miniflare({
    modules: [{ type: "ESModule", path: "index.js", contents: await readFile(new URL("../src/index.js", import.meta.url), "utf8") }],
    compatibilityDate: "2026-08-01",
    durableObjects: { CUENTAS: { className: "Cuentas", useSQLite: true } },
    bindings: { MAX_CUENTAS: "2", SPOTIFY_ACTIVO: "si", ...S, ...vars },
    outboundService: async (req) => {
      const u = new URL(req.url);
      const cuerpo = await req.text();
      spotify.llamadas.push(`${req.method} ${u.pathname}`);
      if (u.pathname === "/api/token") return spotify.token(new URLSearchParams(cuerpo));
      return spotify.api(req, u);
    },
  });
}
const sesion = (extra = {}) => Response.json({ access_token: "a1", refresh_token: "r1", expires_in: 3600, ...extra });
const cancion = () => Response.json({
  is_playing: true, progress_ms: 5500,
  item: { name: "Tema", artists: [{ name: "A" }, { name: "B" }], album: { name: "Disco" }, duration_ms: 180000 },
});
const pedir = (ruta, init = {}, m = mf) => m.dispatchFetch(BASE + ruta, { redirect: "manual", ...init });
const juego = (ruta, init = {}, m = mf) => pedir(ruta, { ...init, headers: { "x-lacity-clave": "kr" } }, m);

async function invitar(id, m = mf) {
  const r = await pedir("/admin", { method: "POST", body: new URLSearchParams({ clave: "ka", roblox: id }) }, m);
  return /\/conectar\?i=([\w.-]+)/.exec(await r.text())[1];
}
async function vincular(id, m = mf) {
  const r = await pedir(`/entrar?i=${await invitar(id, m)}`, {}, m);
  const state = new URL(r.headers.get("location")).searchParams.get("state");
  const cookie = r.headers.get("set-cookie").split(";")[0];
  return pedir(`/callback?code=x&state=${state}`, { headers: { cookie } }, m);
}

before(() => { spotify = { llamadas: [] }; });
beforeEach(async () => {
  await mf?.dispose();
  spotify = { llamadas: [], token: () => sesion(), api: cancion };
  mf = await crear();
});
after(() => mf.dispose());

test("sin la clave del juego no responde", async () => {
  assert.equal((await pedir("/v1/jugadores/1/sonando")).status, 401);
});
test("sin la clave de administrador no se crean enlaces", async () => {
  const r = await pedir("/admin", { method: "POST", body: new URLSearchParams({ clave: "no", roblox: "1" }) });
  assert.equal(r.status, 401);
});
test("vincula y muestra la canción", async () => {
  assert.deepEqual(await (await juego("/v1/jugadores/1/sonando")).json(), { vinculado: false });
  assert.equal((await vincular("1")).status, 200);
  const sonando = await (await juego("/v1/jugadores/1/sonando")).json();
  assert.ok(Math.abs(sonando.cancion.momento - Date.now() / 1000) < 5);
  delete sonando.cancion.momento;
  assert.deepEqual(sonando, {
    vinculado: true, sonando: true, aleatorio: false, contexto: null, dispositivo: null,
    cancion: { titulo: "Tema", artista: "A, B", album: "Disco", progreso: 5, duracion: 180 },
  });
});
test("un enlace alterado o el callback en otro navegador no sirven", async () => {
  const i = await invitar("1");
  assert.equal((await pedir(`/conectar?i=${i}`)).status, 200);
  assert.equal((await pedir(`/conectar?i=x${i}`)).status, 400);
  const r = await pedir(`/entrar?i=${i}`);
  const state = new URL(r.headers.get("location")).searchParams.get("state");
  assert.equal((await pedir(`/callback?code=x&state=${state}`)).status, 400);
  assert.equal((await pedir(`/callback?code=x&state=${i}`, { headers: { cookie: "lacity=undefined" } })).status, 400);
});
test("respeta el máximo de cuentas y deja repetir una ya vinculada", async () => {
  await vincular("1"); await vincular("2");
  assert.equal((await vincular("3")).status, 409);
  assert.equal((await vincular("2")).status, 200);
});
test("renueva una sola vez aunque lleguen dos consultas juntas", async () => {
  spotify.token = (p) => sesion({ expires_in: p.get("grant_type") === "refresh_token" ? 3600 : 0 });
  await vincular("1");
  await Promise.all([juego("/v1/jugadores/1/sonando"), juego("/v1/jugadores/1/control", { method: "POST", body: '{"accion":"pausar"}' })]);
  assert.equal(spotify.llamadas.filter((l) => l.includes("token")).length, 2);
});
test("si el jugador quitó el permiso en Spotify, queda sin vincular", async () => {
  spotify.token = (p) => p.get("grant_type") === "refresh_token"
    ? Response.json({ error: "invalid_grant" }, { status: 400 }) : sesion({ expires_in: 0 });
  await vincular("1");
  assert.deepEqual(await (await juego("/v1/jugadores/1/sonando")).json(), { vinculado: false });
});
test("Spotify caído da 503 y no borra la cuenta", async () => {
  await vincular("1");
  spotify.api = () => new Response("", { status: 500 });
  assert.equal((await juego("/v1/jugadores/1/sonando")).status, 503);
  spotify.api = cancion;
  assert.equal((await (await juego("/v1/jugadores/1/sonando")).json()).vinculado, true);
});
test("con límite 429 deja de llamar a Spotify", async () => {
  await vincular("1");
  spotify.api = () => new Response("", { status: 429, headers: { "Retry-After": "60" } });
  await juego("/v1/jugadores/1/sonando");
  const n = spotify.llamadas.length;
  assert.equal((await juego("/v1/jugadores/1/sonando")).status, 503);
  assert.equal(spotify.llamadas.length, n);
});
test("controles: válido, inválido y sin dispositivo", async () => {
  await vincular("1");
  const c = (accion) => juego("/v1/jugadores/1/control", { method: "POST", body: JSON.stringify({ accion }) });
  spotify.api = () => new Response(null, { status: 204 });
  assert.deepEqual(await (await c("siguiente")).json(), { ok: true });
  assert.equal(spotify.llamadas.at(-1), "POST /v1/me/player/next");
  assert.equal((await c("constructor")).status, 400);
  spotify.api = () => new Response("", { status: 404 });
  assert.deepEqual(await (await c("pausar")).json(), { ok: false, error: "sin_dispositivo" });
});
test("desvincular borra la cuenta", async () => {
  await vincular("1");
  await juego("/v1/jugadores/1/desvincular", { method: "POST" });
  assert.deepEqual(await (await juego("/v1/jugadores/1/sonando")).json(), { vinculado: false });
});
test("el interruptor apaga todo", async () => {
  const m = await crear({ SPOTIFY_ACTIVO: "no" });
  assert.equal((await juego("/v1/jugadores/1/sonando", {}, m)).status, 503);
  await m.dispose();
});
test("playlists, recientes sin repetir y poner una en aleatorio", async () => {
  await vincular("1");
  spotify.api = (req, u) => {
    if (u.pathname === "/v1/me/playlists") return Response.json({ items: [{ id: "aaaaaaaaaa", name: "Mía", tracks: { total: 3 } }] });
    if (u.pathname === "/v1/me/player/recently-played") return Response.json({ items: [
      { context: { type: "playlist", uri: "spotify:playlist:aaaaaaaaaa" } },
      { context: { type: "album", uri: "spotify:album:x" } },
      { context: { type: "playlist", uri: "spotify:playlist:aaaaaaaaaa" } },
      { context: { type: "playlist", uri: "spotify:playlist:bbbbbbbbbb" } },
    ] });
    if (u.pathname === "/v1/playlists/bbbbbbbbbb") return Response.json({ id: "bbbbbbbbbb", name: "Otra", tracks: { total: 9 } });
    if (u.pathname === "/v1/playlists/aaaaaaaaaa/tracks") return Response.json({ items: [{ track: { name: "T1", artists: [{ name: "X" }] } }] });
    return new Response(null, { status: 204 });
  };
  const b = await (await juego("/v1/jugadores/1/biblioteca")).json();
  assert.deepEqual(b.recientes.map((p) => p.nombre), ["Mía", "Otra"]);
  assert.deepEqual(b.playlists, [{ id: "aaaaaaaaaa", nombre: "Mía", canciones: 3 }]);
  const c = await (await juego("/v1/jugadores/1/playlist?id=aaaaaaaaaa")).json();
  assert.deepEqual(c.canciones, [{ titulo: "T1", artista: "X" }]);
  const poner = (cuerpo) => juego("/v1/jugadores/1/poner", { method: "POST", body: JSON.stringify(cuerpo) });
  assert.deepEqual(await (await poner({ playlist: "aaaaaaaaaa", aleatorio: true })).json(), { ok: true });
  assert.deepEqual(spotify.llamadas.slice(-2), ["PUT /v1/me/player/shuffle", "PUT /v1/me/player/play"]);
  assert.equal((await poner({ playlist: "../me" })).status, 400);
  assert.equal((await juego("/v1/jugadores/1/playlist?id=../x")).status, 400);
});
test("sin teléfono no manda la música a la TV", async () => {
  await vincular("1");
  spotify.api = (req, u) => {
    if (u.pathname === "/v1/me/player/devices") return Response.json({ devices: [{ id: "tv", type: "TV", is_active: false }] });
    if (u.pathname === "/v1/me/player/play") {
      assert.equal(u.searchParams.get("device_id"), null);
      return new Response(null, { status: 404 });
    }
    return new Response(null, { status: 204 });
  };
  const r = await juego("/v1/jugadores/1/control", { method: "POST", body: JSON.stringify({ accion: "reproducir" }) });
  assert.equal((await r.json()).error, "sin_dispositivo");
});

test("sin dispositivo activo elige uno de Spotify y repite", async () => {
  await vincular("1");
  spotify.api = (req, u) => {
    if (u.pathname === "/v1/me/player/devices") return Response.json({ devices: [{ id: "tel", type: "Smartphone", is_active: false }] });
    if (u.pathname === "/v1/me/player/play") return new Response(null, { status: u.searchParams.get("device_id") === "tel" ? 204 : 404 });
    return new Response(null, { status: 204 });
  };
  const r = await juego("/v1/jugadores/1/control", { method: "POST", body: JSON.stringify({ accion: "reproducir" }) });
  assert.deepEqual(await r.json(), { ok: true });
});

test("Last.fm: lee lo que suena en la app del jugador", async () => {
  const m = await crear({ LASTFM_KEY: "lk" });
  spotify.api = (req, u) => {
    assert.equal(u.hostname, "ws.audioscrobbler.com");
    if (u.searchParams.get("user") === "nadie") return Response.json({ error: 6, message: "User not found" }, { status: 404 });
    return Response.json({ recenttracks: { track: [{ name: "Tema", artist: { "#text": "A" }, "@attr": { nowplaying: "true" } }] } });
  };
  assert.deepEqual(await (await juego("/v1/lastfm/caleb_1", {}, m)).json(), {
    existe: true, sonando: true, cancion: { titulo: "Tema", artista: "A" },
  });
  assert.deepEqual(await (await juego("/v1/lastfm/nadie", {}, m)).json(), { existe: false });
  assert.equal((await juego("/v1/lastfm/a%20b", {}, m)).status, 400);
  assert.equal((await pedir("/v1/lastfm/caleb_1", {}, m)).status, 401);
  await m.dispose();
});
