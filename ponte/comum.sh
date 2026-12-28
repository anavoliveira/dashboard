# Funcoes usadas pela ponte e pela janela do gerente
export PATH="/usr/bin:/mingw64/bin:$PATH" LANG=C.UTF-8
AQUI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAIZ="$(dirname "$AQUI")"
TERMINAL=cmd; DADOS=../dados; REPOS=()
while IFS= read -r l || [ -n "$l" ]; do
  l="${l%$'\r'}"
  case "$l" in
    terminal=*) TERMINAL="${l#*=}" ;;
    dados=*) DADOS="${l#*=}" ;;
    repositorio=*) REPOS+=("${l#*=}") ;;
  esac
done < "$AQUI/config.txt"
DADOS="$(cygpath -u "$DADOS")"
case "$DADOS" in /*) ;; *) DADOS="$(cd "$AQUI" && mkdir -p "$DADOS" && cd "$DADOS" && pwd)" ;; esac
TIME="$DADOS/time"
# valor de um campo de texto num JSON simples
campo() { local re="\"$2\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""; [[ "$1" =~ $re ]] && printf %s "${BASH_REMATCH[1]}"; }
ler() { [ -f "$1" ] && printf %s "$(<"$1")"; }
# a janela do gerente grava a hora em "sessao" a cada 2 segundos; parou de gravar, esta fechada
viva() { local t a; [ -f "$1/sessao" ] || return 1; read -r t < "$1/sessao"; printf -v a '%(%s)T' -1; [[ "$t" =~ ^[0-9]+$ ]] && (( a - t < 10 )); }
