"""Canonical draft library and projection into the game's existing radio format."""
import copy
import re
import uuid
from datetime import datetime, timezone

import gestionar as radio

MAX_SONGS = 1000
MAX_STATIONS = 60


def now():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def identifier():
    return uuid.uuid4().hex


def migrate(catalog):
    radio.validate(catalog)
    library = {
        "volume": catalog["volume"], "hiddenArtists": catalog.get("hiddenArtists", []),
        "songs": {}, "stations": {}, "order": [], "dictionary": {"terms": [], "exceptions": []},
    }
    for row in catalog["stations"]:
        sid = uuid.uuid5(uuid.NAMESPACE_URL, "lacity/station/" + row["name"]).hex
        station = dict(name=row["name"], description=row.get("description", ""),
                       logo=row.get("logo", ""), ordered=row.get("ordered", False),
                       status="active", songs=[])
        library["stations"][sid] = station
        library["order"].append(sid)
        for entry in row["songs"]:
            audio = entry["audio"]
            tid = uuid.uuid5(uuid.NAMESPACE_URL, "lacity/song/" + audio).hex
            if tid not in library["songs"]:
                library["songs"][tid] = dict(
                    radio.song(entry), genre="", added=None, archived=False, variant="original",
                    original={"asset": audio, "legacy": True}, clean={},
                )
                del library["songs"][tid]["audio"]
            station["songs"].append(tid)
    return library


def selected(track):
    return track[track["variant"]]


def published_catalog(library, *, require_assets=True):
    result = {"volume": library["volume"], "stations": []}
    if library["hiddenArtists"]:
        result["hiddenArtists"] = library["hiddenArtists"]
    for sid in library["order"]:
        station = library["stations"][sid]
        if station["status"] != "active":
            continue
        rows = []
        for tid in station["songs"]:
            track = library["songs"][tid]
            if track["archived"]:
                continue
            variant = selected(track)
            asset = variant.get("asset")
            if not asset:
                if require_assets and radio.in_rotation(library, track):
                    raise ValueError(f'Falta publicar el audio de «{track["track"]}».')
                continue
            if variant.get("moderation") == "rejected" and radio.in_rotation(library, track):
                raise ValueError(f'Roblox rechazó el audio de «{track["track"]}».')
            rows.append(radio.song(dict(track, audio=asset)))
        entry = {"name": station["name"], "songs": rows}
        for key in ("ordered", "logo", "description"):
            if station[key]:
                entry[key] = station[key]
        result["stations"].append(entry)
    return radio.validate(result)


def move_one(order, item, direction):
    radio.require(type(direction) is int and direction in (-1, 1), "Dirección inválida")
    current = order.index(item)
    next_index = current + direction
    if 0 <= next_index < len(order):
        order[current], order[next_index] = order[next_index], order[current]


def text_list(value):
    radio.require(isinstance(value, list) and len(value) <= 500, "Lista demasiado grande")
    return list(dict.fromkeys(radio.string(item.strip(), 80) for item in value if isinstance(item, str) and item.strip()))


def apply(library, action):
    kind = action.get("type")
    stations, tracks = library["stations"], library["songs"]
    sid = action.get("station")
    station = stations.get(sid)
    if kind == "save_station":
        name = radio.string(action["name"].strip(), 40)
        description = radio.string(action.get("description", "").strip(), 250, empty=True)
        logo = action.get("logo", "").strip()
        radio.require(not logo or radio.ASSET.fullmatch(logo), "El logo debe ser un ID de imagen de Roblox")
        radio.require(type(action.get("ordered", False)) is bool, "Orden inválido")
        if not sid:
            radio.require(len(stations) < MAX_STATIONS, "Límite de estaciones, incluida la papelera")
            sid = identifier()
            station = stations[sid] = {"status": "active", "songs": []}
            library["order"].append(sid)
        radio.require(station is not None, "No se encontró la estación")
        station.update(name=name, description=description, logo=logo, ordered=action.get("ordered", False))
    elif kind in {"station_status", "duplicate", "station_order", "track_order"}:
        radio.require(station is not None, "No se encontró la estación")
        if kind == "station_status":
            status = action["status"]
            radio.require(status in {"active", "hidden", "archived", "deleted"}, "Estado inválido")
            target = action.get("target")
            if target:
                radio.require(status == "deleted" and target != sid and target in stations
                              and stations[target]["status"] in {"active", "hidden"}, "Destino inválido")
                stations[target]["songs"] = list(dict.fromkeys(stations[target]["songs"] + station["songs"]))
            station["status"] = status
        elif kind == "duplicate":
            radio.require(len(stations) < MAX_STATIONS, "Límite de estaciones, incluida la papelera")
            sid = identifier()
            stations[sid] = dict(copy.deepcopy(station), name=radio.string(action["name"].strip(), 40), status="active")
            library["order"].append(sid)
        elif kind == "station_order":
            move_one(library["order"], sid, action["direction"])
        else:
            radio.require(action["song"] in station["songs"], "No se encontró la canción")
            move_one(station["songs"], action["song"], action["direction"])
    elif kind == "save_track":
        tid = action.get("song")
        track = tracks.get(tid)
        radio.require(not tid or track is not None, "No se encontró la canción")
        data = action["data"]
        original = dict(track["original"]) if track else {}
        if "audio" in data:
            asset = data["audio"]
            radio.require(not asset or isinstance(asset, str) and radio.ASSET.fullmatch(asset), "ID de Roblox inválido")
            if asset:
                radio.require(not any(other_id != tid and any(other[key].get("asset") == asset
                                  for key in ("original", "clean")) for other_id, other in tracks.items()),
                              "Este Asset ID ya existe en la biblioteca. Añade la canción existente a la estación.")
            if asset != original.get("asset", ""):
                original = {k: v for k, v in original.items() if k not in {"asset", "moderation", "legacy"}}
                if asset:
                    original["asset"] = asset
        if action.get("file"):
            radio.require(not original.get("file") or original["file"] == action["file"],
                          "La canción ya tiene un original. Añade el nuevo archivo como otra canción.")
            original["file"] = action["file"]
        radio.require(original.get("asset") or original.get("file"), "Selecciona un archivo o introduce un ID de Roblox")
        fields = radio.song(dict(data, audio=original.get("asset", "")), pending=True)
        del fields["audio"]
        genre = radio.string(data.get("genre", "").strip(), 45, empty=True)
        if not track:
            radio.require(len(tracks) < MAX_SONGS, "Límite de canciones, incluida la papelera")
            tid = identifier()
            track = tracks[tid] = {"archived": False, "added": now(), "clean": {}, "variant": "original"}
        track.update(fields | {"genre": genre, "original": original})
        if sid:
            radio.require(station is not None and station["status"] in {"active", "hidden"}, "Selecciona una estación disponible")
            station["songs"] = list(dict.fromkeys(station["songs"] + [tid]))
        return tid
    elif kind in {"add", "move", "remove", "visibility", "archive_track", "version"}:
        ids = action.get("songs")
        radio.require(isinstance(ids, list) and 0 < len(ids) <= MAX_SONGS and all(t in tracks for t in ids),
                      "Selecciona canciones válidas")
        if kind in {"add", "move", "remove"}:
            if kind != "remove":
                radio.require(station is not None and station["status"] in {"active", "hidden"}, "Selecciona una estación")
                radio.require(all(not tracks[t]["archived"] for t in ids), "Restaura primero las canciones archivadas")
                station["songs"] = list(dict.fromkeys(station["songs"] + ids))
            if kind == "remove" or kind == "move" and action.get("from") != sid:
                source = stations.get(action.get("from") if kind == "move" else sid)
                radio.require(source is not None, "Selecciona una estación de origen")
                source["songs"] = [t for t in source["songs"] if t not in ids]
        else:
            for tid in ids:
                track = tracks[tid]
                if kind == "version":
                    variant = action["variant"]
                    radio.require(variant in {"original", "clean"} and track[variant], "La versión aún no está disponible")
                    track["variant"] = variant
                else:
                    radio.require(type(action.get("value")) is bool, "Estado inválido")
                    track["enabled" if kind == "visibility" else "archived"] = action["value"]
    elif kind == "artist":
        artist = radio.string(action["artist"].strip())
        radio.require(type(action.get("hidden")) is bool, "Estado inválido")
        names = [a for a in library["hiddenArtists"] if radio.artist_key(a) != radio.artist_key(artist)]
        library["hiddenArtists"] = names + ([artist] if action["hidden"] else [])
    elif kind == "volume":
        library["volume"] = radio.number(action["volume"], 0, 10)
    elif kind == "dictionary":
        library["dictionary"] = {"terms": text_list(action["terms"]), "exceptions": text_list(action["exceptions"])}
    else:
        raise ValueError("Acción desconocida")
    names = [s["name"].casefold() for s in stations.values() if s["status"] in {"active", "hidden"}]
    radio.require(len(names) == len(set(names)), "Ya existe una estación con ese nombre")
    radio.require(sum(s["status"] == "active" for s in stations.values()) <= 12, "Máximo de 12 estaciones activas")
    return sid
