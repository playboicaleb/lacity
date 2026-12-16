"use strict";

const byId = id => document.getElementById(id);
const main = byId("main");
const sheet = byId("sheet");
const audio = byId("audio");
const selection = new Set();
const filters = {search: "", station: "", artist: "", genre: "", status: ""};
let state, page = "stations", stationId = null, showTrash = false, activeJob = null;
let review = null, history = [], endAt = null, noticeTimer, waveform, audioKey, posting = false;

function element(tag, attributes = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attributes)) {
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else if (key === "className") node.className = value;
    else if (key.startsWith("aria-")) node.setAttribute(key, value);
    else node[key] = value;
  }
  node.append(...children.filter(child => child !== null && child !== undefined && child !== false));
  return node;
}

function button(label, action, className = "") {
  return element("button", {type: "button", className, onclick: action}, label);
}

function notify(message, error = false) {
  const box = byId("message");
  box.textContent = message;
  box.className = error ? "error" : "";
  box.hidden = false;
  clearTimeout(noticeTimer);
  noticeTimer = setTimeout(() => { box.hidden = true; }, 6500);
}

async function api(url, body) {
  const options = {cache: "no-store", credentials: "same-origin"};
  if (body !== undefined) {
    options.method = "POST";
    if (body instanceof FormData) options.body = body;
    else {
      options.headers = {"Content-Type": "application/json"};
      options.body = JSON.stringify(body);
    }
  }
  const response = await fetch(url, options);
  const result = await response.json().catch(() => ({}));
  if (!response.ok) {
    const error = new Error(result.error || "No se pudo conectar con el taller.");
    error.status = response.status;
    throw error;
  }
  return result;
}

function loginPanel(message) {
  byId("nav").hidden = true;
  main.replaceChildren(element("div", {className: "card"},
    element("h1", {}, "Taller de música"), element("p", {className: "muted"}, message),
    element("div", {}, element("a", {href: "/login", className: "button primary"}, "Iniciar sesión"))));
}

async function reload(draw = true) {
  state = await api("/api/state");
  byId("nav").hidden = false;
  if (draw) render();
}

async function task(callback, message = "", close = true) {
  if (posting) return;
  posting = true;
  try {
    await callback();
    if (close && sheet.open) sheet.close();
    if (message) notify(message);
    await reload();
  } catch (error) {
    if (error.status === 401) {
      if (sheet.open) sheet.close();
      loginPanel(error.message);
    } else {
      notify(error.message || "No se pudo completar la operación.", true);
      if (sheet.open) {
        const inline = byId("sheetBody").querySelector(".sheet-error");
        if (inline) inline.textContent = error.message;
      }
      if (error.status === 409) await reload(!sheet.open).catch(() => {});
    }
  } finally { posting = false; }
}

const key = () => crypto.randomUUID().replaceAll("-", "");
function change(action, message, close = true) {
  return task(() => api("/api/change", {action, revision: state.revision, request: key()}), message, close);
}
const songs = () => state.library.songs;
const stations = () => state.library.stations;
const stationPairs = () => state.library.order.map(id => [id, stations()[id]]);
const enabledStations = () => stationPairs().filter(([, station]) => ["active", "hidden"].includes(station.status));
const memberships = id => stationPairs().filter(([, station]) => station.songs.includes(id));
const duration = seconds => seconds ? `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}` : "—";
const stationStatus = {active: "Visible", hidden: "Oculta", archived: "Archivada", deleted: "En papelera"};
const jobStage = {
  queued: "En cola", recovered: "Recuperando el trabajo", starting: "Preparando audio",
  separate: "Separando voces e instrumental", transcribe: "Transcribiendo y alineando palabras",
  render: "Generando versión limpia", done: "Completado", cancelled: "Cancelado", failed: "Error",
  cancelling: "Cancelando", retry_wait: "En espera de reintento",
};
const releases = {
  preparing: "Preparando revisión", review: "Lista para publicar", building: "Esperando confirmación de Roblox",
  deployed: "Versión publicada en Roblox", failed: "Roblox no confirmó la publicación",
  audio: "Subiendo audio a Roblox", no_game_changes: "Catálogo sincronizado",
};

function heading(title, subtitle, action) {
  return element("header", {className: "heading"},
    element("div", {}, element("h1", {}, title), subtitle && element("p", {className: "muted"}, subtitle)), action);
}

function navigate(next, station = null) {
  page = next;
  stationId = station;
  selection.clear();
  showTrash = false;
  render();
  window.scrollTo(0, 0);
}

function dialog(title, content) {
  byId("sheetBody").replaceChildren(element("div", {className: "sheet-head"},
    element("h2", {}, title), button("Cerrar", () => sheet.close(), "quiet")),
  content, element("p", {className: "sheet-error error", role: "alert"}));
  if (!sheet.open) sheet.showModal();
}

function input(name, type, value = "", options = {}) {
  return element("input", {name, type, value, ...options});
}

function field(label, control) {
  const id = control.id || `field-${key()}`;
  control.id = id;
  return element("div", {className: "field"}, element("label", {htmlFor: id}, label), control);
}

function select(name, labels, value = "") {
  const node = element("select", {name});
  for (const [id, label] of labels) node.append(element("option", {value: id}, label));
  node.value = value;
  return node;
}

function check(label, name, checked = false) {
  return element("label", {className: "check"}, input(name, "checkbox", "", {checked}), label);
}

function form(controls, label, submit) {
  const node = element("form", {},
    ...controls, element("button", {className: "primary", type: "submit"}, label));
  node.onsubmit = event => {
    event.preventDefault();
    submit(new FormData(node));
  };
  return node;
}

function confirmAction(title, detail, label, action) {
  dialog(title, element("div", {className: "stack"},
    element("p", {}, detail), button(label, action, "danger")));
}

function stationEditor(id) {
  const station = stations()[id];
  dialog(station ? "Editar estación" : "Nueva estación", form([
    field("Nombre", input("name", "text", station?.name, {maxLength: 40, required: true})),
    field("Descripción", element("textarea", {name: "description", maxLength: 250, value: station?.description || ""})),
    field("ID del logo en Roblox", input("logo", "text", station?.logo.replace("rbxassetid://", ""), {inputMode: "numeric", pattern: "[0-9]{1,20}"})),
    check("Reproducir en el orden de esta lista", "ordered", station?.ordered),
  ], "Guardar estación", values => change({
    type: "save_station", station: id, name: values.get("name"), description: values.get("description"),
    logo: values.get("logo") ? "rbxassetid://" + values.get("logo") : "", ordered: values.has("ordered"),
  }, "Estación guardada")));
}

function stationMenu(id) {
  const station = stations()[id];
  const status = (value, message) => change({type: "station_status", station: id, status: value}, message);
  const items = [button("Editar estación", () => stationEditor(id))];
  if (["hidden", "archived", "deleted"].includes(station.status)) {
    items.push(button(station.status === "hidden" ? "Mostrar en el juego" : "Restaurar estación",
      () => status("active", "Estación restaurada")));
  }
  if (station.status === "active") items.push(button("Ocultar en el juego", () => status("hidden", "Estación oculta")));
  if (["active", "hidden"].includes(station.status)) {
    items.push(button("Duplicar", () => dialog("Duplicar estación", form([
      field("Nombre", input("name", "text", `${station.name.slice(0, 32)} copia`, {required: true, maxLength: 40})),
    ], "Duplicar", values => change({type: "duplicate", station: id, name: values.get("name")}, "Estación duplicada")))));
    for (const [direction, label] of [[-1, "Subir posición"], [1, "Bajar posición"]]) {
      items.push(button(label, () => change({type: "station_order", station: id, direction}, "Orden guardado")));
    }
    items.push(button("Eliminar o archivar", () => stationDeletion(id), "danger"));
  }
  dialog(station.name, element("div", {className: "sheet-menu"}, ...items));
}

function stationDeletion(id) {
  const destinations = enabledStations().filter(([sid]) => sid !== id).map(([sid, st]) => [sid, st.name]);
  const options = [["retain", "Eliminar y conservar canciones"], ["archive", "Archivar para restaurar después"]];
  if (destinations.length) options.splice(1, 0, ["move", "Mover canciones a otra estación y eliminar"]);
  const mode = select("mode", options, "retain");
  const to = select("target", destinations, destinations[0]?.[0]);
  const fieldTo = field("Estación de destino", to);
  fieldTo.hidden = true;
  mode.onchange = () => { fieldTo.hidden = mode.value !== "move"; };
  const title = stations()[id].name;
  dialog(`Eliminar o archivar ${title}`, form([
    element("p", {className: "muted"}, "Sus canciones y archivos seguirán en la biblioteca."),
    field("Acción", mode), fieldTo,
  ], "Confirmar", values => {
    const choice = values.get("mode");
    change({type: "station_status", station: id, status: choice === "archive" ? "archived" : "deleted",
      target: choice === "move" ? values.get("target") : null}, "Estación actualizada");
  }));
}

function stationPage() {
  const station = stations()[stationId];
  if (station) {
    main.append(heading(station.name, station.description || stationStatus[station.status],
      button("Opciones", () => stationMenu(stationId))));
    main.append(element("div", {className: "toolbar"},
      button("Todas las estaciones", () => navigate("stations"), "quiet"),
      ["active", "hidden"].includes(station.status) && button("Añadir canción", () => songEditor(null, stationId), "primary"),
      ["active", "hidden"].includes(station.status) && button("Elegir de la biblioteca", () => {
        navigate("library");
        notify("Selecciona canciones y usa «Añadir a estación».");
      }, "quiet")));
    main.append(selectionBar(stationId), trackList(station.songs.filter(id => !songs()[id].archived), stationId));
    return;
  }
  main.append(heading("Estaciones", "Administra las radios y el orden en el juego.", button("Nueva estación", () => stationEditor(), "primary")));
  const visible = stationPairs().filter(([, row]) => showTrash === ["archived", "deleted"].includes(row.status));
  main.append(button(showTrash ? "Ver estaciones" : "Ver estaciones archivadas y papelera", () => { showTrash = !showTrash; render(); }, "quiet"));
  main.append(element("div", {className: "grid"}, ...visible.map(([id, row]) => element("article", {className: "card"},
    button(row.name, () => navigate("stations", id), "station-open"),
    element("small", {}, `${row.songs.filter(tid => !songs()[tid].archived).length} canciones · ${stationStatus[row.status]}`),
    row.description && element("p", {}, row.description), button("Opciones", () => stationMenu(id), "quiet")))));
  if (!visible.length) main.append(element("p", {className: "card"}, showTrash ? "No hay estaciones archivadas." : "Crea una estación y organiza sus canciones antes de publicar."));
}

function songEditor(id, station = null) {
  const song = songs()[id];
  const version = song?.original;
  const file = input("audio", "file", "", {accept: ".mp3,.wav,.flac,.ogg,.m4a,.aac,audio/*"});
  const rights = check("Tengo autorización para usar este audio en LaCity", "rights");
  rights.hidden = true;
  file.onchange = () => {
    rights.hidden = file.files.length === 0;
    rights.querySelector("input").required = !rights.hidden;
  };
  const details = element("details", {}, element("summary", {}, "Ajustes de audio"),
    field("Duración en segundos", input("duration", "number", song?.duration ?? 0, {min: 0, max: 86400, step: "any"})),
    field("Inicio en segundos", input("startAt", "number", song?.startAt ?? 0, {min: 0, max: 86400, step: "any"})),
    field("Final en segundos", input("endAt", "number", song?.endAt, {min: 0, max: 86400, step: "any"})),
    field("Ganancia en el juego", input("gain", "number", song?.gain ?? 1, {min: 0, max: 24, step: "any"})));
  const activeVersion = song?.[song.variant];
  const adjustment = activeVersion?.file && state.files[activeVersion.file];
  if (adjustment?.suggestedGain !== undefined) {
    const peak = adjustment.clipping ? " · Posible clipping" : "";
    details.append(element("p", {className: "muted"}, `${adjustment.lufs} LUFS${peak}`),
      button(`Usar ganancia recomendada ×${adjustment.suggestedGain}`, () => {
        details.querySelector("[name=gain]").value = adjustment.suggestedGain;
      }));
  }
  const existingAsset = variantAsset(version)?.replace("rbxassetid://", "") || "";
  dialog(song ? "Editar canción" : "Añadir canción", form([
    field("Título", input("track", "text", song?.track, {required: true, maxLength: 100})),
    field("Artista", input("artist", "text", song?.artist, {maxLength: 100})),
    field("Género", input("genre", "text", song?.genre, {maxLength: 45})),
    !version?.file && field("Archivo original", file), !version?.file && rights,
    field("Roblox Asset ID", input("asset", "text", existingAsset, {inputMode: "numeric", pattern: "[0-9]{1,20}"})),
    !song && field("Estación", select("station", [["", "Solo en biblioteca"], ...enabledStations().map(([sid, row]) => [sid, row.name])], station || "")),
    details,
  ], "Guardar canción", values => {
    const data = {
      track: values.get("track"), artist: values.get("artist"), genre: values.get("genre"),
      audio: values.get("asset") ? "rbxassetid://" + values.get("asset") : "",
      duration: Number(values.get("duration")), startAt: Number(values.get("startAt")),
      endAt: values.get("endAt") ? Number(values.get("endAt")) : null,
      gain: Number(values.get("gain")), enabled: song?.enabled ?? true,
    };
    const action = {type: "save_track", song: id, station: values.get("station") || null, data};
    const payload = {action, revision: state.revision, request: key(), rights: values.has("rights")};
    if (file.files[0]) {
      const body = new FormData();
      body.set("request", JSON.stringify(payload));
      body.set("audio", file.files[0]);
      task(() => api("/api/upload", body), "Canción y archivo guardados");
    } else {
      task(() => api("/api/change", payload), "Canción guardada");
    }
  }));
}

function variantAsset(variant) {
  return variant?.asset || state.assets[variant?.file]?.asset;
}

function trackStatus(id) {
  const t = songs()[id];
  if (t.archived) return "En papelera";
  if (!t.enabled || state.library.hiddenArtists.some(a => a.toLowerCase().trim() === t.artist.toLowerCase().trim())) return "Oculta";
  const variant = t[t.variant], remote = state.assets[variant.file];
  const availability = state.availability?.result?.[variantAsset(variant)];
  if (availability === true) return `Disponible en Roblox · v${state.availability.version}`;
  if (availability === false) return `Sin reproducción en Roblox · v${state.availability.version}`;
  if (remote?.moderation === "rejected") return "Rechazada por Roblox";
  const permission = remote?.permission === "granted" ? " · permiso confirmado" : "";
  if (remote?.moderation === "approved") return "Moderación aprobada" + permission;
  if (remote?.asset) return "Subida · pendiente de moderación" + permission;
  if (remote?.state === "uncertain") return "Subida sin confirmar";
  if (remote?.state === "failed") return "Falló la subida";
  if (variantAsset(variant)) return "ID registrado";
  return remote ? "Subiendo a Roblox" : "Borrador";
}

function trackList(ids, source = null) {
  if (!ids.length) return element("p", {className: "card"}, "No hay canciones para mostrar.");
  return element("ul", {className: "list"}, ...ids.map(id => {
    const song = songs()[id];
    const variant = song[song.variant];
    const info = [song.artist || "Sin artista", duration(song.duration), trackStatus(id)];
    if (source === null) info.push(memberships(id).filter(([, st]) => ["active", "hidden"].includes(st.status)).map(([, st]) => st.name).join(", ") || "Sin estación");
    const toggle = input("selected", "checkbox", "", {
      checked: selection.has(id), "aria-label": `Seleccionar ${song.track}`,
      onchange: event => {
        if (event.target.checked) selection.add(id);
        else selection.delete(id);
        document.querySelector(".selection")?.replaceWith(selectionBar(source));
      },
    });
    return element("li", {className: "song"},
      element("label", {className: "check"}, toggle),
      element("div", {className: "track-text"}, element("strong", {}, song.track),
        element("small", {}, info.join(" · "))),
      element("div", {className: "track-actions"},
        variant.file && button("Escuchar", () => play(variant.file, song.track), "quiet"),
        button("Acciones", () => songMenu(id, source))));
  }));
}

function assignment(ids, mode, source = null) {
  const sourceOptions = enabledStations().filter(([, row]) => mode === "add" || ids.some(id => row.songs.includes(id)))
    .map(([sid, row]) => [sid, row.name]);
  if (mode !== "add" && !source && !sourceOptions.length) return notify("Las canciones seleccionadas están fuera de las estaciones.", true);
  const targets = enabledStations().map(([sid, row]) => [sid, row.name]).filter(([sid]) => sid !== source || mode !== "move");
  if (mode !== "remove" && !targets.length) return notify("Crea una estación de destino primero.", true);
  const controls = [];
  if (mode !== "add" && !source) controls.push(field("Estación de origen", select("from", sourceOptions, sourceOptions[0]?.[0])));
  if (mode !== "remove") controls.push(field("Estación de destino", select("to", targets, targets[0]?.[0])));
  const label = {add: "Añadir", move: "Mover", remove: "Quitar"}[mode];
  if (mode === "remove" && source) controls.push(element("p", {}, `Quitar de ${stations()[source].name}. La canción quedará en la biblioteca.`));
  dialog(`${label} ${ids.length === 1 ? "canción" : `${ids.length} canciones`}`, form(controls, label, values => {
    const from = source || values.get("from");
    change({type: mode, songs: ids, from, station: mode === "remove" ? from : values.get("to")}, "Estaciones actualizadas");
  }));
}

function selectionBar(source) {
  const bar = element("div", {className: "toolbar selection"});
  if (!selection.size) return bar;
  const ids = [...selection];
  bar.append(element("strong", {}, `${ids.length} seleccionadas`),
    button("Añadir a estación", () => assignment(ids, "add", source)),
    button("Mover", () => assignment(ids, "move", source)), button("Quitar", () => assignment(ids, "remove", source)),
    button("Ocultar", () => change({type: "visibility", songs: ids, value: false}, "Canciones ocultas")),
    button("Mostrar", () => change({type: "visibility", songs: ids, value: true}, "Canciones visibles")),
    button("Limpiar selección", () => { selection.clear(); render(); }, "quiet"));
  return bar;
}

function songMenu(id, source) {
  const song = songs()[id];
  const variant = song[song.variant], file = variant.file;
  const actions = [button("Editar información", () => songEditor(id))];
  if (song.archived) {
    actions.push(button("Restaurar canción", () => change({type: "archive_track", songs: [id], value: false}, "Canción restaurada")));
  } else {
    actions.push(button("Añadir a otra estación", () => assignment([id], "add", source)),
      button("Mover a otra estación", () => assignment([id], "move", source)),
      button("Quitar de una estación", () => assignment([id], "remove", source)),
      button(song.enabled ? "Ocultar en el juego" : "Mostrar en el juego",
        () => change({type: "visibility", songs: [id], value: !song.enabled}, "Visibilidad guardada")));
    if (song.original.file) actions.push(button("Generar versión limpia", () => { sheet.close(); cleanerStart(id); }));
    if (song.clean.file) {
      const next = song.variant === "clean" ? "original" : "clean";
      actions.push(button(next === "clean" ? "Usar versión limpia" : "Usar versión original",
        () => change({type: "version", songs: [id], variant: next}, "Versión seleccionada")));
    }
    actions.push(button("Eliminar de la biblioteca", () => confirmAction("Enviar a papelera",
      `Podrás restaurar «${song.track}» incluyendo archivos, Asset IDs y estaciones.`,
      "Enviar a papelera", () => change({type: "archive_track", songs: [id], value: true}, "Canción en la papelera")), "danger"));
  }
  if (file) actions.unshift(button("Escuchar", () => { sheet.close(); play(file, song.track); }));
  if (source && stations()[source].ordered) {
    for (const [direction, label] of [[-1, "Subir en la lista"], [1, "Bajar en la lista"]]) {
      actions.push(button(label, () => change({type: "track_order", station: source, song: id, direction}, "Orden guardado")));
    }
  }
  const info = element("p", {className: "muted"},
    [variantAsset(variant) ? `Roblox ID ${variantAsset(variant).split("://")[1]}` : trackStatus(id), song.added ? song.added.slice(0, 10) : "Fecha anterior a la migración"].join(" · "));
  dialog(song.track, element("div", {className: "sheet-menu"}, info, ...actions));
}

function libraryPage() {
  main.append(heading("Biblioteca", "Música para todas tus estaciones.", button("Añadir canción", () => songEditor(), "primary")));
  const names = name => [...new Set(Object.values(songs()).map(s => s[name]).filter(Boolean))]
    .sort((a, b) => a.localeCompare(b)).map(v => [v, v]);
  const filter = (name, options) => select(name, options, filters[name]);
  const search = input("search", "search", filters.search, {placeholder: "Buscar canción o artista", "aria-label": "Buscar canción o artista"});
  const artist = filter("artist", [["", "Todos los artistas"], ...names("artist")]);
  const genre = filter("genre", [["", "Todos los géneros"], ...names("genre")]);
  const station = filter("station", [["", "Todas las estaciones"], ["none", "Sin estación"], ...enabledStations().map(([sid, st]) => [sid, st.name])]);
  const visible = filter("status", [["", "Todos los estados"], ["visible", "Visibles"], ["hidden", "Ocultas"], ["draft", "Borradores"], ["trash", "Papelera"]]);
  for (const [el, label] of [[artist, "Artista"], [genre, "Género"], [station, "Estación"], [visible, "Estado"]]) el.setAttribute("aria-label", label);
  const results = element("div");
  const update = () => {
    const query = filters.search.toLocaleLowerCase().trim();
    const ids = Object.keys(songs()).filter(id => {
      const song = songs()[id];
      const hidden = trackStatus(id) === "Oculta";
      if (song.archived !== (filters.status === "trash")) return false;
      if (filters.status === "visible" && hidden || filters.status === "hidden" && !hidden
        || filters.status === "draft" && variantAsset(song[song.variant])) return false;
      if (filters.artist && song.artist !== filters.artist || filters.genre && song.genre !== filters.genre) return false;
      if (filters.station === "none" && memberships(id).some(([, st]) => ["active", "hidden"].includes(st.status))) return false;
      if (filters.station && filters.station !== "none" && !stations()[filters.station]?.songs.includes(id)) return false;
      return [song.track, song.artist, song.genre, variantAsset(song[song.variant])].join(" ").toLocaleLowerCase().includes(query);
    });
    results.replaceChildren(selectionBar(), trackList(ids));
  };
  for (const control of [search, artist, station, genre, visible]) {
    control.addEventListener(control === search ? "input" : "change", () => {
      filters[control.name] = control.value;
      selection.clear();
      update();
    });
  }
  const hidden = state.library.hiddenArtists.some(artist => artist.toLowerCase().trim() === "young caleb");
  main.append(element("div", {className: "stack"}, element("div", {className: "filters"}, search, artist, station, genre, visible),
    element("div", {className: "toolbar"}, button(hidden ? "Mostrar Young Caleb" : "Ocultar Young Caleb",
      () => change({type: "artist", artist: "Young Caleb", hidden: !hidden}, "Visibilidad del artista guardada"), "quiet")), results));
  update();
}

async function play(digest, label, segment = null) {
  const url = "/api/audio/" + digest;
  endAt = segment?.end ?? null;
  byId("playing").textContent = label;
  byId("player").hidden = false;
  if (audioKey !== digest) {
    audioKey = digest;
    audio.src = url;
    waveform = null;
    byId("wave").hidden = true;
  }
  const seek = () => { if (segment) audio.currentTime = Math.max(0, segment.start); };
  if (audio.readyState) seek();
  else audio.addEventListener("loadedmetadata", seek, {once: true});
  try { await audio.play(); } catch { notify("Pulsa reproducir en el reproductor para escuchar el audio."); }
  if (waveform || audioKey !== digest) return;
  const AudioEngine = window.AudioContext || window.webkitAudioContext;
  if (!AudioEngine) return;
  const context = new AudioEngine();
  try {
    const buffer = await fetch(url).then(res => res.arrayBuffer()).then(bytes => context.decodeAudioData(bytes));
    if (audioKey !== digest) return;
    const peaks = [];
    const values = buffer.getChannelData(0);
    for (let i = 0; i < 400; i += 1) {
      const start = Math.floor(i * values.length / 400), end = Math.floor((i + 1) * values.length / 400);
      let peak = 0;
      for (let j = start; j < end; j += 16) peak = Math.max(peak, Math.abs(values[j]));
      peaks.push(peak);
    }
    waveform = peaks;
    drawWave();
  } catch { /* Native playback remains available. */ }
  finally { await context.close().catch(() => {}); }
}

function drawWave() {
  if (!waveform) return;
  const canvas = byId("wave");
  canvas.hidden = false;
  const ctx = canvas.getContext("2d");
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  const progress = audio.duration > 0 ? audio.currentTime / audio.duration : 0;
  waveform.forEach((peak, i) => {
    ctx.fillStyle = i / waveform.length < progress ? "#d6ff70" : "#789479";
    ctx.fillRect(i, 16 - peak * 15, 1, Math.max(1, peak * 30));
  });
}

audio.ontimeupdate = () => {
  if (endAt !== null && audio.currentTime >= endAt) { audio.pause(); endAt = null; }
  drawWave();
};
byId("wave").onclick = event => {
  if (!Number.isFinite(audio.duration)) return;
  const area = event.currentTarget.getBoundingClientRect();
  endAt = null;
  audio.currentTime = audio.duration * (event.clientX - area.left) / area.width;
};
byId("stop").onclick = () => {
  audio.pause();
  audio.removeAttribute("src");
  audio.load();
  audioKey = null;
  byId("player").hidden = true;
};

function cleanerStart(id) {
  if (!state.clean_online) return notify("El servidor de Song Cleaner no está disponible.", true);
  const candidates = Object.entries(songs()).filter(([, s]) => !s.archived && s.original.file);
  if (!candidates.length) return songEditor();
  const selected = id || candidates[0][0];
  dialog("Analizar canción", form([
    field("Canción", select("song", candidates.map(([tid, song]) => [tid, song.track]), selected)),
    field("Idioma", select("language", [["mixed", "Spanglish · español e inglés"], ["es", "Español"], ["en", "Inglés"], ["auto", "Detectar idioma"]], "mixed")),
    element("p", {className: "muted"}, "Puedes cerrar Safari mientras el servidor analiza el audio."),
  ], "Empezar análisis", values => task(async () => {
    const result = await api("/api/jobs", {kind: "analyze", song: values.get("song"),
      language: values.get("language"), request: key()});
    page = "cleaner";
    activeJob = result.id;
    review = null;
  }, "Análisis en cola")));
}

function dictionary() {
  const config = state.library.dictionary;
  dialog("Diccionario de censura", form([
    field("Palabras o frases adicionales, una por línea", element("textarea", {name: "terms", value: config.terms.join("\n")})),
    field("Excepciones, una por línea", element("textarea", {name: "exceptions", value: config.exceptions.join("\n")})),
    element("p", {className: "muted"}, "Los cambios se usan en el próximo análisis."),
  ], "Guardar diccionario", values => change({type: "dictionary", terms: values.get("terms").split("\n"),
    exceptions: values.get("exceptions").split("\n")}, "Diccionario guardado")));
}

function openJob(id) {
  task(async () => {
    const job = await api("/api/jobs/" + id);
    activeJob = id;
    review = job.kind === "analyze" && job.state === "done"
      ? {job, intervals: structuredClone(job.result.candidates), mode: "mute"} : {job};
    if (job.kind === "render") {
      const analysis = await api("/api/jobs/" + job.payload.analysis);
      review.analysis = analysis;
    }
    history = [];
  }, "", false);
}

function updateReview(changeIntervals) {
  history.push(structuredClone(review.intervals));
  if (history.length > 100) history.shift();
  changeIntervals();
}

function renderReview() {
  const {job} = review;
  const song = songs()[job.track];
  const body = element("section", {className: "card"},
    element("div", {className: "heading"}, element("div", {}, element("h2", {}, song.track),
      element("small", {}, job.kind === "analyze" ? "Revisión de fragmentos" : "Versión limpia")),
    button("Cerrar revisión", () => { review = null; activeJob = null; render(); })));
  const original = job.payload.file;
  if (job.state !== "done") return body;
  if (job.kind === "render") {
    const clean = job.result.file;
    const row = element("div", {className: "toolbar"},
      button("Original", () => play(original, `${song.track} · Original`)),
      button("Versión limpia", () => play(clean, `${song.track} · Limpia`)),
      element("a", {href: `/api/audio/${clean}?download=1`, className: "button"}, "Descargar"),
      button(song.clean.file === clean ? "Ya guardada" : "Guardar en biblioteca",
        () => task(() => api("/api/jobs/" + job.id, {action: "save"}), "Versión limpia guardada"), "primary"));
    body.append(row);
    job.payload.intervals.filter(fragment => fragment.selected).forEach(fragment => {
      const segment = {start: Math.max(0, fragment.start - .35), end: fragment.end + .35};
      body.append(element("div", {className: "toolbar"},
        element("strong", {}, `${fragment.text || "Fragmento"} · ${fragment.start.toFixed(2)} s`),
        button("Antes", () => play(original, song.track, segment)),
        button("Después", () => play(clean, song.track, segment))));
    });
    body.append(button("Ajustar y volver a generar", () => {
      review = {job: review.analysis, intervals: structuredClone(job.payload.intervals), mode: job.payload.mode};
      history = [];
      render();
    }));
    return body;
  }
  const mode = select("mode", [["mute", "Silenciar voz"], ["bleep", "Pitido"]], review.mode);
  mode.onchange = () => { review.mode = mode.value; };
  body.append(element("p", {className: "hint"}, "Escucha los fragmentos y ajusta sus límites. Puedes agregar palabras que no se detectaron."),
    element("div", {className: "toolbar"},
      button("Escuchar original", () => play(original, song.track)),
      button("Agregar fragmento", () => {
        if (review.intervals.length >= 500) return;
        const length = job.result.duration;
        const start = Math.max(0, Math.min(audioKey === original ? audio.currentTime : 0, length - .25));
        updateReview(() => review.intervals.push({text: "", start, end: Math.min(start + .35, length), selected: true}));
        render();
      }),
      button("Deshacer cambio", () => {
        if (history.length) { review.intervals = history.pop(); render(); }
      })));
  for (const [index, interval] of review.intervals.entries()) {
    const row = element("div", {className: "fragment"});
    const enabled = check(interval.text || `Fragmento manual ${index + 1}`, "enabled", interval.selected);
    enabled.querySelector("input").onchange = e => updateReview(() => { interval.selected = e.target.checked; });
    const number = name => {
      const entry = input(name, "number", Number(interval[name].toFixed(3)),
        {step: ".001", min: 0, max: job.result.duration + .001});
      entry.onchange = () => updateReview(() => { interval[name] = Number(entry.value); });
      return entry;
    };
    const label = input("fragment", "text", interval.text, {maxLength: 120, placeholder: "Fragmento manual"});
    label.onchange = () => updateReview(() => { interval.text = label.value; });
    row.append(enabled, element("div", {className: "fragment-label"}, field("Palabra o fragmento", label)),
      field("Inicio (s)", number("start")), field("Final (s)", number("end")),
      button("Escuchar", () => play(original, song.track, {start: Math.max(0, interval.start - .35), end: interval.end + .35})));
    body.append(row);
  }
  if (!review.intervals.length) body.append(element("p", {className: "muted"}, "No se detectaron palabras. Escucha el original y agrega fragmentos manualmente."));
  if (job.result.words.length) {
    const words = element("details", {}, element("summary", {}, "Ver transcripción"));
    words.append(element("p", {}, job.result.words.map(word => word.text).join(" ")));
    body.append(words);
  }
  body.append(field("Modo de censura", mode), button("Generar versión", () => task(async () => {
    const result = await api("/api/jobs", {kind: "render", song: job.track, analysis: job.id, mode: review.mode,
      intervals: review.intervals, request: key()});
    review = null;
    activeJob = result.id;
  }, "Generación en cola", false), "primary"));
  return body;
}

function cleanerPage() {
  main.append(heading("Song Cleaner", "Revisa y limpia la voz de tus canciones.",
    button("Analizar canción", () => cleanerStart(), "primary")));
  const body = element("div", {className: "stack"});
  if (state.cleaner_quota === 0) body.append(element("p", {className: "card"}, "Cuota de procesamiento agotada. La cola continuará cuando se libere cupo."));
  if (!state.clean_online) {
    body.append(element("p", {className: "card"}, "El servidor de procesamiento no está disponible. Los archivos y los trabajos existentes siguen guardados."));
  }
  body.append(element("div", {}, button("Editar diccionario", dictionary, "quiet")));
  if (review) body.append(renderReview());
  const jobs = [...state.jobs].sort((a,b) => Number(b.id === activeJob) - Number(a.id === activeJob));
  for (const job of jobs) {
    const status = ["queued","running"].includes(job.state) ? job.stage : job.state;
    const row = element("article", {className: "card"},
      element("h3", {}, songs()[job.track]?.track || "Canción"),
      element("small", {}, `${job.kind === "analyze" ? "Análisis" : "Versión limpia"} · ${jobStage[status] || status} · ${job.actor}`));
    if (job.error) row.append(element("p", {className: "error"}, job.error));
    const controls = element("div", {className: "toolbar"});
    if (["queued", "running", "retry_wait"].includes(job.state)) {
      if (job.state === "running") {
        const completed = job.stage === "transcribe" ? 1 : 0;
        row.append(element("progress", {value: completed, max: job.kind === "analyze" ? 2 : 1,
          "aria-label": "Etapas de procesamiento completadas"}));
      }
      controls.append(button("Cancelar", () => task(() => api("/api/jobs/" + job.id, {action: "cancel"}), "Cancelación solicitada", false)));
    }
    if (["failed", "cancelled"].includes(job.state)) controls.append(button("Reintentar",
      () => task(() => api("/api/jobs/" + job.id, {action: "retry"}), "Trabajo en cola", false)));
    if (job.state === "done") controls.append(button(job.kind === "analyze" ? "Revisar" : "Escuchar resultado", () => openJob(job.id), "primary"));
    row.append(controls);
    body.append(row);
  }
  if (!jobs.length) body.append(element("p", {className: "card"}, "Sube una canción autorizada a la biblioteca para comenzar."));
  main.append(body);
}

function compareCatalog(before, after) {
  const previous = new Map(before.stations.map(station => [station.name, station]));
  const changes = [];
  for (const station of after.stations) {
    const old = previous.get(station.name);
    if (!old) changes.push(`Nueva estación · ${station.name}`);
    else if (JSON.stringify(old) !== JSON.stringify(station)) changes.push(`Estación actualizada · ${station.name}`);
    previous.delete(station.name);
  }
  for (const name of previous.keys()) changes.push(`Estación retirada · ${name}`);
  if (before.volume !== after.volume) changes.push(`Volumen general · ${after.volume}`);
  if (JSON.stringify(before.hiddenArtists || []) !== JSON.stringify(after.hiddenArtists || [])) changes.push("Visibilidad de artistas");
  return changes;
}

function releaseDetails(id) {
  task(async () => {
    const result = await api("/api/publication/" + id);
    const labels = element("div", {className: "stack"}, element("p", {}, releases[result.stage] || result.stage));
    if (result.stage === "deployed") {
      labels.append(element("p", {className: "muted"}, "Roblox confirmó la versión del lugar. La reproducción de cada audio depende de la moderación y de los permisos de la experiencia."));
    }
    if (result.error) labels.append(element("p", {className: "error"}, result.error));
    if (result.stage === "review") labels.append(button("Confirmar publicación", () => {
      if (posting) return;
      task(() => api("/api/publication/" + id, {action: "publish"}), "Publicación enviada a Roblox");
    }, "primary"));
    if (result.stage === "failed") labels.append(button("Reintentar publicación", () =>
      task(() => api("/api/publication/" + id, {action: "retry"}), "Reintento solicitado")));
    if (result.stage === "building") labels.append(button("Actualizar estado", () => releaseDetails(id)));
    dialog("Estado de publicación", labels);
  }, "", false);
}

function publicationPage() {
  main.append(heading("Publicación", "Revisa los borradores y confirma los cambios para Roblox."));
  const changes = compareCatalog(state.previous, state.projected);
  const body = element("div", {className: "stack"});
  const draft = element("section", {className: "card"},
    element("h2", {}, "Cambios pendientes"),
    element("p", {className: "muted"}, state.pending ? "Tu borrador está guardado en el servidor." : "El borrador coincide con la última revisión guardada."));
  if (changes.length) draft.append(element("ul", {className: "history"}, ...changes.map(label => element("li", {}, label))));
  const marked = new Set();
  const drafts = enabledStations().flatMap(([, st]) => st.status === "active" ? st.songs : []);
  for (const id of drafts) {
    if (marked.has(id)) continue;
    marked.add(id);
    const song = songs()[id];
    if (!song.enabled || song.archived || !song[song.variant].file) continue;
    const asset = state.assets[song[song.variant].file];
    if (variantAsset(song[song.variant]) && !asset) continue;
    const line = element("div", {className: "toolbar"}, element("span", {}, `${song.track} · ${trackStatus(id)}`));
    if (asset?.state === "uploaded" || asset?.state === "operation") line.append(button("Consultar Roblox",
      () => task(() => api("/api/asset/" + song[song.variant].file, {}), "Consulta solicitada")));
    if (asset?.error) line.append(element("small", {className: "error"}, asset.error));
    draft.append(line);
  }
  draft.append(element("div", {className: "toolbar"},
    button("Preparar publicación", () => {
      let result;
      task(async () => { result = await api("/api/publication/prepare", {}); }, "", true)
        .then(() => { if (result?.id) releaseDetails(result.id); else if (result?.message) notify(result.message); });
    }, "primary"),
    button("Actualizar estado", () => task(async () => {}, "", false), "quiet")));
  body.append(draft);
  const settings = element("details", {className: "card"}, element("summary", {}, "Ajustes de radio"),
    form([field("Volumen general en el juego", input("volume", "number", state.library.volume, {required: true, min: 0, max: 10, step: ".01"}))],
      "Guardar volumen", values => change({type: "volume", volume: Number(values.get("volume"))}, "Volumen guardado")),
    button("Importar el catálogo de main", () => confirmAction("Actualizar el catálogo",
      "Se incorporarán los cambios hechos fuera del taller. Las canciones guardadas seguirán en la biblioteca.",
      "Actualizar catálogo", () => task(() => api("/api/publication/import", {}), "Catálogo actualizado"))));
  body.append(settings);
  body.append(element("section", {className: "card"}, element("h2", {}, "Publicaciones anteriores"),
    ...state.releases.map(release => element("div", {className: "toolbar"},
      element("span", {}, releases[release.stage] || release.stage),
      release.pr && button("Ver estado", () => releaseDetails(release.id)))),
    !state.releases.length && element("p", {className: "muted"}, "Aún no hay publicaciones de este taller.")));
  const log = element("details", {className: "card"}, element("summary", {}, "Historial de modificaciones"));
  log.append(element("ul", {className: "history"}, ...state.history.map(entry =>
    element("li", {}, `${entry.at.slice(0, 16).replace("T", " ")} UTC · ${entry.actor} · ${entry.action}`))));
  body.append(log);
  main.append(body);
}

function render() {
  byId("account").replaceChildren(element("small", {}, state.actor), button("Salir", async () => {
    await api("/api/logout", {}).catch(error => notify(error.message, true));
    window.location.reload();
  }, "quiet"));
  for (const tab of byId("nav").querySelectorAll("button")) {
    if (tab.dataset.page === page) tab.setAttribute("aria-current", "page");
    else tab.removeAttribute("aria-current");
  }
  main.replaceChildren();
  ({stations: stationPage, library: libraryPage, cleaner: cleanerPage, publish: publicationPage})[page]();
}

byId("nav").onclick = event => {
  const target = event.target.closest("[data-page]");
  if (target) navigate(target.dataset.page);
};
reload().catch(error => loginPanel(error.message));
setInterval(() => {
  if (!state || posting || sheet.open || document.hidden) return;
  if (page === "cleaner" && !review && state.jobs.some(job => ["running", "queued", "cancelling", "retry_wait"].includes(job.state))) {
    reload().catch(error => notify(error.message, true));
  }
}, 3500);
