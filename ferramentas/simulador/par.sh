# par.sh arquivo.json prefixo inicio fim processos
for k in $(seq 0 $(($5-1))); do node shoot.js $1 $2 $(seq -s, $(($3+k)) $5 $4) & done; wait
