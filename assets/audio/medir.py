#!/usr/bin/env python3
"""Mede os arquivos prontos: volume, pico, emenda das músicas e afinação dos sons da Lia.
Recusa (sai com erro) o que passar do limite. Uso: python3 assets/audio/medir.py"""
import json, os, re, subprocess
import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
SR = 44100


def abre(nome):
    p = os.path.join(AQUI, nome)
    canais = int(json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-show_streams", "-of", "json", p]))["streams"][0]["channels"])
    raw = subprocess.check_output(["ffmpeg", "-v", "error", "-i", p, "-f", "f32le", "-ar", str(SR), "-"])
    return np.frombuffer(raw, "<f4").reshape(-1, canais).T.astype(float)


def volume(nome):
    t = subprocess.run(["ffmpeg", "-hide_banner", "-i", os.path.join(AQUI, nome), "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr
    fim = t[t.rindex("Summary"):]
    return tuple(float(re.search(p, fim).group(1)) for p in (r"I:\s+(-?[\d.]+) LUFS", r"LRA:\s+([\d.]+)", r"Peak:\s+(-?[\d.]+) dBFS"))


def altura(x, perto):
    """Frequência mais forte num semitom e meio em volta da esperada."""
    y = x[int(0.01 * SR) :][: int(0.5 * SR)]
    s = np.abs(np.fft.rfft(y * np.hanning(len(y)), 1 << 20))
    f = np.fft.rfftfreq(1 << 20, 1 / SR)
    m = (f > perto / 1.09) & (f < perto * 1.09)
    return f[m][np.argmax(s[m])]


mapa = open(os.path.join(AQUI, "../../src/client/Controllers/SoundMap.luau")).read()
trechos = {n: (float(a), float(b)) for n, a, b in re.findall(r"(\w+) = \{ ([\d.]+), ([\d.]+) \}", mapa)}

def main():
    print("música        KB   volta   LUFS   LRA   pico   emenda (salto / passo comum)   sobra x fim")
    vols = []
    for nome in ("entrada", "acampamento", "fase", "chefe"):
        x, (a, b) = abre(nome + ".ogg"), trechos[nome]
        lufs, lra, pico = volume(nome + ".ogg")
        i, j = int(round(a * SR)), int(round(b * SR))
        passo = np.sqrt(np.mean(np.diff(x) ** 2))
        salto = np.max(np.abs(x[:, i] - x[:, j - 1]))
        # o meio segundo antes do começo tem que ser igual ao fim, e o depois do fim, ao começo
        n = i - 200
        erro = lambda p, q: np.sqrt(np.mean((p - q) ** 2) / np.mean(q**2))
        dif = max(erro(x[:, i - n : i], x[:, j - n : j]), erro(x[:, j : j + n], x[:, i : i + n]))
        kb = os.path.getsize(os.path.join(AQUI, nome + ".ogg")) / 1024
        print(f"{nome:12}{kb:5.0f} {b - a:7.2f} {lufs:6.1f} {lra:5.1f} {pico:6.1f}   {salto:.4f} / {passo:.4f} = {salto / passo:4.1f}              {dif:.3f}")
        assert pico < -1 and salto < 6 * passo and dif < 0.2, nome
        vols.append(lufs)
    assert max(vols) - min(vols) < 4

    x = abre("efeitos.ogg")[0]
    print(f"\nefeitos.ogg: {os.path.getsize(os.path.join(AQUI, 'efeitos.ogg')) / 1024:.0f} KB, {len(x) / SR:.1f} s, pico {volume('efeitos.ogg')[2]} dBFS")
    print("efeito            dura   pico dB  força dB  centro Hz")
    for nome, (a, b) in trechos.items():
        if nome in ("entrada", "acampamento", "fase", "chefe"):
            continue
        y = x[int(a * SR) : int(b * SR)]
        n = int(0.06 * SR)
        c = np.cumsum(np.concatenate([y, np.zeros(n)]) ** 2)
        f60 = 10 * np.log10(np.max(c[n:] - c[:-n]) / n)
        s, f = np.abs(np.fft.rfft(y)) ** 2, np.fft.rfftfreq(len(y), 1 / SR)
        pico = 20 * np.log10(np.max(np.abs(y)))
        borda = max(np.max(np.abs(x[int(a * SR) - 2000 : int(a * SR) - 300])), np.max(np.abs(x[int(b * SR) + 300 : int(b * SR) + 2000])))
        print(f"{nome:16}{b - a:6.2f} {pico:8.1f} {f60:9.1f} {np.sum(s * f) / np.sum(s):10.0f}")
        assert pico < -1 and borda < 0.01, (nome, pico, borda)
    print("\nafinação (erro em cents; ré = 0):")
    for nome, hz in (("tom", 587.33), ("corda", 293.66), ("eco", 587.33), ("coro", 293.66)):
        a, b = trechos[nome]
        f = altura(x[int(a * SR) : int(b * SR)], hz)
        cents = 1200 * np.log2(f / hz)
        print(f"  {nome}: {f:.1f} Hz, {cents:+.0f}")
        assert abs(cents) < 12, nome
    print("tudo dentro do limite")


if __name__ == "__main__":
    main()
