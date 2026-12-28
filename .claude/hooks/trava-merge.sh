#!/usr/bin/env bash
# Antes de um merge pelo gh: so deixa seguir para o pedido de confirmacao se o PR for
# para consumer, dev ou homol, estiver aprovado e com os checks verdes. Saida 2 bloqueia.
e="$(cat)"
nega() { echo "Merge bloqueado: $1" >&2; exit 2; }
re='"command"[[:space:]]*:[[:space:]]*"(([^"\]|\\.)*)"'
[[ "$e" =~ $re ]] || exit 0
c="${BASH_REMATCH[1]}"
[[ "$c" =~ mergePullRequest|enablePullRequestAutoMerge|pulls/[^[:space:]]+/merge ]] && nega "use gh pr merge, no formato da sua instrucao."
[[ "$c" =~ (^|[^[:alnum:]_-])pr[[:space:]]+merge([^[:alnum:]_-]|$) ]] || exit 0
f='^gh pr merge ([0-9]+) --repo ([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+) --(merge|squash|rebase) --match-head-commit ([0-9a-f]{40})$'
[[ "$c" =~ $f ]] || nega "use so este comando, sozinho: gh pr merge <numero> --repo <org/repo> --merge --match-head-commit <sha completo>"
n="${BASH_REMATCH[1]}"; repo="${BASH_REMATCH[2]}"; sha="${BASH_REMATCH[4]}"
q='[.baseRefName, .state, (.isDraft|tostring), .headRefOid,
 (if .reviewDecision=="APPROVED" then "sim" elif ((.reviewDecision//"")=="" and any(.latestReviews[]?; .state=="APPROVED") and (any(.latestReviews[]?; .state=="CHANGES_REQUESTED")|not)) then "sim" else "nao" end),
 ([.statusCheckRollup[]? | (if .__typename=="StatusContext" then .state else (if .status=="COMPLETED" then .conclusion else "PENDENTE" end) end) | select(.!="SUCCESS" and .!="NEUTRAL" and .!="SKIPPED")]|length|tostring),
 ((.statusCheckRollup//[])|length|tostring)] | join(" ")'
r="$(timeout 25 gh pr view "$n" --repo "$repo" --json baseRefName,state,isDraft,headRefOid,reviewDecision,latestReviews,statusCheckRollup --jq "$q" 2>/dev/null | tr -d '\r')"
read -r base estado rascunho cabeca aprovado ruins total <<< "$r"
[ -n "$total" ] || nega "nao consegui ler o PR $n de $repo no GitHub."
b="${base,,}"
[[ "$b" =~ ^(consumer|dev|develop|homol|hml|release)([/_.-].*)?$ ]] || nega "o PR vai para $base. So consumer, dev e homol estao liberados; este fica com a Ana."
[[ "$b" =~ (main|master|prod|prd) ]] && nega "o PR vai para $base, que parece producao. Este fica com a Ana."
[ "$estado" = OPEN ] && [ "$rascunho" = false ] || nega "o PR nao esta aberto e pronto."
[ "$cabeca" = "$sha" ] || nega "o commit mudou. Confira o PR de novo."
[ "$aprovado" = sim ] || nega "o PR ainda nao foi aprovado por uma pessoa."
[ "$total" -gt 0 ] || nega "o PR nao tem checks. Leve a decisao para a Ana."
[ "$ruins" = 0 ] || nega "$ruins check(s) falharam ou ainda estao rodando."
exit 0
