#!/usr/bin/env bash
# Abre o gerente nesta janela, ligado a uma tarefa: abrir-gerente.sh <id> <refinar|executar|continuar|encerrar>
. "$(dirname "$0")/comum.sh"
id="$1"; modo="$2"; dir="$TIME/$id"
[[ "$id" =~ ^[A-Za-z0-9]{1,40}$ ]] && [ -d "$dir" ] || { echo "Tarefa nao encontrada."; read -r; exit 1; }
mkdir -p "$dir/status"; rm -f "$dir/ENCERRAR" "$dir/FECHAR"
case "$modo" in
  refinar) t='Vamos refinar esta historia. A descricao do painel pode ser generica: comece voce, com as perguntas, e complete a descricao comigo. Faca so a fase 1: defina comigo o objetivo, os passos, o resultado final e a estimativa. Se ja houver um plano, parta dele. Nao execute nada ainda.' ;;
  executar) t='O plano esta confirmado. Leia o que foi definido e siga para a fase 2.' ;;
  continuar) t='Continue a tarefa a partir dos status que o time deixou.' ;;
  encerrar) t='A janela anterior foi fechada sem encerrar o dia. Use a skill encerrar-dia com o que esta registrado nos arquivos, sem chamar outros agentes.' ;;
  *) exit 1 ;;
esac
export WORKDASH_TAREFA="$(cygpath -w "$dir")"
printf -v agora '%(%Y-%m-%d %H:%M)T' -1
args=(--agent gerente)
extras=()
for r in "${REPOS[@]}"; do [ -d "$(cygpath -u "$r")" ] && extras+=("$r"); done
case "$dir" in "$RAIZ"/*) ;; *) extras+=("$(cygpath -w "$TIME")") ;; esac
[ ${#extras[@]} -gt 0 ] && args+=(--add-dir "${extras[@]}")
args+=(-- "$t Pasta da tarefa: $WORKDASH_TAREFA. Agora: $agora.")
eu=$$
printf '%(%s)T\n' -1 > "$dir/sessao"
(
  PULSO=$BASHPID
  while kill -0 "$eu" 2>/dev/null; do
    printf '%(%s)T\n' -1 > "$dir/sessao"
    if [ -f "$dir/FECHAR" ]; then
      rm -f "$dir/FECHAR" "$dir/sessao"
      # fecha so o Claude desta janela; a janela sai sozinha em seguida
      ps | while read -r p pai _ w _; do
        [ "$pai" = "$eu" ] && [ "$p" != "$BASHPID" ] && [ "$p" != "$PULSO" ] && MSYS_NO_PATHCONV=1 taskkill.exe /PID "$w" /T /F
      done > /dev/null 2>&1
      exit
    fi
    sleep 2
  done
) < /dev/null > /dev/null 2>&1 &
pulso=$!
cd "$RAIZ" || exit 1
"${WORKDASH_CLAUDE:-claude}" "${args[@]}"
saida=$?
[ -f "$dir/sessao" ] || saida=0
kill "$pulso" 2>/dev/null; wait "$pulso" 2>/dev/null
rm -f "$dir/sessao"
if [ "$saida" -ne 0 ]; then echo; echo "O Claude fechou com erro ($saida). Enter para sair."; read -r; fi
