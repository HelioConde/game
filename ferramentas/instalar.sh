#!/bin/bash
# Baixa as ferramentas do projeto (Linux x86_64) para .ferramentas/. Uso: bash ferramentas/instalar.sh
set -e
cd "$(dirname "$0")/.."; mkdir -p .ferramentas; cd .ferramentas
G=https://github.com
pega() { curl -fsSL -o "$1.zip" "$2"; unzip -qo "$1.zip"; rm "$1.zip"; chmod +x "$1"; }
pega rojo $G/rojo-rbx/rojo/releases/download/v7.8.1/rojo-7.8.1-linux-x86_64.zip
pega stylua $G/JohnnyMorganz/StyLua/releases/download/v2.7.0/stylua-linux-x86_64.zip
pega lune $G/lune-org/lune/releases/download/v0.10.4/lune-0.10.4-linux-x86_64.zip
pega luau-lsp $G/JohnnyMorganz/luau-lsp/releases/download/1.60.0/luau-lsp-linux-x86_64.zip
curl -fsSL -o types.d.luau https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.60.0/scripts/globalTypes.d.luau
(cd ../ferramentas/simulador && npm install --silent --no-save three >/dev/null)
ls -la
