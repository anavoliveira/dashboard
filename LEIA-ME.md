# Workdash

O painel (`Workdash.html`), o time de agentes e os dados ficam todos nesta pasta.

## Time de agentes

| Agente | Papel | Pode alterar |
|---|---|---|
| gerente | define o plano com você, estima e coordena | só os arquivos em `dados/time/` |
| engenheiro (de machine learning) | código de dados, modelo e infraestrutura, testes e PR | o repositório |
| devops | acompanha a esteira e faz merge em consumer, dev e homol | rerun e merge, com sua confirmação a cada vez; nunca `main`, nunca aprova PR |
| validador-aws | confere a conta AWS | nada |
| revisor-final | confere tudo no fim | nada |

## Preparar (uma vez)
1. No trabalho, copie esta pasta inteira para dentro do `Tudo` de lá. O caminho pode ser outro: nada aqui depende dele. A pasta `.claude` fica escondida no Obsidian, mas precisa ir junto. Depois de copiar, rode `iniciar-time.cmd` uma vez antes de abrir o Claude: ele liga a `.claude` às pastas `agentes` e `skills`.
2. Em `ponte/config.txt`, escolha a janela do gerente (`terminal=cmd` ou `terminal=gitbash`) e coloque uma linha por repositório: `repositorio=C:\repos\meu-repo`. O Git para Windows precisa estar instalado, porque a ponte roda nele. Nada usa PowerShell.
3. No painel, em Contas AWS, cadastre cada conta: apelido (como `conta1-dev`), perfil, ambiente, ID, região e como tratar o certificado.
   Em Repositórios, cadastre os que o time usa, para que servem e quais são de teste. Na história, escolha quais entram e o que muda em cada um; o gerente parte disso no plano.
4. Entre no GitHub (`gh auth login`).
5. Use um perfil da AWS **somente leitura** em cada ambiente. É essa a proteção de verdade: as regras em `.claude/settings.json` ajudam, mas não cobrem todo comando possível.
6. Abra o terminal nesta pasta, rode `claude` uma vez e, se concordar, confirme que confia na pasta. Sem isso, o aviso de encerrar e a medição de tempo não funcionam.
7. No painel, no Edge ou no Chrome, em Agentes, clique em Escolher pasta e selecione a pasta `dados` daqui.

## Usar todo dia
1. Dois cliques em `iniciar-time.cmd`. Ele roda escondido; `parar-time.cmd` desliga.
2. Em Contas AWS, cole o bloco de credenciais do dia em cada conta e clique em Salvar credenciais. A ponte precisa estar ligada.
3. Abra a história no painel:
   - **Refinar com o gerente:** abre a janela dele. Vocês definem objetivo, passos, resultado final e estimativa. Nada é executado. A descrição da história pode ser uma frase genérica: o gerente pergunta o que falta e a **Descrição completa** aparece na história.
   - **Executar com o time:** aparece quando o plano está pronto. O gerente coordena os outros.
   - **Em sequência ou em paralelo:** o gerente marca no plano o que depende de quê. Até 3 engenheiros trabalham ao mesmo tempo, cada um na própria cópia do repositório, e no fim um deles junta tudo em um PR só.
   - **Validar:** no quadro, em Tarefas, o time leva cada tarefa até a coluna Validar, com os links de PR e commit. Você aprova, e ela vai para Feito, ou devolve dizendo o que mudar. O gerente lê a sua resposta no próximo passo dele.
   - **Encerrar por hoje:** o gerente junta o status de cada agente. Espere aparecer Pausada antes de fechar a janela.
   - **Continuar tarefa:** abre uma sessão nova, que parte dos status anotados.

## Ver no Obsidian
Abra [[Painel]], em `dados/notas/`. Ele lista o que está com os agentes, as histórias, as features, os desenhos, os testes e as reuniões, e cada item tem a própria nota.
- O painel escreve e o Obsidian mostra. Mude os dados no Workdash: o que for alterado na parte de cima da nota é refeito.
- Suas anotações vão no fim da nota, abaixo da linha que avisa. Elas não são apagadas, nem se a história mudar de nome.
- Item excluído no painel: a nota vai para `dados/notas/Arquivadas/`.
- As notas são refeitas enquanto o Workdash está aberto. Os passos e o relato de cada agente vêm direto dos arquivos deles e mudam mesmo com o painel fechado.

## Onde fica cada coisa
Em `agentes/` e `skills/`: as instruções do time, que você pode ler e mudar pelo Obsidian. A `.claude` só aponta para elas. A mudança vale na próxima janela do gerente. Não renomeie essas pastas.
Em `dados/time/<id da história>/`: `tarefa.md` (plano), `status/` (um arquivo por agente) e `tempos.csv` (tempo medido).
As chaves da AWS ficam só no arquivo de credenciais da AWS (`.aws/credentials`, na sua pasta de usuário). Passam pela pasta `dados/time/cofre/` cifradas, e a chave que abre fica fora do Obsidian.
Em `dados/time/aprendizado.md`: o histórico que o gerente usa para estimar.
