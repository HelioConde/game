#!/usr/bin/env python3
"""Cria todo o som do jogo por cálculo: nenhuma gravação e nenhuma melodia de terceiros.

    pip install numpy scipy        (e ffmpeg instalado)
    python3 assets/audio/gerar.py

Escreve, nesta pasta, efeitos.ogg (todos os efeitos numa fila só) e as músicas; em
efeitos/, cada efeito separado; e src/client/Controllers/SoundMap.luau, que diz onde
cada efeito está na fila.

TOM ÚNICO: tudo está em ré maior de cinco notas (ré mi fá# lá si). As notas do combo
da Lia são essas cinco, então combinam com qualquer ponto de qualquer música. O chefe
usa as MESMAS notas com centro em si, que soa menor e tenso. Fora delas só entra o
sol, e só no baixo. `conferir_notas` recusa qualquer outra.
"""
import os, subprocess, sys
import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100
AQUI = os.path.dirname(os.path.abspath(__file__))
MAPA = os.path.join(AQUI, "../../src/client/Controllers/SoundMap.luau")
rng = np.random.default_rng(2026)
PENTA = {2, 4, 6, 9, 11}  # ré mi fá# lá si
SOL = 7

NOMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def nota(s):
    """'F#4' -> número MIDI"""
    n = NOMES[s[0]] + (1 if "#" in s else 0)
    return n + 12 * (int(s[-1]) + 1)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def tempo(d):
    return np.arange(int(d * SR)) / SR


def filtro(x, tipo, f, ordem=2):
    f = np.clip(np.array(f, dtype=float) / (SR / 2), 1e-4, 0.99)
    return sosfilt(butter(ordem, f, tipo, output="sos"), x)


def ruido(d):
    return rng.standard_normal(int(d * SR))


def pontas(x, a=0.002, r=0.01):
    """Entrada e saída suaves: sem isto o som estala."""
    x = x.copy()
    n, m = max(1, int(a * SR)), max(1, int(r * SR))
    x[:n] *= np.linspace(0, 1, n)
    x[-m:] *= np.linspace(1, 0, m) ** 2
    return x


def varre(f1, f2, d, curva=1.0):
    """Seno que desliza de f1 a f2."""
    t = tempo(d)
    f = f1 * (f2 / f1) ** ((t / d) ** curva)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def soma(*partes):
    """Junta sons; cada parte é (som, atraso em segundos, volume)."""
    n = max(len(s) + int(a * SR) for s, a, _ in partes)
    out = np.zeros(n)
    for s, a, v in partes:
        i = int(a * SR)
        out[i : i + len(s)] += s * v
    return out


# ------------------------------------------------------------------ instrumentos


def corda(m, d=1.4, brilho=1.0, ponto=0.22, ar=0.25):
    """Corda dedilhada de harpa: cada harmônico morre no seu tempo."""
    f, t = hz(m), tempo(d)
    out = np.zeros(len(t))
    for k in range(1, 15):
        fk = f * k * np.sqrt(1 + 0.00012 * k * k)
        if fk > 15000:
            break
        a = np.sin(np.pi * k * ponto) / k ** (1.55 - 0.45 * brilho)
        out += a * np.exp(-t * (1.7 + 0.0016 * fk + 0.85 * k)) * np.sin(2 * np.pi * fk * t)
    dedo = filtro(ruido(0.03), "bandpass", [f * 2, min(f * 8, 14000)])
    dedo *= np.exp(-tempo(0.03) * 160)
    out[: len(dedo)] += dedo * ar
    return pontas(out, 0.0015, 0.06)


def sino(m, d=1.8, dureza=1.0):
    f, t = hz(m), tempo(d)
    out = np.zeros(len(t))
    for r, a, q in ((1, 1, 2.2), (2, 0.45, 3.4), (3.01, 0.28 * dureza, 5), (5.4, 0.13 * dureza, 9)):
        if f * r < 15000:
            out += a * np.exp(-t * q) * np.sin(2 * np.pi * f * r * t)
    return pontas(out, 0.002, 0.08)


def sopro(m, d, ar=0.09, vibra=5.2):
    """Flauta macia, com vibrato que entra aos poucos."""
    f, t = hz(m), tempo(d + 0.12)
    v = 1 + 0.0045 * np.sin(2 * np.pi * vibra * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    fase = 2 * np.pi * np.cumsum(f * v) / SR
    out = np.sin(fase) + 0.22 * np.sin(2 * fase) + 0.1 * np.sin(3 * fase) + 0.03 * np.sin(4 * fase)
    out += filtro(ruido(len(t) / SR + 0.001)[: len(t)], "bandpass", [f, min(f * 3, 12000)]) * ar
    env = np.clip(t / 0.05, 0, 1) * np.clip((d + 0.12 - t) / 0.12, 0, 1)
    return out * env


def cama(m, d, ataque=0.8, solta=1.2, brilho=5):
    """Cordas ao fundo: três vozes levemente desafinadas."""
    f, t = hz(m), tempo(d + solta)
    out = np.zeros(len(t))
    for det, fase in ((0.9965, 0.3), (1, 1.1), (1.0038, 2.2)):
        for k in range(1, brilho + 1):
            out += np.sin(2 * np.pi * f * det * k * t + fase * k) / k ** 1.7
    env = np.clip(t / ataque, 0, 1) ** 1.5 * np.clip((d + solta - t) / solta, 0, 1) ** 1.5
    return out * env / 3


def voz(m, d, ataque=0.12, solta=0.4):
    """Coro em 'ah': harmônicos realçados perto de 700 e 1150 Hz."""
    f, t = hz(m), tempo(d + solta)
    out = np.zeros(len(t))
    for j, det in enumerate((0.994, 1.0, 1.007)):
        v = 1 + 0.004 * np.sin(2 * np.pi * (4.7 + j * 0.4) * t + j)
        fase = 2 * np.pi * np.cumsum(f * det * v) / SR
        for k in range(1, 15):
            fk = f * k
            if fk > 5000:
                break
            g = np.exp(-(((fk - 700) / 260) ** 2)) + 0.6 * np.exp(-(((fk - 1150) / 260) ** 2)) + 0.16
            out += g * np.sin(k * fase + j * k) / k ** 0.5
    env = np.clip(t / ataque, 0, 1) * np.clip((d + solta - t) / solta, 0, 1) ** 1.4
    return out * env / 5


def arco(m, d, brilho=9):
    """Cordas curtas e ásperas (chefe)."""
    f, t = hz(m), tempo(d + 0.08)
    out = np.zeros(len(t))
    for det in (0.996, 1.004):
        for k in range(1, brilho + 1):
            out += np.sin(2 * np.pi * f * det * k * t + k) / k ** 1.15
    env = np.clip(t / 0.012, 0, 1) * np.exp(-t * 2.2 / d) * np.clip((d + 0.08 - t) / 0.08, 0, 1)
    return out * env / 2


def baixo(m, d):
    f, t = hz(m), tempo(d + 0.06)
    out = np.sin(2 * np.pi * f * t) + 0.42 * np.sin(4 * np.pi * f * t) + 0.16 * np.sin(6 * np.pi * f * t)
    env = np.clip(t / 0.008, 0, 1) * np.exp(-t * 1.5) * np.clip((d + 0.06 - t) / 0.06, 0, 1)
    return out * env


def bumbo(f=52, d=0.32, forca=1.0):
    t = tempo(d)
    corpo = np.sin(2 * np.pi * np.cumsum(f * (1 + 2.6 * np.exp(-t * 38))) / SR) * np.exp(-t * 11)
    pele = filtro(ruido(d), "lowpass", 1800) * np.exp(-t * 90) * 0.35 * forca
    return pontas(corpo + pele, 0.001, 0.05)


def tambor(f=82, d=0.7):
    t = tempo(d)
    corpo = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.5 * np.exp(-t * 22))) / SR) * np.exp(-t * 6.5)
    corpo += 0.4 * np.sin(2 * np.pi * f * 1.59 * t) * np.exp(-t * 11)
    pele = filtro(ruido(d), "bandpass", [150, 2200]) * np.exp(-t * 45) * 0.5
    return pontas(corpo + pele, 0.001, 0.08)


def chocalho(d=0.07, f=6500):
    return pontas(filtro(ruido(d), "highpass", f) * np.exp(-tempo(d) * 55), 0.004, 0.02)


def palma(d=0.18):
    t = tempo(d)
    x = filtro(ruido(d), "bandpass", [900, 4200])
    env = sum(np.exp(-np.clip(t - a, 0, 9) * 60) * (t >= a) for a in (0, 0.011, 0.024))
    return pontas(x * env * 0.6, 0.001, 0.04)


def madeira(f=900, d=0.09):
    t = tempo(d)
    return pontas((np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.7 * t)) * np.exp(-t * 60), 0.001, 0.02)


# ----------------------------------------------------------------------- efeitos


def bolha(f1, f2, d):
    return varre(f1, f2, d) * np.exp(-tempo(d) * 5 / d)


def rosnado(f, d, treme=27, aspero=1.0):
    """Voz grave de bicho: som áspero que treme, com sopro."""
    t = tempo(d)
    queda = f * (1.15 - 0.4 * t / d)
    fase = 2 * np.pi * np.cumsum(queda * (1 + 0.03 * np.sin(2 * np.pi * 7 * t))) / SR
    x = sum(np.sin(k * fase) / k ** 0.8 for k in range(1, 22))
    x *= 1 - 0.55 * aspero * (0.5 + 0.5 * np.sin(2 * np.pi * treme * t + 2 * np.sin(2 * np.pi * 3 * t)))
    x = np.tanh(x * 0.7)
    corpo = filtro(x, "bandpass", [f * 1.5, f * 9]) + 0.6 * filtro(x, "lowpass", f * 3)
    corpo += filtro(ruido(d), "bandpass", [f * 5, f * 18]) * 0.25
    return corpo * np.clip(t / 0.05, 0, 1) * np.clip((d - t) / (d * 0.55), 0, 1)


def vento(f1, f2, d, largo=0.6, pico=0.35):
    """Sopro que passa: ruído numa faixa que desliza."""
    n, t = int(d * SR), tempo(d)
    x, out, passo = ruido(d + 0.1), np.zeros(n), 512
    janela = np.hanning(passo * 2)
    for i in range(0, n, passo):
        f = f1 * (f2 / f1) ** (i / n)
        trecho = filtro(x[i : i + passo * 2], "bandpass", [f * (1 - largo / 2), f * (1 + largo)])
        fim = min(n, i + passo * 2)
        out[i:fim] += (trecho * janela[: len(trecho)])[: fim - i]
    env = np.minimum(t / (d * pico), (d - t) / (d * (1 - pico)))
    return out * np.clip(env, 0, 1) ** 1.3


def sala(x, d=0.5, quanto=0.2, claro=5000):
    """Eco curto de clareira."""
    t = tempo(d)
    r = filtro(ruido(d), "lowpass", claro) * np.exp(-t * 6.5 / d)
    r /= np.sqrt(np.sum(r**2))
    n = len(x) + len(r)
    y = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(r, n), n)
    seco = np.concatenate([x, np.zeros(len(y) - len(x))])
    return pontas(seco + y * quanto, 0.0005, 0.1)


def N(*nomes):
    return [nota(n) for n in nomes]


def arpejo(notas, passo, som=corda, d=1.2, sobe=0.0):
    return soma(*[(som(m, d), i * passo, 0.8 + sobe * i) for i, m in enumerate(notas)])


def fazer_efeitos():
    e = {}
    D4, D5 = nota("D4"), nota("D5")
    # --- Lia: a corda vibra e vira flecha. "tom", "corda", "eco" e "coro" são ré, e o
    #     jogo muda a velocidade para tocar as outras notas da escala.
    e["tom"] = soma((corda(D5, 0.8, 1.1, ar=0.1), 0, 1), (sino(D5, 0.8, 0.5), 0, 0.35))
    fio = vento(1800, 5200, 0.14, pico=0.15)
    e["corda"] = soma((corda(D4, 0.55, 1.2, 0.13, 0.5), 0, 1), (corda(D4 + 12, 0.35, 1), 0, 0.3), (fio, 0.005, 0.5))
    e["corda_forte"] = sala(
        soma(
            (corda(D4 - 12, 1.1, 1.3, 0.1, 0.6), 0, 1),
            (corda(D4, 1.0, 1.2), 0.008, 0.7),
            (corda(D4 + 7, 0.9, 1.1), 0.016, 0.5),
            (vento(900, 6000, 0.3, pico=0.12), 0, 0.8),
        ),
        0.5, 0.18,
    )
    t = tempo(0.22)
    toque = np.sin(2 * np.pi * hz(D5) * t) * np.exp(-t * 26) + 0.4 * np.sin(2 * np.pi * hz(D5 + 12) * t) * np.exp(-t * 40)
    e["flecha"] = soma((toque, 0, 0.7), (madeira(420, 0.07), 0, 0.7), (chocalho(0.05, 3000), 0, 0.35))
    e["flecha_forte"] = soma((bumbo(95, 0.22), 0, 0.9), (toque, 0, 0.7), (chocalho(0.09, 2200), 0, 0.5), (sino(D5 + 7, 0.4), 0.01, 0.25))
    e["eco"] = sala(soma((sino(D5, 0.6, 0.4), 0, 0.8), (sopro(D5, 0.12, 0.2), 0, 0.4)), 0.4, 0.3)
    e["onda_vai"] = soma((vento(300, 2600, 0.7, pico=0.25), 0, 1), (arpejo(N("D4", "A4", "D5"), 0.05, corda, 0.6), 0, 0.5), (bumbo(70, 0.3), 0, 0.4))
    e["onda_volta"] = soma((vento(2600, 320, 0.75, pico=0.65), 0, 1), (arpejo(N("D5", "A4", "D4"), 0.06, corda, 0.6), 0.12, 0.45))
    e["coro"] = soma((voz(D4, 0.5, 0.03, 0.5), 0, 0.8), (voz(D4 + 12, 0.4, 0.03, 0.4), 0, 0.35), (corda(D4, 0.9), 0, 0.4))
    e["esquiva"] = sala(soma((vento(1200, 7000, 0.22, pico=0.3), 0, 0.6), (arpejo(N("A5", "B5", "D6"), 0.045, sino, 0.7), 0.03, 0.6)), 0.4, 0.2)
    e["carregou"] = arpejo(N("A4", "D5"), 0.05, corda, 0.5)
    e["corrida"] = vento(500, 2400, 0.24, pico=0.25)
    e["pulo"] = soma((varre(260, 560, 0.13) * np.exp(-tempo(0.13) * 14), 0, 0.5), (vento(600, 1800, 0.16, pico=0.2), 0, 0.7))
    e["queda"] = soma((bumbo(75, 0.14), 0, 0.7), (filtro(ruido(0.09), "bandpass", [300, 2200]) * np.exp(-tempo(0.09) * 45), 0, 0.5))
    e["chute"] = soma((vento(500, 1900, 0.12, pico=0.5), 0, 0.6), (bumbo(88, 0.2), 0.045, 1), (madeira(300, 0.07), 0.045, 0.5))
    e["dor"] = soma((bumbo(62, 0.26), 0, 1), (arco(nota("B3"), 0.16), 0, 0.45), (arco(nota("A3"), 0.2), 0.07, 0.35), (filtro(ruido(0.12), "bandpass", [400, 3000]) * np.exp(-tempo(0.12) * 35), 0, 0.5))
    # --- monstros
    e["geleca_dor"] = bolha(330, 620, 0.13)
    e["geleca_morte"] = soma((bolha(300, 900, 0.16), 0, 0.8), (bolha(420, 1300, 0.12), 0.09, 0.6), (bolha(600, 1700, 0.1), 0.16, 0.45), (filtro(ruido(0.2), "bandpass", [500, 2500]) * np.exp(-tempo(0.2) * 22), 0, 0.4))
    poeira = lambda d: filtro(ruido(d), "bandpass", [1500, 7000]) * np.clip(tempo(d) / 0.02, 0, 1) * np.exp(-tempo(d) * 9)
    e["cogumelo_dor"] = soma((madeira(210, 0.1), 0, 1), (varre(240, 170, 0.12) * np.exp(-tempo(0.12) * 16), 0, 0.7))
    e["cogumelo_morte"] = soma((varre(260, 90, 0.26) * np.exp(-tempo(0.26) * 9), 0, 0.9), (poeira(0.4), 0.05, 0.5))
    e["guaxinim_dor"] = rosnado(330, 0.15, 45, 0.6)
    e["guaxinim_morte"] = soma((rosnado(420, 0.28, 38, 0.6), 0, 0.8), (madeira(520, 0.08), 0.16, 0.6), (madeira(700, 0.08), 0.23, 0.5))
    e["chefe_dor"] = soma((madeira(130, 0.16), 0, 1), (rosnado(75, 0.22, 24), 0, 0.5))
    estalos = [(madeira(rng.uniform(160, 700), 0.1), a, rng.uniform(0.3, 0.8)) for a in np.sort(rng.uniform(0, 1.3, 16))]
    e["chefe_morte"] = sala(soma((rosnado(70, 1.7, 15), 0, 0.9), (tambor(55, 1.0), 1.25, 1.2), *estalos), 0.8, 0.25, 2500)
    e["arremesso"] = vento(700, 1500, 0.18, pico=0.4)
    e["aviso"] = soma((madeira(740, 0.07), 0, 1), (madeira(740, 0.07), 0.09, 1), (arco(nota("B3"), 0.12), 0, 0.3))
    e["armadura"] = soma((sino(nota("F#5"), 0.4, 2.2), 0, 0.7), (madeira(1200, 0.06), 0, 0.7))
    e["pancada"] = sala(soma((tambor(48, 0.8), 0, 1.2), (filtro(ruido(0.4), "lowpass", 1600) * np.exp(-tempo(0.4) * 11), 0, 1.2), (madeira(190, 0.12), 0, 1)), 0.6, 0.2, 1500)
    e["rugido"] = sala(soma((rosnado(92, 1.3, 21), 0, 1), (rosnado(61, 1.4, 17), 0.03, 0.6)), 0.8, 0.25, 3000)
    subida = [(madeira(200 + i * 45, 0.09), i * 0.035, 0.5) for i in range(12)]
    e["raizes"] = soma((filtro(ruido(0.6), "lowpass", 500) * np.clip(tempo(0.6) / 0.3, 0, 1) * np.exp(-tempo(0.6) * 2), 0, 1.4), (tambor(60, 0.5), 0.02, 0.8), *subida)
    # --- telas e prêmios
    e["bau"] = sala(soma((madeira(170, 0.14), 0, 1), (rosnado(150, 0.3, 60, 0.9), 0.04, 0.12), (arpejo(N("D5", "F#5", "A5", "B5", "D6"), 0.055, sino, 0.9), 0.24, 0.45)), 0.5, 0.2)
    e["raridade"] = sala(arpejo(N("D4", "A4", "D5", "F#5", "A5", "B5", "D6"), 0.05, corda, 1.3, 0.05), 0.7, 0.25)
    e["equipar"] = soma((filtro(ruido(0.12), "bandpass", [800, 4000]) * np.exp(-tempo(0.12) * 30), 0, 0.5), (sino(nota("A5"), 0.35, 1.5), 0.05, 0.5), (madeira(500, 0.06), 0.05, 0.6))
    e["nivel"] = sala(soma((arpejo(N("D4", "E4", "F#4", "A4", "B4", "D5"), 0.07, corda, 1.3, 0.05), 0, 0.8), (cama(D4, 0.5, 0.1, 0.5), 0.35, 0.5), (cama(nota("A4"), 0.5, 0.1, 0.5), 0.35, 0.4), (sino(nota("D6"), 0.9), 0.42, 0.5)), 0.7, 0.25)
    tema = [("D5", 0, 0.2), ("D5", 0.22, 0.1), ("E5", 0.33, 0.1), ("F#5", 0.44, 0.3), ("A5", 0.77, 0.3), ("B5", 1.1, 0.2), ("D6", 1.32, 1.1)]
    metal = [(soma((sopro(nota(n), d, 0.03), 0, 0.6), (arco(nota(n) - 12, d + 0.1), 0, 0.5)), a, 0.8) for n, a, d in tema]
    acorde = [(cama(nota(n), 1.0, 0.05, 0.8, 7), 1.32, 0.5) for n in ("D3", "A3", "F#4", "A4", "D5")]
    batidas = [(tambor(82, 0.6), a, 0.7) for a in (0, 0.44, 0.77, 1.32)]
    e["vitoria"] = sala(soma(*metal, *acorde, *batidas, (arpejo(N("D4", "A4", "D5", "F#5", "A5", "D6"), 0.05, corda, 1.4), 1.32, 0.4)), 0.8, 0.25)
    e["derrota"] = sala(arpejo(N("B4", "A4", "F#4", "E4", "D4"), 0.2, corda, 1.4), 0.7, 0.25)
    e["caminho"] = sala(arpejo(N("A4", "D5", "E5", "A5"), 0.08, corda, 0.9), 0.5, 0.2)
    e["cura"] = sala(soma((arpejo(N("F#5", "A5", "D6"), 0.07, sino, 0.8), 0, 0.6), (cama(nota("D5"), 0.2, 0.1, 0.4), 0, 0.3)), 0.5, 0.2)
    e["clique"] = soma((madeira(1050, 0.04), 0, 0.7), (corda(nota("D6"), 0.14), 0, 0.5))
    e["voltar"] = soma((madeira(700, 0.05), 0, 0.7), (corda(nota("A5"), 0.14), 0, 0.5))
    return e


# ----------------------------------------------------------------------- músicas


class Faixa:
    """Volta contínua: o que passa do fim entra no começo, inclusive a reverberação."""

    def __init__(self, nome, bpm, compassos):
        self.nome, self.beat, self.compassos = nome, 60 / bpm, compassos
        self.n = int(round(compassos * 4 * self.beat * SR))
        self.seco, self.molhado = np.zeros((2, self.n)), np.zeros((2, self.n))
        self.notas, self.prontas = [], {}
        self.baixo_max = nota("G3")

    def poe(self, som, tempo_, vol, pan=0.0, eco=0.3):
        i = int(round(tempo_ * self.beat * SR)) % self.n
        while len(som):  # em pedaços, dando a volta
            parte, som = som[: self.n - i], som[self.n - i :]
            for canal, g in enumerate((np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4))):
                self.seco[canal, i : i + len(parte)] += parte * vol * g
                self.molhado[canal, i : i + len(parte)] += parte * vol * g * eco
            i = 0

    def toca(self, inst, m, tempo_, dur, vol, pan=0.0, eco=0.3, **kw):
        m = nota(m) if isinstance(m, str) else m
        self.notas.append((tempo_, m))
        chave = (inst.__name__, m, round(dur, 3), tuple(sorted(kw.items())))
        if chave not in self.prontas:
            self.prontas[chave] = inst(m, dur * self.beat, **kw)
        self.poe(self.prontas[chave], tempo_, vol, pan, eco)

    def conferir_notas(self):
        for quando, m in self.notas:
            ok = m % 12 in PENTA or (m % 12 == SOL and m <= self.baixo_max)
            assert ok, f"{self.nome}: nota {m} no tempo {quando} foge da escala"

    def mixa(self, sala_s, brilho=6000, alvo=0.95):
        r = np.random.default_rng(7)
        out = np.zeros((2, self.n))
        for c in range(2):
            t = np.arange(int(sala_s * SR)) / SR
            imp = r.standard_normal(len(t)) * np.exp(-6.9 * t / sala_s) * np.clip(t / 0.012, 0, 1)
            imp = filtro(imp, "bandpass", [180, brilho])
            imp /= np.sqrt(np.sum(imp**2))
            h = np.zeros(self.n)
            h[: len(imp)] = imp
            eco = np.fft.irfft(np.fft.rfft(self.molhado[c]) * np.fft.rfft(h), self.n)
            x = np.fft.rfft(self.seco[c] + eco)
            f = np.fft.rfftfreq(self.n, 1 / SR)
            x *= 1 / np.sqrt(1 + (32 / np.maximum(f, 1e-6)) ** 4)  # tira o que fica abaixo de 32 Hz
            x *= 1 / np.sqrt(1 + (f / 13500) ** 6)
            # menos grave e mais brilho: caixa de celular quase não toca abaixo de 300 Hz
            db = np.interp(np.log2(np.maximum(f, 20)), np.log2([20, 60, 130, 300, 1000, 3000, 7000, 14000]), [-7, -5.5, -4, 0, 1.5, 7, 11, 11])
            x *= 10 ** (db / 20)
            out[c] = np.fft.irfft(x, self.n)
        out /= np.sqrt(np.mean(out**2)) / 0.1
        return np.tanh(out * 1.1) * alvo


def viola(m, d, **kw):
    return corda(m, max(d, 1.3), 1.5, 0.16, 0.4, **kw)


def campainha(m, d):
    return sino(m, max(d, 1.6), 0.6)


# Tema da Lia: a corda vazia, a nota que sobe e a flecha que nasce. (nota, tempo, duração)
TEMA = [("D5", 0, 1), ("E5", 1, 0.5), ("F#5", 1.5, 1.5), ("A5", 3, 1), ("B5", 4, 1.5), ("A5", 5.5, 0.5), ("F#5", 6, 2)]
RESPOSTA = [("E5", 0, 1), ("F#5", 1, 0.5), ("E5", 1.5, 1), ("D5", 2.5, 0.5), ("B4", 3, 1), ("A4", 4, 1), ("B4", 5, 1), ("D5", 6, 2)]


def canta(f, inst, frase, inicio, vol, oitava=0, pan=0.0, eco=0.45, **kw):
    for n, t, d in frase:
        f.toca(inst, nota(n) + 12 * oitava, inicio + t, d, vol, pan, eco, **kw)


def entrada():
    f = Faixa("entrada", 60, 12)
    acordes = [("D2", "A2", "D4 F#4 A4 E5"), ("B1", "F#2", "D4 F#4 A4 B4"), ("G1", "D2", "D4 A4 B4 E5"),
               ("D2", "A2", "F#4 A4 D5 E5"), ("B1", "F#2", "D4 F#4 B4 A4"), ("A1", "E2", "E4 A4 B4 D5")]
    for i, (b, q, voz_) in enumerate(acordes):
        t0 = i * 8
        f.toca(cama, b, t0, 8, 0.32, 0, 0.3, ataque=1.4, solta=2.4)
        f.toca(cama, q, t0, 8, 0.2, 0, 0.3, ataque=1.4, solta=2.4)
        for j, n in enumerate(voz_.split()):
            f.toca(cama, n, t0, 8, 0.1, (j - 1.5) * 0.45, 0.6, ataque=2, solta=2.6)
            f.toca(viola, n, t0 + j * 0.75, 2, 0.24, (j - 1.5) * 0.3, 0.6)
            f.toca(viola, nota(n) + 12, t0 + 4 + (3 - j) * 0.75, 2, 0.13, (1.5 - j) * 0.3, 0.7)
    r = np.random.default_rng(11)
    for i in range(15):  # estrelas
        n = r.choice(N("D6", "E6", "F#6", "A6", "B6"))
        f.toca(campainha, int(n), i * 3.2 + r.choice([0, 0.5, 1]), 2, 0.05, r.uniform(-0.8, 0.8), 1)
    canta(f, sopro, TEMA, 16, 0.2, 0, 0.05, 0.7)
    canta(f, sopro, RESPOSTA, 24, 0.18, 0, 0.05, 0.7)
    return f, 3.4, 4500


def acampamento():
    f = Faixa("acampamento", 88, 16)
    prog = [("D", "D3 A3 D4 F#4 A4"), ("B", "B2 F#3 B3 D4 F#4"), ("G", "D3 A3 B3 D4 A4"), ("A", "A2 E3 A3 B3 E4"),
            ("D", "D3 A3 D4 F#4 A4"), ("E", "E3 B3 D4 E4 B4"), ("G", "D3 B3 D4 E4 B4"), ("A", "A2 E3 A3 B3 E4")]
    raiz = {"D": "D2", "B": "B1", "G": "G1", "A": "A1", "E": "E2"}
    for c in range(16):
        nome, voz_ = prog[c % 8]
        ns, t0 = N(*voz_.split()), c * 4
        ordem = [0, 2, 3, 4, 3, 2, 1, 2] if c % 2 == 0 else [0, 1, 3, 2, 4, 3, 2, 1]
        for i, k in enumerate(ordem):
            f.toca(viola, ns[k], t0 + i * 0.5, 1.6, 0.3 if i % 4 == 0 else 0.22, (k - 2) * 0.22, 0.35)
        f.toca(baixo, raiz[nome], t0, 2.4, 0.42, 0, 0.1)
        f.toca(baixo, raiz[nome], t0 + 2.5, 1.2, 0.26, 0, 0.1)
        for j, n in enumerate(ns[2:]):
            f.toca(cama, n, t0, 4, 0.055, (j - 1) * 0.5, 0.5)
        f.poe(tambor(98, 0.4), t0, 0.16, 0, 0.25)
        f.poe(tambor(130, 0.25), t0 + 2.5, 0.09, 0.15, 0.25)
        for i in range(8):
            f.poe(chocalho(0.06, 7000), t0 + i * 0.5, 0.1 if i % 2 else 0.055, -0.35, 0.2)
    canta(f, sopro, TEMA, 16, 0.17)
    canta(f, sopro, RESPOSTA, 24, 0.17)
    canta(f, sopro, TEMA, 48, 0.17)
    canta(f, sopro, RESPOSTA, 56, 0.17)
    canta(f, campainha, RESPOSTA, 40, 0.07, 1, 0.4, 0.8)
    return f, 1.8, 6500


def fase():
    f = Faixa("fase", 126, 24)
    prog = [("D", "D4 F#4 A4 D5"), ("D", "D4 F#4 A4 E5"), ("B", "D4 F#4 B4 D5"), ("B", "D4 F#4 B4 E5"),
            ("G", "D4 A4 B4 D5"), ("G", "D4 A4 B4 E5"), ("A", "E4 A4 B4 E5"), ("A", "E4 A4 B4 D5")]
    raiz = {"D": "D2", "B": "B1", "G": "G1", "A": "A1"}
    for c in range(24):
        nome, voz_ = prog[c % 8]
        ns, t0, parte = N(*voz_.split()), c * 4, c // 8
        for i in range(16):  # harpa corrida
            k = [0, 2, 1, 3, 2, 1, 3, 2][i % 8]
            f.toca(viola, ns[k], t0 + i * 0.25, 0.8, 0.17 if i % 4 == 0 else 0.11, 0.35 * (-1) ** i, 0.25)
        for i, d in ((0, 0.75), (1.5, 0.5), (2, 0.75), (3, 0.5), (3.5, 0.5)):
            oit = 12 if i == 3 else 0
            f.toca(baixo, nota(raiz[nome]) + oit, t0 + i, d, 0.4, 0, 0.05)
        f.poe(bumbo(54, 0.3), t0, 0.5, 0, 0.05)
        f.poe(bumbo(54, 0.3), t0 + 2, 0.45, 0, 0.05)
        if parte > 0:
            f.poe(bumbo(54, 0.25), t0 + 1.5, 0.28, 0, 0.05)
        for b in (1, 3):
            f.poe(palma(), t0 + b, 0.17, 0.05, 0.3)
        for i in range(8):
            f.poe(chocalho(0.05, 7500), t0 + i * 0.5, 0.13 if i % 2 else 0.07, -0.3, 0.1)
        if c % 8 == 7:  # virada
            for i in range(6):
                f.poe(tambor(150 - i * 14, 0.35), t0 + 2.5 + i * 0.25, 0.2 + i * 0.02, -0.4 + i * 0.16, 0.3)
        for j, n in enumerate(ns[:3]):
            f.toca(cama, n, t0, 4, 0.06 if parte else 0.035, (j - 1) * 0.6, 0.4, ataque=0.3, solta=0.6)
    for rep, (oit, vol) in enumerate(((0, 0.17), (0, 0.17))):
        t0 = 32 + rep * 32
        canta(f, sopro, TEMA, t0, vol, oit, 0.1, 0.35)
        canta(f, sopro, RESPOSTA, t0 + 8, vol, oit, 0.1, 0.35)
        canta(f, sopro, TEMA, t0 + 16, vol, oit, 0.1, 0.35)
        subida = [("B4", 0, 1), ("D5", 1, 1), ("E5", 2, 1), ("F#5", 3, 1), ("A5", 4, 1.5), ("B5", 5.5, 0.5), ("A5", 6, 2)]
        canta(f, sopro, subida, t0 + 24, vol, oit, 0.1, 0.35)
    canta(f, arco, TEMA, 64, 0.1, -1, -0.35, 0.3)
    canta(f, arco, RESPOSTA, 72, 0.1, -1, -0.35, 0.3)
    canta(f, arco, TEMA, 80, 0.1, -1, -0.35, 0.3)
    return f, 1.2, 7000


def chefe():
    f = Faixa("chefe", 144, 24)
    raiz = ["B1", "B1", "G1", "A1", "B1", "D2", "E2", "F#1"]
    voz_ = ["B3 F#4", "B3 F#4", "B3 D4", "A3 E4", "B3 F#4", "A3 F#4", "B3 E4", "B3 F#4"]
    corre = ["B2", "B2", "D3", "B2", "E3", "B2", "F#3", "D3"]
    fim = ["F#2", "F#2", "A2", "F#2", "B2", "F#2", "E3", "D3"]
    for c in range(24):
        t0, k, parte = c * 4, c % 8, c // 8
        for i, n in enumerate(fim if k == 7 else corre):  # cordas graves sem parar
            f.toca(arco, n, t0 + i * 0.5, 0.42, 0.3 if i % 4 == 0 else 0.2, -0.25, 0.15)
            if parte == 2:
                f.toca(arco, nota(n) + 12, t0 + i * 0.5 + 0.25, 0.25, 0.11, 0.3, 0.2)
        f.toca(baixo, raiz[k], t0, 1.6, 0.45, 0, 0.05)
        f.toca(baixo, raiz[k], t0 + 1.5, 0.5, 0.3, 0, 0.05)
        f.toca(baixo, raiz[k], t0 + 2, 1.8, 0.4, 0, 0.05)
        for i, v in ((0, 0.55), (0.75, 0.25), (1.5, 0.4), (2, 0.45), (2.75, 0.25), (3.5, 0.35)):
            f.poe(tambor(68 if i in (0, 2) else 92, 0.6), t0 + i, v, 0.2 if i % 1 else -0.1, 0.25)
        for i in range(16):
            f.poe(chocalho(0.04, 6000), t0 + i * 0.25, 0.1 if i % 4 == 2 else 0.05, 0.4, 0.1)
        if parte:
            f.poe(palma(), t0 + 1, 0.14, 0, 0.35)
            f.poe(palma(), t0 + 3, 0.16, 0, 0.35)
        for j, n in enumerate(voz_[k].split()):
            f.toca(voz, n, t0, 3.6, 0.2 if parte else 0.14, (j - 0.5) * 0.9, 0.6)
        if k in (3, 7):
            for i in range(8):
                f.poe(tambor(110 + i * 6, 0.3), t0 + 2 + i * 0.25, 0.12 + i * 0.03, -0.5 + i * 0.14, 0.3)
    grito = [("B4", 0, 1.5), ("D5", 1.5, 0.5), ("F#5", 2, 2), ("E5", 4, 1), ("D5", 5, 1), ("B4", 6, 2)]
    queda = [("A5", 0, 1), ("F#5", 1, 1), ("E5", 2, 1), ("D5", 3, 1), ("E5", 4, 1.5), ("D5", 5.5, 0.5), ("B4", 6, 2)]
    for t0, frase in ((32, grito), (40, queda), (48, grito), (56, queda), (64, grito), (72, queda), (80, grito), (88, queda)):
        canta(f, arco, frase, t0, 0.24, 0, 0.1, 0.4, brilho=12)
        if t0 >= 64:
            canta(f, sopro, frase, t0, 0.1, 0, -0.2, 0.5)
    return f, 1.6, 5000


# ----------------------------------------------------------------------- arquivos


def grava(caminho, x, q):
    """x em [canais, amostras] ou [amostras]; q é a qualidade do Vorbis."""
    x = np.atleast_2d(x)
    pcm = (np.clip(x.T, -1, 1) * 32767).astype("<i2").tobytes()
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", str(len(x)), "-i", "-",
         "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(q), caminho],
        input=pcm, check=True)


def forca(x):
    """Volume aproximado num celular: o trecho de 60 ms mais forte, sem os graves."""
    y = filtro(np.concatenate([x, np.zeros(SR // 8)]), "highpass", 250)
    n = int(0.06 * SR)
    c = np.cumsum(y**2)
    return np.sqrt(np.max(c[n:] - c[:-n]) / n)


# quanto cada efeito deve soar perto dos outros (1 = normal)
PESO = {"tom": 0.8, "corda": 0.75, "flecha": 0.7, "eco": 0.7, "pulo": 0.55, "corrida": 0.6, "clique": 0.5,
        "voltar": 0.5, "geleca_dor": 0.55, "cogumelo_dor": 0.6, "guaxinim_dor": 0.55, "chefe_dor": 0.7, "arremesso": 0.6,
        "pancada": 1.0, "rugido": 1.2, "raizes": 0.9, "chefe_morte": 1.0, "queda": 0.4, "dor": 0.9, "vitoria": 1.1, "carregou": 0.7, "equipar": 0.7}
FOLGA = 0.15  # silêncio entre um efeito e outro na fila
BORDA = 0.5  # a música guarda meio segundo a mais em cada ponta


def main():
    os.makedirs(os.path.join(AQUI, "efeitos"), exist_ok=True)
    fila, mapa, pos = [np.zeros(int(FOLGA * SR))], [], int(FOLGA * SR)
    for nome, x in fazer_efeitos().items():
        x = x * (0.2 * PESO.get(nome, 1) / forca(x))
        pico = np.max(np.abs(x))
        if pico > 0.84:  # -1,5 dB: arredonda só o que passa
            x = np.tanh(x / 0.84 * 1.05) * 0.84
        x = pontas(x, 0.0005, 0.015)
        grava(os.path.join(AQUI, "efeitos", nome + ".ogg"), x, 4)
        mapa.append((nome, pos / SR, (pos + len(x)) / SR))
        fila += [x, np.zeros(int(FOLGA * SR))]
        pos += len(x) + int(FOLGA * SR)
    grava(os.path.join(AQUI, "efeitos.ogg"), np.concatenate(fila), 5)

    voltas = []
    for faz in (entrada, acampamento, fase, chefe):
        f, sala_s, brilho = faz()
        f.conferir_notas()
        x = f.mixa(sala_s, brilho)
        b = int(BORDA * SR)
        grava(os.path.join(AQUI, f.nome + ".ogg"), np.concatenate([x[:, -b:], x, x[:, :b]], axis=1), 4)
        voltas.append((f.nome, f.n / SR))
        print(f"{f.nome}: volta de {f.n / SR:.3f} s, {len(f.notas)} notas, todas na escala")

    with open(MAPA, "w") as arq:
        w = arq.write
        w("--!strict\n-- Feito por assets/audio/gerar.py. Não edite: rode o script de novo.\n\nreturn {\n")
        w("	-- Trecho de cada efeito dentro de efeitos.ogg, em segundos.\n	effects = {\n")
        for nome, a, b in mapa:
            w(f"		{nome} = {{ {a:.4f}, {b:.4f} }},\n")
        w("	} :: { [string]: { number } },\n")
        w("	-- Parte de cada música que se repete. Sobra meio segundo em cada ponta, então a\n	-- emenda não aparece nem se o Roblox recodificar o arquivo.\n	loops = {\n")
        for nome, t in voltas:
            w(f"		{nome} = {{ {BORDA:.4f}, {BORDA + t:.6f} }},\n")
        w("	} :: { [string]: { number } },\n}\n")
    print(len(mapa), "efeitos em", round(pos / SR, 1), "s")


if __name__ == "__main__":
    main()
