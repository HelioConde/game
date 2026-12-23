#!/usr/bin/env python3
"""Vídeos curtos para o dono ouvir e opinar, com o nome de cada som na tela.
Uso: python3 assets/audio/demos.py  (depois de gerar.py) -> docs/som/*.mp4"""
import os, subprocess, sys, tempfile

sys.dont_write_bytecode = True
import numpy as np
from medir import abre, trechos, SR, AQUI

SAIDA = os.path.join(AQUI, "../../docs/som")
FONTE = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
VOL_EFEITO, VOL_MUSICA = 0.8, 0.45  # iguais aos de Audio.luau com o menu no valor inicial
fila = abre("efeitos.ogg")[0]
GRAUS = [0, 2, 4, 7, 9]


def efeito(nome, step=1):
    a, b = trechos[nome]
    x = fila[int(a * SR) : int(b * SR)]
    v = 2 ** ((GRAUS[(step - 1) % 5]) / 12 + (step - 1) // 5)
    return np.interp(np.arange(0, len(x) - 1, v), np.arange(len(x)), x)


def musica(nome, dura, de=0.0):
    a, b = trechos[nome]
    x = abre(nome + ".ogg")
    volta = x[:, int(round(a * SR)) : int(round(b * SR))]
    i = (np.arange(int(dura * SR)) + int(de * SR)) % volta.shape[1]
    return volta[:, i]


def video(arquivo, som, legendas):
    """legendas: (início, fim, linha grande, linha pequena)"""
    pico = np.max(np.abs(som))
    som = som * min(1, 0.89 / pico)
    dura = som.shape[1] / SR
    filtros = []
    with tempfile.TemporaryDirectory() as tmp:
        for i, (a, b, grande, pequena) in enumerate(legendas):
            for j, (txt, tam, y) in enumerate(((grande, 58, "h*0.40"), (pequena, 30, "h*0.58"))):
                if txt:
                    p = os.path.join(tmp, f"{i}_{j}.txt")
                    open(p, "w").write(txt)
                    filtros.append(f"drawtext=fontfile={FONTE}:textfile={p}:fontsize={tam // 2}:fontcolor={'white' if j == 0 else '0x9fe8f0'}:x=(w-text_w)/2:y={y}:enable='between(t,{a:.3f},{b:.3f})'")
        cadeia = "[0:v]" + ",".join(filtros) + "[t];[1:a]showwaves=s=640x80:mode=cline:colors=0x3ce0f0:rate=12,format=rgba[w];[t][w]overlay=0:270[v]"
        os.makedirs(SAIDA, exist_ok=True)
        pcm = (np.clip(som.T, -1, 1) * 32767).astype("<i2").tobytes()
        wav = os.path.join(tmp, "s.raw")
        open(wav, "wb").write(pcm)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-i", f"color=c=0x1a1636:s=640x360:r=12:d={dura:.3f}",
                        "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", wav, "-filter_complex", cadeia, "-map", "[v]", "-map", "1:a",
                        "-c:v", "libx264", "-preset", "veryfast", "-crf", "30", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", "-shortest",
                        os.path.join(SAIDA, arquivo)], check=True)
    print(arquivo, f"{dura:.1f} s")


def lista(arquivo, itens, folga=0.7):
    """Um som depois do outro, com o nome."""
    pedacos, legendas, t = [np.zeros(int(0.6 * SR))], [], 0.6
    for nome, titulo, passos in itens:
        x = np.concatenate([np.concatenate([efeito(nome, s), np.zeros(int(0.06 * SR))]) for s in passos]) if len(passos) > 1 else efeito(nome)
        fim = max(len(x) / SR + folga, 1.35)
        y = np.zeros(int(fim * SR))
        y[: len(x)] = x
        pedacos.append(y)
        legendas.append((t, t + fim - 0.05, titulo, nome))
        t += len(y) / SR
    x = np.concatenate(pedacos) * VOL_EFEITO
    video(arquivo, np.stack([x, x]), legendas)


def luta():
    dura = 24.0
    som = musica("fase", 14, 15.2) * VOL_MUSICA
    tensa = musica("chefe", 11, 0) * VOL_MUSICA
    base = np.zeros((2, int(dura * SR)))
    base[:, : som.shape[1]] += som * np.clip((13.6 - np.arange(som.shape[1]) / SR) / 1.2, 0, 1)
    i = int(12.4 * SR)
    m = min(tensa.shape[1], base.shape[1] - i)
    base[:, i : i + m] += tensa[:, :m] * np.clip(np.arange(m) / SR / 1.2, 0, 1)

    def toca(t, nome, step=1, v=1.0):
        x = efeito(nome, step) * VOL_EFEITO * v
        a = int(t * SR)
        x = x[: base.shape[1] - a]
        base[:, a : a + len(x)] += x

    def combo(t, bicho, passo=0.24):
        for k in range(1, 6):
            toca(t + (k - 1) * passo, "corda", k)
            toca(t + (k - 1) * passo + 0.13, "flecha")
            toca(t + (k - 1) * passo + 0.13, "tom", k)
            toca(t + (k - 1) * passo + 0.14, bicho + "_dor")

    legendas = [(0.2, 4.2, "Combo: cada flecha sobe uma nota", "música da fase por baixo")]
    combo(1.0, "geleca"); toca(2.25, "geleca_morte")
    toca(2.9, "pulo"); toca(3.5, "queda")
    combo(3.7, "cogumelo", 0.21); toca(4.9, "cogumelo_morte")
    legendas.append((4.3, 7.4, "Esquiva perfeita e Refrão", "a floresta repete os golpes"))
    toca(5.2, "aviso"); toca(5.5, "corrida"); toca(5.6, "esquiva")
    toca(6.3, "corda_forte")
    for k in range(5):
        toca(6.8 + k * 0.12, "eco", k + 1)
    legendas.append((7.5, 10.4, "Vai e Volta", "a onda vai, bate na parede e traz os monstros"))
    toca(7.8, "corda_forte"); toca(7.95, "onda_vai"); toca(8.8, "onda_volta"); toca(9.6, "guaxinim_morte")
    legendas.append((10.5, 13.4, "Coro da Floresta", "cada monstro marcado vira uma voz"))
    toca(10.6, "corda_forte")
    for k in range(5):
        toca(11.0 + k * 0.14, "coro", k + 1, 0.8)
    toca(12.3, "caminho")
    legendas.append((13.5, 18.4, "Chefe", "a música muda; as notas da Lia continuam combinando"))
    toca(13.6, "rugido"); combo(15.0, "chefe"); toca(16.7, "aviso"); toca(17.4, "pancada"); toca(17.5, "dor")
    legendas.append((18.5, 23.9, "Vitória", ""))
    combo(18.6, "chefe", 0.2); toca(19.7, "chefe_morte"); toca(20.3, "vitoria", 1, 1.1)
    base[:, int(20.0 * SR) :] -= 0
    video("1-luta-completa.mp4", base, legendas)
    return base, legendas


def curta(luta_som, legendas):
    """Um arquivo só, de 1 minuto, para ouvir no celular: a luta e um pedaço de cada música."""
    partes, legendas, t = [luta_som * min(1, 0.89 / np.max(np.abs(luta_som)))], list(legendas), luta_som.shape[1] / SR
    for nome, titulo, de in (("entrada", "Música da entrada", 16), ("acampamento", "Música do acampamento", 10), ("fase", "Música das fases", 15), ("chefe", "Música do chefe", 13)):
        d = 9.0
        x = musica(nome, d, de)
        n = np.arange(x.shape[1]) / SR
        partes.append(x * np.clip(n / 0.5, 0, 1) * np.clip((d - n) / 0.8, 0, 1))
        legendas.append((t + 0.1, t + d - 0.1, titulo, ""))
        t += d
    video("0-demo-curta.mp4", np.concatenate(partes, axis=1), legendas)


def musicas():
    partes, legendas, t = [], [], 0.0
    nomes = {"entrada": ("Tela de entrada", "noite, calma"), "acampamento": ("Acampamento", "harpa e flauta"),
             "fase": ("Fases", "leve, puxando para a frente"), "chefe": ("Chefe", "tensa")}
    for nome, (titulo, clima) in nomes.items():
        a, b = trechos[nome]
        d = 22.0
        x = musica(nome, d, (b - a) - 9)  # a volta emenda no segundo 9
        n = np.arange(x.shape[1]) / SR
        partes.append(x * np.clip(n / 0.8, 0, 1) * np.clip((d - n) / 1.2, 0, 1) * 0.8)
        legendas += [(t + 0.2, t + 8.5, titulo, clima), (t + 8.5, t + 10.5, titulo, "<< aqui a música recomeça >>"), (t + 10.5, t + d - 0.2, titulo, clima)]
        t += d
    video("2-musicas.mp4", np.concatenate(partes, axis=1), legendas)


if __name__ == "__main__":
    curta(*luta())
    musicas()
    subindo = [1, 2, 3, 4, 5, 6]
    lista("3-sons-da-lia.mp4", [
        ("corda", "Tiro (sobe com o combo)", subindo), ("tom", "Nota que fica no monstro", subindo), ("flecha", "Flecha acerta", [1]),
        ("flecha_forte", "Flecha forte acerta", [1]), ("carregou", "Carregou", [1]), ("corda_forte", "Especial", [1]),
        ("eco", "Refrão: o eco repete", subindo), ("onda_vai", "Onda vai", [1]), ("onda_volta", "Onda volta", [1]),
        ("coro", "Coro da Floresta", [1, 3, 4]), ("chute", "Chute", [1]), ("pulo", "Pulo", [1]), ("queda", "Chegou ao chão", [1]),
        ("corrida", "Corrida", [1]), ("esquiva", "Esquiva perfeita", [1]), ("dor", "Lia apanha", [1]), ("cura", "Cura", [1])])
    lista("4-monstros-e-chefe.mp4", [
        ("geleca_dor", "Geleca apanha", [1]), ("geleca_morte", "Geleca some", [1]), ("cogumelo_dor", "Cogumelo apanha", [1]),
        ("cogumelo_morte", "Cogumelo some", [1]), ("guaxinim_dor", "Guaxinim apanha", [1]), ("guaxinim_morte", "Guaxinim some", [1]),
        ("arremesso", "Monstro atira", [1]), ("aviso", "Aviso de golpe", [1]), ("armadura", "Armadura", [1]), ("rugido", "Chefe ruge", [1]),
        ("pancada", "Chefe bate no chão", [1]), ("raizes", "Raízes", [1]), ("chefe_dor", "Chefe apanha", [1]), ("chefe_morte", "Chefe derrotado", [1])])
    lista("5-telas-e-premios.mp4", [
        ("clique", "Botão", [1]), ("voltar", "Voltar", [1]), ("equipar", "Vestir peça", [1]), ("caminho", "Caminho livre", [1]),
        ("nivel", "Subiu de nível", [1]), ("bau", "Baú abre", [1]), ("raridade", "Peça rara", [1]), ("vitoria", "Vitória", [1]), ("derrota", "Derrota", [1])])
