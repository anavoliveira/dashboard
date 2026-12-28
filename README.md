# Workdash

Painel local de trabalho com um time de agentes do Claude Code. Abre no Edge ou no Chrome.

1. Clone ou copie esta pasta para dentro do vault `Tudo` do Obsidian, com o nome `Workdash`.
2. Rode `iniciar-time.cmd` uma vez. Precisa do Git para Windows.
3. Abra `Workdash.html`, vá em Mais > Agentes > Escolher pasta e selecione `dados`.

O passo a passo completo está em [LEIA-ME.md](LEIA-ME.md). A pasta `dados` não vai para o GitHub.

## Versão anterior

### Bancada

Painel local para acompanhar e disparar agentes (Claude Code, Devin) no trabalho, com uma ponte em PowerShell que roda no Windows.

- `bancada.html`: o painel, abre no Edge ou no Chrome.
- `ponte/`: a ponte local (`ponte.ps1`), o atalho para ligar (`iniciar-ponte.cmd`) e a configuração (`ponte.config.json`).
- `skill/bancada/SKILL.md`: a skill para o Claude Code.

## Rodar no notebook (Windows)

No PowerShell, numa pasta sua (por exemplo Documentos):

```powershell
git clone https://github.com/anavoliveira/dashboard.git Bancada
cd Bancada
.\ponte\iniciar-ponte.cmd
start .\bancada.html
```

Depois, no painel: Agentes > Escolher pasta > bancada-dados > Testar a ponte. Os detalhes estão abaixo.

Para atualizar depois: `git pull` dentro da pasta Bancada.

## Como ligar, passo a passo

```text

1. Clone o repositório (comando acima) ou baixe o zip pelo GitHub e extraia numa pasta sua, por exemplo Documentos\Bancada.
2. Se o Windows avisar que os arquivos vieram da internet: botão direito em
   ponte\ponte.ps1 e em ponte\iniciar-ponte.cmd > Propriedades > marque Desbloquear > OK.
3. Crie a pasta bancada-dados dentro da sua pasta de usuário
   (cole %USERPROFILE% na barra do Explorador de Arquivos para chegar lá).
4. Abra ponte\ponte.config.json no Bloco de Notas. Em "pastasRepos", troque o exemplo
   pelos seus repositórios: "org/repositorio": "C:\\caminho\\do\\clone".
   Se não quiser agora, deixe assim: "pastasRepos": {}
5. Dois cliques em ponte\iniciar-ponte.cmd. A ponte fica escondida, sem janela.
6. Abra bancada.html no Edge ou no Chrome > Agentes > Escolher pasta > bancada-dados.
7. Clique em Testar a ponte. O resultado diz se achou claude, devin, gh e as pastas.
8. Para o Claude Code usar a skill na conversa: copie a pasta skill\bancada para
   %USERPROFILE%\.claude\skills\bancada

Radar dos repositórios: na tela Radar, cole a lista (um org/repositorio por linha) e salve.
A ponte verifica nos horários da tela (de manhã e ao meio-dia) enquanto estiver ligada.

Para parar a ponte: botão Parar ponte, na tela Agentes.
Se algo der errado, o registro da ponte fica em bancada-dados\ponte.log.
```
