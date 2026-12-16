# SPDX-License-Identifier: GPL-3.0-only
"""Sanitune adapter. Runs in a separate process with a persistent model cache."""
import argparse
import ctypes
import json
import math
import os
import platform
import re
import signal
import subprocess
import sys
import unicodedata
from pathlib import Path

REGIONAL = (
    "chucha", "xuxa", "chuchatumadre", "chucha tu madre", "chucha de tu madre",
    "hijueputa", "jueputa", "ijueputa", "careverga", "carepicha", "careculo",
    "mamabicho", "mamabichos", "mama bicho", "mamaguevo", "mamaguevos",
    "mamagüevo", "mamaguevaso", "singao", "singado", "singando", "singar",
    "coñazo", "puñeta", "pendejazo", "malparido", "malparía", "malpario",
    "gonorrea", "maricón", "maricon", "soplapolla", "cabrón", "cabron",
    "hpta", "hp", "culiao", "chingao", "chingada", "chingado", "putería",
    "puta", "puto", "putas", "putos", "putica", "verga", "vergazo", "mierda",
    "miérda", "fokin", "fokin'", "fucking", "fuckin", "mothafucka", "motherfucker",
    "bitch", "bitches", "shit", "bullshit", "asshole",
)


def tokens(value):
    text = unicodedata.normalize("NFKD", value.casefold())
    return tuple(re.findall(r"[a-z0-9]+", "".join(c for c in text if not unicodedata.combining(c))))


def suggest(words, dictionary, defaults):
    banned = {tokens(term) for term in [*defaults, *REGIONAL, *dictionary["terms"]]} - {()}
    exceptions = {tokens(term) for term in dictionary["exceptions"]} - {()}
    longest = max(map(len, banned | exceptions), default=1)
    normalized = [tokens(word["text"]) for word in words]
    protected, matches = set(), []
    for start in range(len(words)):
        evidence = ()
        for end in range(start, min(len(words), start + longest)):
            if end > start and words[end]["start"] - words[end - 1]["end"] > 0.5:
                break
            evidence += normalized[end]
            if len(evidence) > longest or not normalized[end]:
                break
            if evidence in exceptions:
                protected.update(range(start, end + 1))
            if evidence in banned:
                matches.append((start, end))
    return [
        {"text": " ".join(w["text"] for w in words[first:last + 1]), "start": words[first]["start"],
         "end": words[last]["end"], "selected": True}
        for first, last in matches if not any(i in protected for i in range(first, last + 1))
    ][:500]


def separate(source, folder):
    import numpy as np
    from sanitune.separator import separate as sanitune_separate

    wave = folder / "source.wav"
    subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-protocol_whitelist", "file",
         "-i", str(source), "-map", "0:a:0", "-t", "420", "-ar", "44100", "-ac", "2", str(wave)],
        check=True, timeout=90,
    )
    try:
        stems = sanitune_separate(wave, device="cpu", model_name="htdemucs")
        pending = folder / "stems.pending.npz"
        np.savez(pending, vocals=stems.vocals, instrumental=stems.instrumentals,
                 original=stems.original, rate=stems.sample_rate)
        pending.replace(folder / "stems.npz")
    finally:
        wave.unlink(missing_ok=True)


def speech_model_path():
    from huggingface_hub import snapshot_download
    from huggingface_hub.errors import LocalEntryNotFoundError

    model_source = {
        "repo_id": "Systran/faster-whisper-small",
        "revision": "536b0662742c02347bc0e980a01041f333bce120",
        "cache_dir": Path.home() / ".cache" / "whisperx",
        "allow_patterns": ["config.json", "model.bin", "tokenizer.json", "vocabulary.*", "preprocessor_config.json"],
        "token": False,
    }
    try:
        return snapshot_download(**model_source, local_files_only=True)
    except LocalEntryNotFoundError:
        return snapshot_download(**model_source)


def faster_words(audio, primary, duration, mixed):
    from faster_whisper import WhisperModel

    model = WhisperModel(speech_model_path(), device="cpu", compute_type="int8",
                         cpu_threads=int(os.environ.get("RADIO_CPU_THREADS", "2")), local_files_only=True)
    def decode(language):
        segments, info = model.transcribe(audio, language=language, word_timestamps=True, vad_filter=False,
                                          condition_on_previous_text=False)
        if info.language not in {"es", "en"}:
            return decode("es")
        return [
            {"text": word.word.strip()[:120], "start": round(word.start, 3),
             "end": round(min(duration, word.end), 3), "score": float(word.probability)}
            for segment in segments for word in segment.words or ()
            if 0 <= word.start < word.end <= duration + .03
        ]
    return [decode(primary), decode("en")] if mixed else [decode(primary)]


def whisperx_words(audio, primary, duration, mixed):
    import whisperx
    from silero_vad import get_speech_timestamps, load_silero_vad
    from whisperx.vads.silero import Silero
    from whisperx.vads.vad import Vad

    class PinnedVAD(Silero):
        def __init__(self):
            Vad.__init__(self, 0.35)
            self.vad_onset = 0.35
            self.chunk_size = 30
            self.vad_pipeline = load_silero_vad()
            self.get_speech_timestamps = get_speech_timestamps

    model_dir = speech_model_path()
    model = whisperx.load_model(model_dir, "cpu", compute_type="int8", language=primary, vad_model=PinnedVAD(),
                                threads=int(os.environ.get("RADIO_CPU_THREADS", "2")), local_files_only=True)
    result = model.transcribe(audio, batch_size=2, language=primary, task="transcribe")
    if result["language"] not in {"es", "en"}:
        result = model.transcribe(audio, batch_size=2, language="es", task="transcribe")
    if mixed:
        # A second pass gives reviewers candidates from the other vocabulary.
        alternate = model.transcribe(audio, batch_size=2, language="en", task="transcribe")
        results = [result, alternate]
    else:
        results = [result]
    del model

    def align(transcription):
        detected = transcription["language"]
        if detected not in {"en", "es"}:
            return []
        model_a, metadata = whisperx.load_align_model(language_code=detected, device="cpu")
        aligned = whisperx.align(transcription["segments"], model_a, metadata, audio, "cpu",
                                 return_char_alignments=False)
        words = []
        for word in aligned.get("word_segments", []):
            start, end = word.get("start"), word.get("end")
            if start is not None and end is not None and 0 <= start < end <= duration + 0.01:
                words.append({"text": word["word"].strip()[:120], "start": round(start, 3),
                              "end": round(min(duration, end), 3),
                              "score": float(word["score"]) if word.get("score") is not None else None})
        return words

    return [align(transcription) for transcription in results]


def transcribe(folder, language, dictionary):
    import numpy as np
    from sanitune.detector import load_wordlist
    from scipy.signal import resample_poly

    with np.load(folder / "stems.npz", allow_pickle=False) as stems:
        rate = int(stems["rate"])
        audio = resample_poly(stems["vocals"].mean(axis=1), 16000, rate).astype(np.float32)
    duration = len(audio) / 16000
    primary = None if language == "auto" else ("es" if language == "mixed" else language)
    mode = os.environ.get("RADIO_TRANSCRIBER", "faster-whisper" if platform.machine() in {"aarch64", "arm64"} else "whisperx")
    if mode not in {"whisperx", "faster-whisper"}:
        raise ValueError("Motor de transcripción inválido.")
    transcriber = faster_words if mode == "faster-whisper" else whisperx_words
    aligned_passes = transcriber(audio, primary, duration, language == "mixed")
    defaults = load_wordlist("es") | load_wordlist("en")
    candidates = []
    for words in aligned_passes:
        for candidate in suggest(words, dictionary, defaults):
            if not any(tokens(x["text"]) == tokens(candidate["text"])
                       and min(x["end"], candidate["end"]) > max(x["start"], candidate["start"]) for x in candidates):
                candidates.append(candidate)
    return {"duration": duration, "words": aligned_passes[0][:8000],
            "candidates": sorted(candidates, key=lambda x: x["start"])[:500]}


def apply_intervals(original, instrumental, rate, intervals, mode):
    """Blend locally from the original mix to the instrumental or the bleep mix."""
    import numpy as np

    merged = []
    for start, end in sorted((max(0, round(x["start"] * rate)), min(len(original), round(x["end"] * rate)))
                             for x in intervals if x["selected"]):
        if start >= end:
            continue
        if merged and start <= merged[-1][1] + round(rate * 0.02):
            merged[-1][1] = max(merged[-1][1], end)
        else:
            merged.append([start, end])
    mixed = original.copy()
    for start, end in merged:
        dry = instrumental[start:end].copy()
        if mode == "bleep":
            tone = 0.15 * np.sin(2 * math.pi * 1000 * np.arange(end - start) / rate)
            fade = min(round(rate * 0.008), (end - start) // 2)
            if fade:
                tone[:fade] *= np.linspace(0, 1, fade)
                tone[-fade:] *= np.linspace(1, 0, fade)
            dry += tone[:, None]
        mixed[start:end] = np.clip(dry, -1, 1)
        for after in (False, True):
            length = min(round(rate * 0.012), len(original) - end if after else start)
            if length:
                span = slice(end, end + length) if after else slice(start - length, start)
                weight = np.linspace(1 if after else 0, 0 if after else 1, length)[:, None]
                mixed[span] = np.clip(original[span] * (1 - weight) + instrumental[span] * weight, -1, 1)
    return mixed


def render(folder, destination, intervals, mode):
    import numpy as np
    import soundfile as sf

    with np.load(folder / "stems.npz", allow_pickle=False) as stems:
        rate = int(stems["rate"])
        audio = apply_intervals(stems["original"], stems["instrumental"], rate, intervals, mode)
    wave = destination.with_suffix(".wav")
    try:
        sf.write(wave, audio, rate, subtype="FLOAT")
        subprocess.run(["ffmpeg", "-nostdin", "-loglevel", "error", "-y", "-i", str(wave),
                        "-codec:a", "libmp3lame", "-q:a", "2", str(destination)],
                       check=True, timeout=90)
    finally:
        wave.unlink(missing_ok=True)


def main():
    parent = os.environ.get("RADIO_WORKER_PID")
    if parent and sys.platform.startswith("linux"):
        # Do not leave an inference subprocess writing checkpoints after a hard worker stop.
        libc = ctypes.CDLL(None, use_errno=True)
        if libc.prctl(1, signal.SIGKILL, 0, 0, 0) != 0 or os.getppid() != int(parent):
            raise SystemExit("No se pudo comprobar el proceso de la cola.")
    parser = argparse.ArgumentParser()
    parser.add_argument("task", choices=["separate", "transcribe", "render"])
    parser.add_argument("folder", type=Path)
    parser.add_argument("payload", type=Path)
    args = parser.parse_args()
    payload = json.loads(args.payload.read_text())
    if args.task == "separate":
        separate(Path(payload["source"]), args.folder)
    elif args.task == "transcribe":
        result = transcribe(args.folder, payload["language"], payload["dictionary"])
        (args.folder / "transcript.json").write_text(json.dumps(result, ensure_ascii=False, allow_nan=False))
    else:
        render(args.folder, args.folder / "clean.mp3", payload["intervals"], payload["mode"])


if __name__ == "__main__":
    main()
