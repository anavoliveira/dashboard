#!/usr/bin/env bash
# Espera o clique em "Encerrar por hoje" e acorda o gerente (saida 2), mesmo com ele parado
[ -n "$WORKDASH_TAREFA" ] || exit 0
dir="$(cygpath -u "$WORKDASH_TAREFA")"
while [ -f "$dir/sessao" ]; do
  if [ -f "$dir/ENCERRAR" ]; then
    rm -f "$dir/ENCERRAR"
    printf 'AVISO DO PAINEL: a Ana clicou em Encerrar por hoje. Agora: %(%Y-%m-%d %H:%M)T. Use a skill encerrar-dia agora.\n' -1 >&2
    exit 2
  fi
  sleep 2
done
exit 0
