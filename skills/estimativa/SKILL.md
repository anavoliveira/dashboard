---
name: estimativa
description: Estima quanto tempo uma tarefa leva a partir do que já foi medido, e registra os tempos novos para acertar mais nas próximas. Use ao planejar, a cada retorno de um agente e ao concluir.
---
# Estimativa que aprende

O histórico de todas as tarefas fica em `dados/time/aprendizado.md` (a pasta acima da pasta da tarefa). Se não existir, crie com `modelos/aprendizado.md`.

## Registrar
A cada retorno de um agente, acrescente uma linha na tabela **Medições**:
- **Tempo do agente:** a linha nova em `tempos.csv` (`inicio;fim;agente;minutos`). Não estime de cabeça.
- **Tempo da esteira:** a duração que o `devops` leu no GitHub. É outra linha, com responsável `esteira`. O tempo do devops quase todo é espera da esteira: não some os dois.
- Se falhou, registre mesmo assim, com resultado `falhou`. As repetições também custam tempo.

## Estimar
1. Quebre em etapas: mudança no código, esteira por ambiente, validação na AWS por ambiente e revisão final.
2. Para cada etapa, procure medições iguais, nesta ordem: mesmo repositório e ambiente; mesmo ambiente; mesma etapa.
3. Com 3 ou mais medições, use a mediana, e a menor e a maior como faixa. Com 1 ou 2, use a faixa e diga que há poucos dados. Sem nenhuma, dê uma faixa larga e diga que é palpite.
4. Some as etapas. Das tarefas feitas em paralelo, conte só a mais demorada, e some a junção. Separe o **trabalho** da **espera** que ninguém controla, como GMUD e aprovação.
5. Se o histórico mostra repetição por erro, some o tempo médio dela e diga quanto é. Uma correção refaz a esteira e a validação, não só o código.

Mostre à Ana: a faixa total, uma tabela curta por etapa e em que se apoia. Exemplo: "Dev: esteira 60 min + validação 10 min = 1h10 (3 medições)."

## Aprender ao concluir
Acrescente uma linha em **Tarefas concluídas**: estimado, soma dos tempos dos agentes, tempo corrido da primeira à última linha de `tempos.csv`, dias e o que fez a diferença. Se aparecer um padrão, escreva uma frase em **O que aprendi**.
