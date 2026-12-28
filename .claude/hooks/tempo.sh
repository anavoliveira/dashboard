#!/usr/bin/env bash
# Mede quanto cada agente trabalhou. Grava inicio;fim;agente;minutos em tempos.csv
[ -n "$WORKDASH_TAREFA" ] || exit 0
dir="$(cygpath -u "$WORKDASH_TAREFA")"; [ -d "$dir" ] || exit 0
e="$(cat)"
campo() { local re="\"$1\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""; [[ "$e" =~ $re ]] && printf %s "${BASH_REMATCH[1]}"; }
id="$(campo agent_id)"; marca="$dir/.inicio-${id//[^A-Za-z0-9_-]/}"
printf -v agora '%(%s)T' -1
if [ "$(campo hook_event_name)" = SubagentStart ]; then
  echo "$agora" > "$marca"
elif [ -f "$marca" ]; then
  read -r ini < "$marca"; dec=$(( ((agora - ini) * 10 + 30) / 60 )); csv="$dir/tempos.csv"
  [ -f "$csv" ] || echo 'inicio;fim;agente;minutos' > "$csv"
  printf '%(%Y-%m-%dT%H:%M:%S)T;%(%Y-%m-%dT%H:%M:%S)T;%s;%d.%d\n' "$ini" "$agora" "$(campo agent_type)" $((dec / 10)) $((dec % 10)) >> "$csv"
  rm -f "$marca"
fi
exit 0
