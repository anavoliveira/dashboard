---
name: encerrar-dia
description: Encerra o trabalho por hoje sem perder nada. Junta o status de cada agente, o status geral e o que fica para amanhã. Use quando a Ana pedir para encerrar ou quando chegar o aviso do painel.
---
# Encerrar por hoje

1. **Não comece nada novo.** Não faça push, PR, rerun nem deploy para "aproveitar". Esteira que já está rodando no GitHub continua sozinha: anote o link.
2. **Peça o status a cada agente que trabalhou nesta sessão**, por SendMessage. Se houver mais de um engenheiro, peça a cada um. Quem estiver no meio de algo deve parar num ponto seguro. Não chame quem não trabalhou hoje. Se um agente não responder ou não puder ser chamado, use o último relato dele e diga isso no status.
   Peça: o que fez hoje, situação de cada item, o que ficou pendente, próximo passo exato, e o que está pela metade (branch, arquivos não salvos em commit, execução rodando, links).
3. **Escreva o detalhe** em `status/<agente>.md`, acrescentando no fim, sem apagar os dias anteriores:

       ## AAAA-MM-DD
       **Feito hoje:** ...
       **Situação:** ...
       **Pendente:** ...
       **Próximo passo:** ...
       **Pela metade:** ...

4. **Escreva a visão geral** em `status/gerente.md`, no mesmo formato e mais curta: em que ambiente está, o que já foi aprovado, riscos, decisões que dependem da Ana e por onde começar amanhã.
5. Atualize `tarefas.json` (a tarefa parada no meio fica em `doing`, com a situação na `nota`) e `tarefa.md`, e registre os tempos que faltam com a skill `estimativa`.
6. **Por último**, grave `resumo.json` com `"situacao":"pausada"`, `pendente` e a estimativa do que falta. É esse arquivo que avisa o painel que terminou.
7. Diga à Ana, em até 5 linhas, onde parou e o que fica para amanhã, e que ela já pode fechar a janela.
