---
name: fluxo-esteira
description: Ordem dos ambientes e regras da esteira de deploy (consumer, dev, homol, prod). Use ao planejar, acompanhar ou validar um deploy.
---
# Fluxo da esteira

Varia por repositório: alguns não têm consumer, outros pulam dev. Confira em `.github/workflows` e anote no arquivo da tarefa.

| Ambiente | O que dispara | O que esperar |
|---|---|---|
| consumer | PR de `feature/...` aprovado para consumer | recursos criados na conta consumer |
| dev | PR de consumer (ou da feature) para `develop` | workflow de dev cria uma branch `release` no fim |
| homol | PR de `develop` para a `release` | no fim, abre sozinho um PR para `main` |
| prod | ID da história do ClickUp no PR para `main` | GMUD, agendamento e aprovação; depois o PR é liberado |

**Atenção:** colocar o ID do ClickUp no PR para `main` dispara produção. Só com autorização da Ana naquele momento.

## Contas AWS

Use as contas cadastradas no painel: campo `contasAws` de `historia.json`. Cada uma tem `apelido` (o nome que a Ana usa), `perfil` (o que vai em `--profile`), `ambiente`, `conta`, `regiao` e `cert`.
Pode haver mais de uma conta no mesmo ambiente. Nunca escolha por conta própria: use a que está no arquivo da tarefa.
- `cert` = `padrao`: comando normal.
- `cert` = `ca`: acrescente `--ca-bundle "<ca>"`.
- `cert` = `sem`: acrescente `--no-verify-ssl`. Só nas contas marcadas assim; nunca por conta própria.

As credenciais vencem todo dia. Se a AWS recusar por chave vencida, peça à Ana para atualizar na aba Contas AWS do painel. Nunca peça, leia ou mostre as chaves, nem abra a pasta `.aws`.
