#!/usr/bin/env bash
# Ponte do time: le os pedidos do painel e abre a janela do gerente.
. "$(dirname "$0")/comum.sh"
mkdir -p "$TIME/pedidos"
if [ "$1" = parar ]; then : > "$TIME/PARAR"; exit 0; fi
agora() { printf -v AGORA '%(%s)T' -1; }
anota() { printf '%(%Y-%m-%dT%H:%M:%S)T %s\n' -1 "$1" >> "$TIME/ponte.log"; }
agora
# ja existe uma ponte ligada?
[[ "$(ler "$TIME/ponte.json")" =~ \"emMs\":([0-9]+) ]] && (( AGORA - BASH_REMATCH[1] / 1000 < 6 )) && [ ! -f "$TIME/PARAR" ] && exit 0
rm -f "$TIME/PARAR"
abrir() {
  cd "$AQUI" || return
  # reserva a tarefa enquanto a janela abre, para nao abrir duas
  printf '%(%s)T\n' -1 > "$TIME/$1/sessao"
  if [ "$TERMINAL" = gitbash ]; then
    MSYS=enable_pcon mintty -t "Gerente - Workdash" /usr/bin/bash ./abrir-gerente.sh "$1" "$2" > /dev/null 2>&1 &
  else
    WD_BASH="$(cygpath -w /usr/bin/bash.exe)" MSYS_NO_PATHCONV=1 cmd.exe /c start "Gerente - Workdash" cmd.exe /c ".\\janela.cmd" "$1" "$2" > /dev/null 2>&1
  fi
}
bash "$AQUI/credenciais.sh" preparar
anota "ponte ligada ($TERMINAL)"
while [ ! -f "$TIME/PARAR" ]; do
  for f in "$TIME"/pedidos/*.json; do
    [ -f "$f" ] || continue
    p="$(ler "$f")"; id="$(campo "$p" id)"; acao="$(campo "$p" acao)"
    # arquivo ainda sendo gravado: tenta na proxima volta
    if [ -z "$id" ] && [ -z "$(find "$f" -mmin +0.5)" ]; then continue; fi
    rm -f "$f"
    if [[ ! "$id" =~ ^[A-Za-z0-9]{1,40}$ ]]; then anota "pedido invalido"; continue; fi
    dir="$TIME/$id"
    if [ ! -d "$dir" ]; then anota "sem pasta $id"; continue; fi
    case "$acao" in
      encerrar) if viva "$dir"; then : > "$dir/ENCERRAR"; else abrir "$id" encerrar; fi ;;
      refinar|executar|continuar)
        if viva "$dir"; then
          case "$(campo "$(ler "$dir/resumo.json")" situacao)" in
            pausada|concluida|planejada) ;;
            *) anota "ja aberta $id"; continue ;;
          esac
          # tudo ja foi anotado: pede para a janela antiga fechar antes de abrir a nova
          : > "$dir/FECHAR"
          for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do [ -f "$dir/sessao" ] && viva "$dir" || break; sleep 1; done
          if viva "$dir"; then anota "a janela antiga nao fechou $id"; rm -f "$dir/FECHAR"; continue; fi
        fi
        rm -f "$dir/FECHAR"; abrir "$id" "$acao" ;;
      *) anota "acao desconhecida"; continue ;;
    esac
    anota "$acao $id"
  done
  for f in "$TIME"/cofre/pedidos/*.json; do
    [ -f "$f" ] || continue
    p="$(ler "$f")"
    if [[ "$p" != *'}' ]] && [ -z "$(find "$f" -mmin +0.5)" ]; then continue; fi
    rm -f "$f"
    printf %s "$p" | bash "$AQUI/credenciais.sh" gravar &
  done
  abertas=""
  for s in "$TIME"/*/sessao; do
    [ -f "$s" ] || continue
    d="${s%/sessao}"; if viva "$d"; then abertas+="${abertas:+,}\"${d##*/}\""; fi
  done
  agora; printf '{"abertas":[%s],"emMs":%s000}' "$abertas" "$AGORA" > "$TIME/ponte.json"
  sleep 2
done
rm -f "$TIME/PARAR" "$TIME/ponte.json"
bash "$AQUI/credenciais.sh" limpar
anota "ponte desligada"
