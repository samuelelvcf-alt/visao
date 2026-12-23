# Guarda o resumo da montagem no ramo resultado-<nome>
R=$(mktemp -d); cp -R fotos "$R/" 2>/dev/null
[ -f "$1.log" ] && { grep -E "error:|ERRO|TESTES|BUILD|Executed|Test Case.*(passed|failed)|TEST" "$1.log" | sort -u | head -150 > "$R/$1.txt"; tail -25 "$1.log" > "$R/fim.txt"; }
echo "$2" > "$R/versao.txt"
cd "$R" && git init -q -b "resultado-$1" && git config user.name robo && git config user.email robo@users.noreply.github.com && git add -A && git commit -qm resultado && git push -qf "$3" "resultado-$1"
