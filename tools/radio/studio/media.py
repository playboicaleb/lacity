"""Bounded local decoding and optional loudness measurements."""
import json
import math
import re
import subprocess

MAX_SECONDS = 419.9
TYPES = {
    "mp3": ("mp3", "audio/mpeg"),
    "wav": ("wav", "audio/wav"),
    "flac": ("flac", "audio/flac"),
    "ogg": ("ogg", "audio/ogg"),
    "m4a": ("mov", "audio/mp4"),
    "aac": ("aac", "audio/aac"),
}


def command(args, timeout=90):
    result = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout)
    if result.returncode:
        raise ValueError("No se pudo decodificar el audio.")
    return result


def probe(path, extension, loudness=False):
    if extension not in TYPES:
        raise ValueError("Elige un MP3, WAV, FLAC, OGG, M4A o AAC.")
    args = ["-v", "error", "-protocol_whitelist", "file", "-f", TYPES[extension][0], "-i", str(path)]
    raw = command(["ffprobe", *args, "-show_entries", "format=duration:stream=codec_type,channels:stream_disposition=attached_pic", "-of", "json"], 20)
    data = json.loads(raw.stdout)
    streams = data.get("streams", [])
    seconds = float(data.get("format", {}).get("duration", "nan"))
    audio = [stream for stream in streams if stream.get("codec_type") == "audio"]
    if len(audio) != 1 or not 1 <= audio[0].get("channels", 0) <= 2:
        raise ValueError("El archivo debe tener una pista de audio mono o estéreo.")
    if any(stream.get("codec_type") != "audio" and not stream.get("disposition", {}).get("attached_pic")
           for stream in streams):
        raise ValueError("Elige un archivo de audio sin pistas de video.")
    if not 0 < seconds <= MAX_SECONDS:
        raise ValueError("El audio debe durar menos de siete minutos.")
    ffmpeg = ["ffmpeg", "-nostdin", *args, "-xerror", "-map", "0:a:0", "-t", str(MAX_SECONDS + 0.1)]
    result = {"duration": round(seconds, 3)}
    if loudness:
        ffmpeg[2:4] = ["-v", "info"]
        ffmpeg += ["-af", "loudnorm=I=-14:TP=-1:LRA=11:print_format=json"]
    run = command([*ffmpeg, "-f", "null", "-"])
    if loudness:
        match = re.search(rb'\{\s*"input_i"[\s\S]*?\}', run.stderr)
        if match:
            info = json.loads(match.group())
            measured, peak = float(info["input_i"]), float(info["input_tp"])
            if math.isfinite(measured) and math.isfinite(peak):
                result.update(lufs=measured, truePeak=peak, clipping=peak >= 0,
                              suggestedGain=round(min(24, 10 ** (min(-14-measured, -1-peak) / 20)), 4))
    return result
