"use strict";
// Os botões só aparecem com o app.js; sem ele, o caminho rola com o dedo, o mouse ou as setas.
const caminho = document.getElementById("caminho");
const setas = document.querySelector(".setas");
const botoes = [...setas.querySelectorAll("button")];
const calmo = matchMedia("(prefers-reduced-motion: reduce)");
setas.hidden = false;
for (const botao of botoes) {
  botao.addEventListener("click", () => {
    const passo = caminho.querySelector("li").offsetWidth;
    caminho.scrollBy({ left: passo * botao.dataset.lado, behavior: calmo.matches ? "auto" : "smooth" });
  });
}
function pontas() {
  // aria-disabled, e não disabled: o foco do teclado não some ao chegar na ponta
  botoes[0].setAttribute("aria-disabled", caminho.scrollLeft < 4);
  botoes[1].setAttribute("aria-disabled", caminho.scrollLeft + caminho.clientWidth > caminho.scrollWidth - 4);
}
caminho.addEventListener("scroll", pontas, { passive: true });
addEventListener("resize", pontas);
pontas();

const musica = document.getElementById("musica");
const botaoMusica = document.querySelector(".musica");
const textoMusica = botaoMusica.querySelector("span");
musica.volume = 0.5;
botaoMusica.hidden = false;
function mostrarMusica() {
  botaoMusica.classList.toggle("tocando", !musica.paused);
  textoMusica.textContent = musica.paused ? "Ouvir a música" : "Pausar a música";
}
musica.addEventListener("play", mostrarMusica);
musica.addEventListener("pause", mostrarMusica);
botaoMusica.addEventListener("click", () => {
  if (!musica.paused) return musica.pause();
  musica.play().catch(() => {
    mostrarMusica();
    textoMusica.textContent = "Não tocou. Tentar de novo";
  });
});
