"""Leer y escribir la malla de alturas que genera terrain_to_roblox.py, y utilidades sobre ella.

osm_to_roblox.py la usa para:
  - saber a qué distancia del mar está cada punto (la ciudad se concentra en la costa),
  - trazar carreteras nuevas por el relieve (camino al mirador, con curvas),
  - aplanar el terreno bajo las calles para que ninguna colina asome encima del asfalto.
"""

from __future__ import annotations

import heapq
import json
import math
import re
from pathlib import Path

from terrain_to_roblox import ALPHABET, CHARS_PER_MODULE, OFFSET, QUANTUM, encode


class Grid:
    def __init__(self, folder: Path):
        self.folder = folder
        text = (folder / "TerrainInfo.luau").read_text(encoding="utf-8")
        self.info = json.loads(re.search(r"\[==\[(.*)\]==\]", text, re.S).group(1))
        data = "".join(
            re.search(r'"(.*)"', (folder / f"Heights_{n}.luau").read_text(encoding="utf-8")).group(1)
            for n in range(1, self.info["parts"] + 1)
        )
        index = {c: i for i, c in enumerate(ALPHABET)}
        self.nx, self.nz = self.info["nx"], self.info["nz"]
        self.cell = self.info["cell"]
        self.ox, self.oz = self.info["originX"], self.info["originZ"]
        self.h = [(index[data[2 * k]] * 64 + index[data[2 * k + 1]]) * QUANTUM + OFFSET for k in range(self.nx * self.nz)]
        self._sea_dist: list[float] | None = None

    @classmethod
    def load(cls, folder: Path) -> "Grid | None":
        return cls(folder) if (folder / "TerrainInfo.luau").exists() else None

    def save(self) -> None:
        text = "".join(encode(v) for v in self.h)
        parts = [text[i : i + CHARS_PER_MODULE] for i in range(0, len(text), CHARS_PER_MODULE)]
        for old in self.folder.glob("Heights_*.luau"):
            old.unlink()
        for n, part in enumerate(parts, 1):
            (self.folder / f"Heights_{n}.luau").write_text(
                "-- Generado por tools/terrain_to_roblox.py (calles aplanadas por osm_to_roblox.py). No editar a mano.\n"
                f'return "{part}"\n',
                encoding="utf-8",
            )
        self.info["parts"] = len(parts)
        self.info["roadsGraded"] = True
        (self.folder / "TerrainInfo.luau").write_text(
            "-- Generado por tools/terrain_to_roblox.py. No editar a mano.\n"
            f"return [==[{json.dumps(self.info, separators=(',', ':'))}]==]\n",
            encoding="utf-8",
        )

    def ij(self, x: float, z: float) -> tuple[int, int]:
        return round((x - self.ox) / self.cell), round((z - self.oz) / self.cell)

    def xz(self, i: int, k: int) -> tuple[float, float]:
        return self.ox + i * self.cell, self.oz + k * self.cell

    def at(self, x: float, z: float) -> float:
        fx = min(max((x - self.ox) / self.cell, 0), self.nx - 1.001)
        fz = min(max((z - self.oz) / self.cell, 0), self.nz - 1.001)
        i, k = int(fx), int(fz)
        u, v = fx - i, fz - k
        r = k * self.nx + i
        h = self.h
        return (h[r] * (1 - u) + h[r + 1] * u) * (1 - v) + (h[r + self.nx] * (1 - u) + h[r + self.nx + 1] * u) * v

    def sea_distance(self, x: float, z: float) -> float:
        """Distancia aproximada (studs) al agua más cercana (transformada de distancia en dos pasadas)."""
        if self._sea_dist is None:
            nx, nz, c = self.nx, self.nz, self.cell
            d = [0.0 if v <= 0 else math.inf for v in self.h]
            diag = c * math.sqrt(2)
            for k in range(nz):
                for i in range(nx):
                    r = k * nx + i
                    if i > 0:
                        d[r] = min(d[r], d[r - 1] + c)
                    if k > 0:
                        d[r] = min(d[r], d[r - nx] + c)
                        if i > 0:
                            d[r] = min(d[r], d[r - nx - 1] + diag)
                        if i < nx - 1:
                            d[r] = min(d[r], d[r - nx + 1] + diag)
            for k in range(nz - 1, -1, -1):
                for i in range(nx - 1, -1, -1):
                    r = k * nx + i
                    if i < nx - 1:
                        d[r] = min(d[r], d[r + 1] + c)
                    if k < nz - 1:
                        d[r] = min(d[r], d[r + nx] + c)
                        if i < nx - 1:
                            d[r] = min(d[r], d[r + nx + 1] + diag)
                        if i > 0:
                            d[r] = min(d[r], d[r + nx - 1] + diag)
            self._sea_dist = d
        i, k = self.ij(x, z)
        i, k = min(max(i, 0), self.nx - 1), min(max(k, 0), self.nz - 1)
        return self._sea_dist[k * self.nx + i]

    def route(self, start: tuple[float, float], goal: tuple[float, float], max_grade: float = 0.08):
        """Camino por el relieve que evita cuestas fuertes (sale con curvas, como una carretera de montaña)."""
        nx, nz, c, h = self.nx, self.nz, self.cell, self.h
        s, g = self.ij(*start), self.ij(*goal)
        si, gi = s[1] * nx + s[0], g[1] * nx + g[0]
        steps = [(dx, dz, c * math.hypot(dx, dz)) for dx in (-1, 0, 1) for dz in (-1, 0, 1) if dx or dz]
        best = {si: 0.0}
        prev: dict[int, int] = {}
        todo = [(0.0, si)]
        while todo:
            cost, r = heapq.heappop(todo)
            if r == gi:
                break
            if cost > best.get(r, math.inf):
                continue
            i, k = r % nx, r // nx
            for dx, dz, length in steps:
                a, b = i + dx, k + dz
                if not (0 <= a < nx and 0 <= b < nz):
                    continue
                q = b * nx + a
                if h[q] <= 1:
                    continue  # no cruza el agua
                grade = abs(h[q] - h[r]) / length
                step_cost = length * (1 + (grade / max_grade) ** 2)
                total = cost + step_cost
                if total < best.get(q, math.inf):
                    best[q] = total
                    prev[q] = r
                    heapq.heappush(todo, (total, q))
        if gi not in prev and gi != si:
            return None
        path, r = [gi], gi
        while r != si:
            r = prev[r]
            path.append(r)
        return [self.xz(r % nx, r // nx) for r in reversed(path)]

    def grade_roads(self, roads: list[dict]) -> int:
        """Aplana el terreno bajo las calles con un perfil suave. Devuelve cuántas celdas cambió."""
        c = self.cell
        target: dict[int, tuple[float, float, float]] = {}  # celda -> (distancia al eje, altura, semiancho)
        for road in roads:
            if road.get("b"):
                continue  # los puentes son Parts: el suelo de debajo no se toca
            p = road["p"]
            pts = [(p[j], p[j + 1]) for j in range(0, len(p), 2)]
            dense = densify(pts, 6.0)
            prof = [self.at(x, z) for x, z in dense]
            for _ in range(3):
                prof = smooth(prof, 8)
            half = road["w"] / 2
            reach = half + 24
            for (x, z), y in zip(dense, prof):
                if y <= 1:
                    continue  # tramo sobre el agua (muelle)
                i0, k0 = self.ij(x - reach, z - reach)
                i1, k1 = self.ij(x + reach, z + reach)
                for k in range(max(k0, 0), min(k1, self.nz - 1) + 1):
                    for i in range(max(i0, 0), min(i1, self.nx - 1) + 1):
                        cx, cz = self.xz(i, k)
                        d = math.hypot(cx - x, cz - z)
                        if d > reach:
                            continue
                        r = k * self.nx + i
                        old = target.get(r)
                        if old is None or d - half < old[0] - old[2]:  # manda la calle cuyo borde está más cerca
                            target[r] = (d, y, half)
        for r, (d, y, half) in target.items():
            if self.h[r] <= 0:
                continue
            w = 1.0 if d <= half + c / 2 else max(0.0, 1 - (d - half - c / 2) / 24)
            self.h[r] = y * w + self.h[r] * (1 - w)
        return len(target)


def densify(pts, step: float):
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        n = max(1, math.ceil(math.dist(a, b) / step))
        out += [(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(1, n + 1)]
    return out


def smooth(values: list[float], radius: int) -> list[float]:
    n = len(values)
    if n < 3:
        return values
    acc = [0.0]
    for v in values:
        acc.append(acc[-1] + v)
    out = []
    for j in range(n):
        a, b = max(0, j - radius), min(n, j + radius + 1)
        out.append((acc[b] - acc[a]) / (b - a))
    # los extremos se quedan donde estaban, para empalmar con la calle que cruza
    out[0], out[-1] = values[0], values[-1]
    return out
