#!/bin/bash
# Tipos, testes de regras e o jogo inteiro (30 fluxos). Uso: bash ferramentas/conferir.sh
cd "$(dirname "$0")/.."; F=$PWD/.ferramentas
$F/rojo sourcemap default.project.json -o sourcemap.json >/dev/null
echo "== tipos (vazio = certo)"
$F/luau-lsp analyze --sourcemap=sourcemap.json --definitions=$F/types.d.luau src 2>&1 | grep "^src"
echo "== formato (vazio = certo)"; $F/stylua --check src 2>&1 | grep "^Diff" 
echo "== regras"
ls tests/*.luau | grep -v "diversao\|desempenho" | xargs -P 4 -I{} sh -c 'timeout 100 '"$F"'/lune run {} >/dev/null 2>&1 && echo "ok {}" || echo "FALHOU {}"'
echo "== jogo inteiro"
$F/lune run tests/jogo lista | grep . | xargs -P 4 -L 1 timeout 100 $F/lune run tests/jogo 2>&1 | grep "^ok\|^FALHOU\|esperava\|esperei"
