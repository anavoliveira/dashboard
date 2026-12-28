# Ponte da Bancada
# Vigia a pasta de dados da Bancada e roda os pedidos da fila com Claude Code, Devin CLI ou gh.
# Roda no Windows PowerShell 5.1 que já vem no Windows. Não instala nada e não abre porta de rede.
# Os comandos que podem rodar ficam só no ponte.config.json: a fila só manda parâmetros.

param([string]$Config = (Join-Path $PSScriptRoot 'ponte.config.json'))

$ErrorActionPreference = 'Stop'
$VERSAO = '1'
$UTF8 = New-Object System.Text.UTF8Encoding $false

function Agora { (Get-Date).ToString('yyyy-MM-ddTHH:mm:ss') }
function Ler-Json([string]$p) { [System.IO.File]::ReadAllText($p, $UTF8) | ConvertFrom-Json }
function Gravar-Json([string]$p, $obj) {
  $tmp = $p + '.tmp'
  [System.IO.File]::WriteAllText($tmp, ($obj | ConvertTo-Json -Depth 8), $UTF8)
  Move-Item -LiteralPath $tmp -Destination $p -Force
}

# ---------- configuração ----------
if (-not (Test-Path -LiteralPath $Config)) { throw "Não achei $Config" }
$cfg = Ler-Json $Config
$dados = [Environment]::ExpandEnvironmentVariables([string]$cfg.pastaDados).TrimEnd('\')
$intervalo = if ($cfg.intervaloSeg) { [int]$cfg.intervaloSeg } else { 2 }
$maxParalelo = if ($cfg.maxParalelo) { [int]$cfg.maxParalelo } else { 1 }
$acompMin = if ($cfg.acompanharMin) { [double]$cfg.acompanharMin } else { 5 }
$vigiarSeg = if ($cfg.vigiarSeg) { [int]$cfg.vigiarSeg } else { 30 }
foreach ($d in 'fila','prompts','status','logs','respostas','entrada','cancelar','arquivo','trabalho','repos','evidencias','radar') {
  New-Item -ItemType Directory -Force -Path (Join-Path $dados $d) | Out-Null
}
$env:BANCADA_DADOS = $dados
$logPonte = Join-Path $dados 'ponte.log'
function Log([string]$m) { [System.IO.File]::AppendAllText($logPonte, (Agora) + '  ' + $m + "`r`n", $UTF8) }

# Uma ponte por vez
$mutex = New-Object System.Threading.Mutex($false, 'Local\BancadaPonte')
if (-not $mutex.WaitOne(0)) { Log 'Já existe uma ponte rodando. Esta foi encerrada.'; exit 0 }

$RE_ID = '^[A-Za-z0-9_-]{1,40}$'
$RE_REPO = '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'
$RE_WF = '^[A-Za-z0-9_./-]+$'
$TIPOS_AGENTE = @('refinar','executar','validar','desenho','livre','resumirRadar')

$rodando = @{}   # id -> hashtable com proc, job, fase, ...

function Status([string]$id, [hashtable]$campos) {
  $p = Join-Path $dados "status\$id.json"
  $atual = @{}
  if (Test-Path -LiteralPath $p) { (Ler-Json $p).PSObject.Properties | ForEach-Object { $atual[$_.Name] = $_.Value } }
  foreach ($k in $campos.Keys) { $atual[$k] = $campos[$k] }
  $atual['id'] = $id
  Gravar-Json $p ([pscustomobject]$atual)
}

function Quote([string]$s) {
  if ($s.Contains('"')) { throw 'Argumento com aspas não é aceito.' }
  if ($s.EndsWith('\')) { $s += '.' }
  if ($s -eq '' -or $s -match '[\s&|<>^(),;=]') { return '"' + $s + '"' }
  return $s
}

function Resolver([string]$exe) {
  $c = Get-Command $exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $c) { throw "Não achei o comando '$exe' no PATH." }
  return $c.Source
}

# Roda um comando escondido, com a saída indo para o log. Funciona com .exe e .cmd.
function Iniciar([string]$exe, [string[]]$argumentos, [string]$pasta, [string]$log, [bool]$anexar) {
  $cmdPath = Resolver $exe
  $redir = if ($anexar) { '>>' } else { '>' }
  $linha = '"' + $cmdPath + '" ' + (($argumentos | ForEach-Object { Quote $_ }) -join ' ') + ' < NUL ' + $redir + ' "' + $log + '" 2>&1'
  $p = Start-Process -FilePath $env:ComSpec -ArgumentList ('/d /s /c "' + $linha + '"') -WorkingDirectory $pasta -WindowStyle Hidden -PassThru
  $null = $p.Handle   # guarda o handle para ler o código de saída depois
  return $p
}

function Pasta-Trabalho($job) {
  if ($job.repo -and $cfg.pastasRepos -and $cfg.pastasRepos.PSObject.Properties[[string]$job.repo]) {
    $p = [Environment]::ExpandEnvironmentVariables([string]$cfg.pastasRepos.([string]$job.repo))
    if (Test-Path -LiteralPath $p) { return $p }
  }
  return (Join-Path $dados 'trabalho')
}

function Iniciar-Agente($job, [string]$id) {
  $nome = [string]$job.agente
  $ag = $cfg.agentes.PSObject.Properties[$nome]
  if (-not $ag) { throw "Agente '$nome' não está no ponte.config.json." }
  $ag = $ag.Value
  $pasta = Pasta-Trabalho $job
  $promptFile = Join-Path $dados "prompts\$id.md"
  $cab = @(
    "# Pedido da Bancada $id",
    '',
    "Use a skill bancada (se não tiver skills, leia e siga $dados\AGENTE.md).",
    "Pedido: $dados\fila\$id.json",
    "Estado (só leitura): $dados\bancada.json",
    "Escreva a resposta em: $dados\respostas\$id.json",
    "Pasta de trabalho: $pasta",
    '',
    '---',
    ''
  ) -join "`r`n"
  [System.IO.File]::WriteAllText($promptFile, $cab + [string]$job.instrucoes, $UTF8)
  $promptText = "Siga as instrucoes do arquivo $promptFile"
  $modelo = $ag.args
  if ($ag.argsPorTipo -and $ag.argsPorTipo.PSObject.Properties[[string]$job.tipo]) { $modelo = $ag.argsPorTipo.([string]$job.tipo) }
  $argumentos = @($modelo | ForEach-Object { ([string]$_).Replace('{promptFile}', $promptFile).Replace('{promptText}', $promptText).Replace('{dados}', $dados) })
  $log = Join-Path $dados "logs\$id.log"
  [System.IO.File]::WriteAllText($log, "Agente $nome, pasta $pasta`r`n`r`n", $UTF8)
  $p = Iniciar ([string]$ag.exe) $argumentos $pasta $log $true
  $rodando[$id] = @{ proc = $p; job = $job; fase = 'agente' }
  Status $id @{ estado = 'rodando'; fase = 'agente'; inicio = (Agora); agente = $nome }
}

# ---------- acompanhamento de PRs e execuções ----------
# A cada poucos minutos, olha no GitHub os PRs abertos e as execuções "rodando" que estão na Bancada,
# e as execuções novas nas branches desses PRs. Manda só o que mudou, em entrada/.
$RE_PR = 'github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/pull/(\d+)'
$RE_RUN = 'github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/actions/runs/(\d+)'
$jaEnviado = @{}   # url -> situação já mandada ao painel

function Situacao-Run($r) { if ([string]$r.status -ne 'completed') { 'rodando' } elseif ([string]$r.conclusion -eq 'success') { 'passou' } else { 'falhou' } }

function Acompanhar {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $f = Join-Path $dados 'bancada.json'
  if (-not (Test-Path -LiteralPath $f)) { return }
  $b = Ler-Json $f
  $gh = Resolver 'gh'
  $ops = New-Object System.Collections.ArrayList
  $runsPorUrl = @{}
  foreach ($r in @($b.runs)) { if ($r.url) { $runsPorUrl[[string]$r.url] = [string]$r.status } }
  function Mandar($url, $sit, $op) {
    if ($jaEnviado[$url] -eq $sit) { return }
    $jaEnviado[$url] = $sit; [void]$ops.Add($op)
  }
  $alvos = @()
  foreach ($t in @($b.tasks)) { foreach ($p in @($t.prs)) { $alvos += ,@('tarefa', [string]$t.id, $p) } }
  foreach ($pj in @($b.projects)) { foreach ($p in @($pj.prs)) { $alvos += ,@('projeto', [string]$pj.id, $p) } }
  $n = 0
  foreach ($a in $alvos) {
    $p = $a[2]
    if ([string]$p.state -ne 'aberto' -or [string]$p.url -notmatch $RE_PR) { continue }
    $repo = $Matches[1]; $num = $Matches[2]
    if (++$n -gt 30) { break }
    $out = & $gh pr view $num --repo $repo --json 'state,headRefName' 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $out) { continue }
    $info = ($out -join "`n") | ConvertFrom-Json
    $sit = @{ OPEN = 'aberto'; MERGED = 'merged'; CLOSED = 'fechado' }[[string]$info.state]
    if ($sit -and $sit -ne [string]$p.state) {
      $op = @{ op = 'addPR'; title = [string]$p.title; url = [string]$p.url; state = $sit }; $op[$a[0]] = $a[1]
      Mandar ([string]$p.url) $sit $op
    }
    # execuções na branch do PR (só novas ou ainda rodando na Bancada)
    if ($a[0] -eq 'tarefa' -and [string]$info.headRefName -match $RE_WF) {
      $rl = & $gh run list --repo $repo --branch ([string]$info.headRefName) --limit 10 --json 'url,status,conclusion,workflowName' 2>$null
      if ($LASTEXITCODE -eq 0 -and $rl) {
        foreach ($run in @(($rl -join "`n") | ConvertFrom-Json)) {
          $u = [string]$run.url; $atual = $runsPorUrl[$u]
          if ($atual -and $atual -ne 'rodando') { continue }
          $s2 = Situacao-Run $run
          if ($atual -eq $s2) { continue }
          $op = @{ op = 'addExecucao'; tarefa = $a[1]; workflow = [string]$run.workflowName; repo = $repo; status = $s2; url = $u }
          if (-not $atual) { $op.note = 'Achada pela ponte no PR' }
          Mandar $u $s2 $op
          $runsPorUrl[$u] = $s2
        }
      }
    }
  }
  # execuções que a Bancada ainda mostra como rodando
  $n = 0
  foreach ($r in @($b.runs)) {
    if ([string]$r.status -ne 'rodando' -or [string]$r.url -notmatch $RE_RUN) { continue }
    $repo = $Matches[1]; $rid = $Matches[2]
    if ($runsPorUrl[[string]$r.url] -ne 'rodando') { continue }
    if (++$n -gt 30) { break }
    $out = & $gh run view $rid --repo $repo --json 'status,conclusion,workflowName' 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $out) { continue }
    $info = ($out -join "`n") | ConvertFrom-Json
    $s3 = Situacao-Run $info
    if ($s3 -ne 'rodando') { Mandar ([string]$r.url) $s3 @{ op = 'addExecucao'; workflow = [string]$info.workflowName; repo = $repo; status = $s3; url = [string]$r.url } }
  }
  if ($ops.Count -gt 0) {
    $nome = 'acompanhamento-' + (Get-Date).ToString('yyyyMMddHHmmss') + '.json'
    Gravar-Json (Join-Path $dados "entrada\$nome") ([pscustomobject]@{ origem = 'acompanhamento'; resumo = ''; ops = @($ops) })
    Log "Acompanhamento: $($ops.Count) mudança(s)"
  }
}

# ---------- testes de esteira: ler workflows, vigiar execuções, rerun e ID do ClickUp ----------
# Tudo por código, sem modelo. O painel diz quais repositórios vigiar em vigiar.json.
$RE_NUM = '^\d{1,12}$'
$RE_CU = '^[A-Za-z0-9#_.-]{1,40}$'
$rerunArq = Join-Path $dados 'repos\_rerun-auto.json'
$rerunFeito = @{}
if (Test-Path -LiteralPath $rerunArq) { try { foreach ($k in @(Ler-Json $rerunArq)) { $rerunFeito[[string]$k] = $true } } catch {} }

function Trecho-On([string]$yml) {
  $linhas = $yml -split "`r?`n"; $out = @(); $dentro = $false
  foreach ($l in $linhas) {
    if (-not $dentro) { if ($l -match '^\s*["'']?on["'']?\s*:') { $dentro = $true; $out += $l } ; continue }
    if ($l -match '^[A-Za-z_"'']' ) { break }
    $out += $l; if ($out.Count -ge 40) { break }
  }
  return ($out -join "`n")
}

function Descobrir($job, [string]$id) {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $repo = [string]$job.repo
  if ($repo -notmatch $RE_REPO) { throw 'Repositório inválido.' }
  $gh = Resolver 'gh'
  $out = & $gh workflow list --repo $repo --all --json 'id,name,path,state' 2>&1
  if ($LASTEXITCODE -ne 0) { throw "O gh não conseguiu listar os workflows de $repo : $out" }
  $lista = @()
  foreach ($w in @(($out -join "`n") | ConvertFrom-Json)) {
    $trecho = ''
    $c = & $gh api "repos/$repo/contents/$($w.path)" --jq '.content' 2>$null
    if ($LASTEXITCODE -eq 0 -and $c) {
      try { $yml = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((($c -join '') -replace '\s', ''))); $trecho = Trecho-On $yml } catch {}
    }
    $lista += [pscustomobject]@{ name = [string]$w.name; path = [string]$w.path; state = [string]$w.state; trecho = $trecho }
  }
  Gravar-Json (Join-Path $dados "respostas\$id.json") ([pscustomobject]@{ job = $id; resumo = "Li $($lista.Count) workflows de $repo."; descoberta = [pscustomobject]@{ repo = $repo; workflows = @($lista) } })
  Terminar $id 'ok' @{ mensagem = "Li $($lista.Count) workflows." }
}

function Rerun($job, [string]$id) {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $repo = [string]$job.repo; $run = [string]$job.runId
  if ($repo -notmatch $RE_REPO -or $run -notmatch $RE_NUM) { throw 'Repositório ou execução inválidos.' }
  $gh = Resolver 'gh'
  $log = Join-Path $dados "logs\$id.log"
  $o = & $gh run rerun $run --failed --repo $repo 2>&1
  if ($LASTEXITCODE -ne 0) { $o = @($o) + (& $gh run rerun $run --repo $repo 2>&1) }
  [System.IO.File]::WriteAllText($log, (($o | Out-String)), $UTF8)
  if ($LASTEXITCODE -ne 0) { throw "O gh não conseguiu fazer o rerun. Veja o log." }
  Terminar $id 'ok' @{ mensagem = "Rerun da execução $run pedido." }
}

function Editar-PR($job, [string]$id) {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $repo = [string]$job.repo; $num = [string]$job.numero; $cu = [string]$job.clickup; $modelo = [string]$job.modelo; $modo = [string]$job.modo
  if ($repo -notmatch $RE_REPO -or $num -notmatch $RE_NUM -or $cu -notmatch $RE_CU) { throw 'Repositório, PR ou ID do ClickUp inválidos.' }
  if (-not $modelo) { $modelo = 'ClickUp: {id}' }
  if ($modelo.Contains('"') -or $modelo.Length -gt 200 -or -not $modelo.Contains('{id}')) { throw 'Modelo do ClickUp inválido.' }
  $gh = Resolver 'gh'
  $out = & $gh pr view $num --repo $repo --json 'title,body,baseRefName,state' 2>&1
  if ($LASTEXITCODE -ne 0) { throw "Não consegui ler o PR #$num : $out" }
  $pr = ($out -join "`n") | ConvertFrom-Json
  if ([string]$pr.state -ne 'OPEN') { throw "O PR #$num não está aberto." }
  if (@('main','master') -notcontains [string]$pr.baseRefName) { throw "O PR #$num não vai para main." }
  $titulo = [string]$pr.title; $corpo = [string]$pr.body
  if ($modo -ne 'titulo') {
    if ($corpo.Contains($cu)) { Terminar $id 'ok' @{ mensagem = 'O ID já estava no corpo do PR.' }; return }
    $tmp = Join-Path $dados "prompts\$id-corpo.md"
    [System.IO.File]::WriteAllText($tmp, $corpo + "`r`n`r`n" + $modelo.Replace('{id}', $cu).Replace('{titulo}', $titulo), $UTF8)
    $o = & $gh pr edit $num --repo $repo --body-file $tmp 2>&1
  } else {
    if ($titulo.Contains($cu)) { Terminar $id 'ok' @{ mensagem = 'O ID já estava no título do PR.' }; return }
    $novo = $modelo.Replace('{titulo}', $titulo).Replace('{id}', $cu).Replace('"', "'")
    $o = & $gh pr edit $num --repo $repo --title $novo 2>&1
  }
  [System.IO.File]::WriteAllText((Join-Path $dados "logs\$id.log"), ($o | Out-String), $UTF8)
  if ($LASTEXITCODE -ne 0) { throw 'O gh não conseguiu editar o PR. Veja o log.' }
  Terminar $id 'ok' @{ mensagem = "ID $cu colocado no PR #$num." }
}

function Vigiar {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $f = Join-Path $dados 'vigiar.json'
  if (-not (Test-Path -LiteralPath $f)) { return }
  $v = Ler-Json $f
  $gh = Resolver 'gh'
  foreach ($r in @($v.repos)) {
    $repo = [string]$r.repo
    if ($repo -notmatch $RE_REPO) { continue }
    $campos = 'databaseId,url,status,conclusion,createdAt,updatedAt,workflowName,headBranch,event,displayTitle'
    $out = & $gh run list --repo $repo --limit 40 --json ($campos + ',attempt') 2>$null
    if ($LASTEXITCODE -ne 0) { $out = & $gh run list --repo $repo --limit 40 --json $campos 2>$null }
    if ($LASTEXITCODE -ne 0 -or -not $out) { Log "Vigiar: não consegui ler as execuções de $repo"; continue }
    $runs = @(($out -join "`n") | ConvertFrom-Json)
    $prOut = & $gh pr list --repo $repo --state all --limit 30 --json 'number,url,title,state,headRefName,baseRefName,createdAt,mergedAt,isDraft' 2>$null
    $prs = @()
    if ($LASTEXITCODE -eq 0 -and $prOut) { $prs = @(($prOut -join "`n") | ConvertFrom-Json) }
    if ($r.rerunAuto) {
      $desde = if ($r.desde) { ([datetime]$r.desde).ToUniversalTime() } else { [datetime]::MaxValue }
      foreach ($run in $runs) {
        $k = [string]$run.databaseId
        if ([string]$run.status -ne 'completed' -or @('failure','timed_out','startup_failure') -notcontains [string]$run.conclusion) { continue }
        if ($run.PSObject.Properties['attempt'] -and [int]$run.attempt -gt 1) { continue }
        if ($rerunFeito[$k]) { continue }
        if (([datetime]$run.createdAt).ToUniversalTime() -lt $desde) { continue }
        $rerunFeito[$k] = $true
        Gravar-Json $rerunArq @($rerunFeito.Keys)
        & $gh run rerun $k --failed --repo $repo 2>$null | Out-Null
        Log "Rerun automático da execução $k em $repo (código $LASTEXITCODE)"
      }
    }
    Gravar-Json (Join-Path $dados ("repos\" + $repo.Replace('/', '__') + '.json')) ([pscustomobject]@{ repo = $repo; em = (Agora); emMs = [DateTimeOffset]::Now.ToUnixTimeMilliseconds(); runs = $runs; prs = $prs; rerunAuto = @($runs | Where-Object { $rerunFeito[[string]$_.databaseId] } | ForEach-Object { [string]$_.databaseId }) })
  }
}

function Matar([int]$procId) { $ErrorActionPreference = 'Continue'; & taskkill.exe /T /F /PID $procId 2>$null | Out-Null }

# ---------- radar dos repositórios ----------
# Por código: commits recentes, PRs aceitos para develop, main ou V<número> (ex.: V2.1), tags e releases.
# Roda nos horários de radar.json (escrito pelo painel) e quando o painel pede. O resumo em texto, se ligado,
# fica com um agente que só lê o arquivo gerado aqui.
$RE_BASE_RADAR = '^(develop|main|[Vv]\d+(\.\d+)*)$'
$radarEstadoArq = Join-Path $dados 'radar\_estado.json'

function GhJ([string[]]$a) {
  $ErrorActionPreference = 'Continue'
  $o = & (Resolver 'gh') @a 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $o) { return $null }
  try { return (($o -join "`n") | ConvertFrom-Json) } catch { return $null }
}
function Corta([string]$t, [int]$n) { if (-not $t) { return '' }; if ($t.Length -le $n) { return $t }; return $t.Substring(0, $n) + "`n[...cortado]" }
function Arquivos($files, [int]$porArq, [int]$max) {
  $tot = 0; $out = @()
  foreach ($f in @($files)) {
    if (-not $f) { continue }
    $p = Corta ([string]$f.patch) $porArq
    if ($tot + $p.Length -gt $max) { $p = '' }
    $tot += $p.Length
    $out += [pscustomobject]@{ arquivo = [string]$f.filename; situacao = [string]$f.status; mais = [int]$f.additions; menos = [int]$f.deletions; patch = $p }
    if ($out.Count -ge 40) { break }
  }
  return ,$out
}
function Login($u) { if ($u -and $u.login) { [string]$u.login } elseif ($u -and $u.name) { [string]$u.name } else { '' } }

function Radar-Repo([string]$repo, [datetime]$desde, $estadoRepo) {
  $ErrorActionPreference = 'Continue'
  $desdeIso = $desde.ToString('yyyy-MM-ddTHH:mm:ssZ')
  $erros = @()
  $info = GhJ @('api', "repos/$repo")
  if (-not $info) { return [pscustomobject]@{ repo = $repo; desde = $desdeIso; erros = @('Não consegui ler o repositório (acesso ou nome).'); commits = @(); prs = @(); tags = @(); tagsConhecidas = @($estadoRepo.tags) } }
  $padrao = [string]$info.default_branch

  # commits na develop e na branch padrão
  $vistos = @{}; $commits = @()
  foreach ($br in @('develop', $padrao) | Select-Object -Unique) {
    $lista = GhJ @('api', "repos/$repo/commits?sha=$br&since=$desdeIso&per_page=30")
    foreach ($c in @($lista)) {
      if (-not $c -or $vistos[[string]$c.sha]) { continue }
      $vistos[[string]$c.sha] = $true
      if ($commits.Count -ge 20) { break }
      $det = GhJ @('api', "repos/$repo/commits/$($c.sha)")
      $commits += [pscustomobject]@{ sha = [string]$c.sha; branch = $br; mensagem = [string]$c.commit.message; autor = $(if ($c.author) { Login $c.author } else { [string]$c.commit.author.name }); data = [string]$c.commit.author.date; url = [string]$c.html_url
        mais = $(if ($det) { [int]$det.stats.additions } else { 0 }); menos = $(if ($det) { [int]$det.stats.deletions } else { 0 }); arquivos = $(if ($det) { Arquivos $det.files 1500 8000 } else { @() }) }
    }
  }

  # PRs aceitos (merged) para develop, main ou V<número>
  $prs = @()
  $lista = GhJ @('pr', 'list', '--repo', $repo, '--state', 'merged', '--search', "merged:>=$desdeIso", '--limit', '50', '--json', 'number,title,author,baseRefName,headRefName,mergedAt,mergedBy,url,additions,deletions,changedFiles,body')
  foreach ($pr in @($lista)) {
    if (-not $pr -or [string]$pr.baseRefName -notmatch $RE_BASE_RADAR) { continue }
    if ($prs.Count -ge 20) { break }
    $fs = GhJ @('api', "repos/$repo/pulls/$($pr.number)/files?per_page=60")
    $prs += [pscustomobject]@{ numero = [int]$pr.number; titulo = [string]$pr.title; autor = (Login $pr.author); aceitoPor = (Login $pr.mergedBy); de = [string]$pr.headRefName; para = [string]$pr.baseRefName; aceitoEm = [string]$pr.mergedAt; url = [string]$pr.url
      mais = [int]$pr.additions; menos = [int]$pr.deletions; nArquivos = [int]$pr.changedFiles; descricao = (Corta ([string]$pr.body) 3000); arquivos = (Arquivos $fs 1500 12000) }
  }

  # tags e releases novas
  $conhecidas = @{}; foreach ($t in @($estadoRepo.tags)) { if ($t) { $conhecidas[[string]$t] = $true } }
  $primeira = ($conhecidas.Count -eq 0)
  $tagsLista = @(GhJ @('api', "repos/$repo/tags?per_page=30"))
  $rels = @{}
  foreach ($r in @(GhJ @('release', 'list', '--repo', $repo, '--limit', '30', '--json', 'tagName,name,createdAt,publishedAt,isDraft,isPrerelease'))) { if ($r) { $rels[[string]$r.tagName] = $r } }
  $tags = @()
  for ($i = 0; $i -lt $tagsLista.Count; $i++) {
    $t = $tagsLista[$i]; if (-not $t) { continue }
    $nome = [string]$t.name
    if ($conhecidas[$nome]) { continue }
    if ($tags.Count -ge 10) { break }
    $c = GhJ @('api', "repos/$repo/commits/$($t.commit.sha)")
    $data = if ($c) { [string]$c.commit.committer.date } else { '' }
    if ($primeira -and (-not $data -or ([datetime]$data).ToUniversalTime() -lt $desde)) { continue }
    $rel = $rels[$nome]; $autor = ''; $notas = ''; $relUrl = ''
    if ($rel) {
      $rv = GhJ @('release', 'view', $nome, '--repo', $repo, '--json', 'author,body,url,createdAt')
      if ($rv) { $autor = Login $rv.author; $notas = Corta ([string]$rv.body) 3000; $relUrl = [string]$rv.url; $data = [string]$rv.createdAt }
    }
    if (-not $autor -and $c) { $autor = $(if ($c.author) { Login $c.author } else { [string]$c.commit.author.name }) + ' (autor do commit)' }
    $ant = if ($i + 1 -lt $tagsLista.Count) { [string]$tagsLista[$i + 1].name } else { '' }
    $msgs = @(); $arqs = @()
    if ($ant) {
      $cmp = GhJ @('api', "repos/$repo/compare/$ant...$nome")
      if ($cmp) { $msgs = @($cmp.commits | Select-Object -Last 40 | ForEach-Object { ([string]$_.commit.message -split "`n")[0] }); $arqs = Arquivos $cmp.files 1200 12000 }
    }
    $tags += [pscustomobject]@{ tag = $nome; release = $(if ($rel) { [string]$rel.name } else { '' }); preRelease = [bool]($rel -and $rel.isPrerelease); autor = $autor; data = $data; url = $relUrl; anterior = $ant; notas = $notas; commits = $msgs; arquivos = $arqs }
  }
  return [pscustomobject]@{ repo = $repo; desde = $desdeIso; erros = $erros; commits = $commits; prs = $prs; tags = $tags; tagsConhecidas = @($tagsLista | Where-Object { $_ } | ForEach-Object { [string]$_.name }) }
}

function Radar-Rodar([string]$motivo) {
  $ErrorActionPreference = 'Continue'
  $f = Join-Path $dados 'radar.json'
  if (-not (Test-Path -LiteralPath $f)) { return $null }
  $cfgR = Ler-Json $f
  $estado = if (Test-Path -LiteralPath $radarEstadoArq) { Ler-Json $radarEstadoArq } else { [pscustomobject]@{} }
  $agoraUtc = (Get-Date).ToUniversalTime()
  $res = @(); $novoEstado = @{}
  foreach ($repo in @($cfgR.repos)) {
    $repo = ([string]$repo).Trim()
    if ($repo -notmatch $RE_REPO) { continue }
    $er = $estado.PSObject.Properties[$repo]
    $er = if ($er) { $er.Value } else { [pscustomobject]@{ ultima = ''; tags = @() } }
    $desde = if ($er.ultima) { ([datetime]$er.ultima).ToUniversalTime() } else { $agoraUtc.AddHours(-24) }
    try { $r = Radar-Repo $repo $desde $er } catch { $r = [pscustomobject]@{ repo = $repo; desde = ''; erros = @($_.Exception.Message); commits = @(); prs = @(); tags = @(); tagsConhecidas = @($er.tags) } }
    $res += $r
    $ok = -not @($r.erros).Count
    $novoEstado[$repo] = [pscustomobject]@{ ultima = $(if ($ok) { $agoraUtc.ToString('yyyy-MM-ddTHH:mm:ssZ') } else { [string]$er.ultima }); tags = @($r.tagsConhecidas) }
  }
  foreach ($p in $estado.PSObject.Properties) { if (-not $novoEstado.ContainsKey($p.Name)) { $novoEstado[$p.Name] = $p.Value } }
  $id = (Get-Date).ToString('yyyyMMdd-HHmm')
  $saida = [pscustomobject]@{ id = $id; em = (Agora); motivo = $motivo; repos = @($res | ForEach-Object { $_ | Select-Object repo, desde, erros, commits, prs, tags }) }
  Gravar-Json (Join-Path $dados "radar\$id.json") $saida
  Gravar-Json $radarEstadoArq ([pscustomobject]$novoEstado)
  Gravar-Json (Join-Path $dados 'radar\_ultima.json') ([pscustomobject]@{ em = (Agora); id = $id; motivo = $motivo })
  Log "Radar $id ($motivo): $($res.Count) repositório(s)"
  # resumo pelo agente, se ligado e se houve novidade
  $novidade = @($res | Where-Object { @($_.commits).Count -or @($_.prs).Count -or @($_.tags).Count }).Count
  $ag = [string]$cfgR.resumo.agente
  if ($cfgR.resumo.ligado -and $novidade -and $ag -and $cfg.agentes.PSObject.Properties[$ag]) {
    $jid = 'r' + $id.Replace('-', '')
    $instr = "Tipo de pedido: resumirRadar`r`n`r`nLeia $dados\radar\$id.json. Ele tem, por repositório, commits recentes, PRs aceitos para develop, main ou V<número>, e tags/releases novas, com os arquivos e trechos do diff.`r`n" +
      "Para cada commit, PR e tag/release, escreva em português um resumo curto do que muda no código e no funcionamento da aplicação. Para cada repositório com novidade, escreva também um resumo geral de uma ou duas frases.`r`n" +
      "Responda em $dados\respostas\$jid.json no formato:`r`n{ ""radarResumo"": { ""arquivo"": ""$id"", ""repos"": [ { ""repo"": ""org/repo"", ""geral"": ""..."", ""itens"": [ { ""tipo"": ""commit|pr|tag"", ""ref"": ""sha, número do PR ou nome da tag"", ""resumo"": ""..."" } ] } ] } }`r`n" +
      "Não rode comandos e não mude nada nos repositórios: tudo de que precisa está no arquivo."
    Gravar-Json (Join-Path $dados "fila\$jid.json") ([pscustomobject]@{ id = $jid; tipo = 'resumirRadar'; agente = $ag; alvo = $null; pedido = ''; radar = $id; instrucoes = $instr; criado = (Agora) })
  }
  return $id
}

function Radar-Devido {
  $f = Join-Path $dados 'radar.json'
  if (-not (Test-Path -LiteralPath $f)) { return $false }
  $cfgR = Ler-Json $f
  $ult = Join-Path $dados 'radar\_ultima.json'
  $ultimaEm = if (Test-Path -LiteralPath $ult) { [datetime](Ler-Json $ult).em } else { [datetime]::MinValue }
  $agora = Get-Date
  foreach ($h in @($cfgR.horarios)) {
    if ([string]$h -notmatch '^(\d{1,2}):(\d{2})$') { continue }
    $slot = $agora.Date.AddHours([int]$Matches[1]).AddMinutes([int]$Matches[2])
    if ($agora -ge $slot -and $ultimaEm -lt $slot -and ($agora - $slot).TotalHours -lt 6) { return $true }
  }
  return $false
}

# Teste da ponte: confere o que existe na máquina, sem rodar nenhum agente
function Diagnostico($job, [string]$id) {
  $ErrorActionPreference = 'Continue'
  $L = @("PowerShell $($PSVersionTable.PSVersion)", "Política de execução: $(Get-ExecutionPolicy)", "Pasta de dados: $dados")
  foreach ($n in @($cfg.agentes.PSObject.Properties.Name)) {
    $exe = [string]$cfg.agentes.$n.exe
    $c = Get-Command $exe -ErrorAction SilentlyContinue | Select-Object -First 1
    $L += "$n ($exe): " + $(if ($c) { "achei em $($c.Source)" } else { 'não achei no PATH' })
  }
  $g = Get-Command gh -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($g) { & $g.Source auth status *> $null; $L += 'gh: achei; login ' + $(if ($LASTEXITCODE -eq 0) { 'ok' } else { 'não feito ou vencido' }) } else { $L += 'gh: não achei no PATH' }
  if ($cfg.pastasRepos) {
    foreach ($k in $cfg.pastasRepos.PSObject.Properties) {
      $pp = [Environment]::ExpandEnvironmentVariables([string]$k.Value)
      $L += "Repositório $($k.Name): " + $(if (Test-Path -LiteralPath $pp) { 'pasta ok' } else { "pasta não existe ($pp)" })
    }
  }
  [System.IO.File]::WriteAllText((Join-Path $dados "logs\$id.log"), ($L -join "`r`n"), $UTF8)
  Terminar $id 'ok' @{ mensagem = ($L -join ' · ') }
}

function Arquivo-Workflow([string]$n) { if ($n -match '\.ya?ml$') { $n } else { "$n.yml" } }

function Iniciar-Esteira($job, [string]$id) {
  $wf = $job.workflow
  $repo = [string]$wf.repo; $nome = [string]$wf.nome; $ref = if ($wf.ref) { [string]$wf.ref } else { 'main' }
  if ($repo -notmatch $RE_REPO -or $nome -notmatch $RE_WF -or $ref -notmatch $RE_WF) { throw 'Workflow, repositório ou branch com caracteres inválidos.' }
  $log = Join-Path $dados "logs\$id.log"
  [System.IO.File]::WriteAllText($log, "Disparando $nome em $repo ($ref)`r`n", $UTF8)
  $p = Iniciar 'gh' @('workflow','run',(Arquivo-Workflow $nome),'--repo',$repo,'--ref',$ref) (Join-Path $dados 'trabalho') $log $true
  $rodando[$id] = @{ proc = $p; job = $job; fase = 'disparo'; repo = $repo; nome = $nome; ref = $ref; desde = (Get-Date).ToUniversalTime().AddSeconds(-20) }
  Status $id @{ estado = 'rodando'; fase = 'disparo'; inicio = (Agora) }
}

function Achar-Run($r) {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $gh = Resolver 'gh'
  for ($i = 0; $i -lt 8; $i++) {
    Start-Sleep -Seconds 4
    $out = & $gh run list --workflow (Arquivo-Workflow $r.nome) --repo $r.repo --branch $r.ref --event workflow_dispatch --limit 5 --json 'databaseId,url,createdAt' 2>$null
    if ($LASTEXITCODE -eq 0 -and $out) {
      $lista = ($out -join "`n") | ConvertFrom-Json
      $novo = $lista | Where-Object { ([datetime]$_.createdAt).ToUniversalTime() -ge $r.desde } | Select-Object -First 1
      if ($novo) { return $novo }
    }
  }
  return $null
}

function Terminar([string]$id, [string]$estado, [hashtable]$extra) {
  $campos = @{ estado = $estado; fim = (Agora) }
  if ($extra) { foreach ($k in $extra.Keys) { $campos[$k] = $extra[$k] } }
  Status $id $campos
  $f = Join-Path $dados "fila\$id.json"
  if (Test-Path -LiteralPath $f) { Move-Item -LiteralPath $f -Destination (Join-Path $dados "arquivo\fila-$id.json") -Force }
  $rodando.Remove($id)
}

function Ao-Sair([string]$id) {
  # gh escreve avisos no stderr; com Stop o PowerShell 5.1 trataria isso como erro
  $ErrorActionPreference = 'Continue'
  $r = $rodando[$id]
  $codigo = $r.proc.ExitCode
  if ($r.fase -eq 'agente') {
    $temResposta = Test-Path -LiteralPath (Join-Path $dados "respostas\$id.json")
    if ($codigo -eq 0) {
      $msg = if ($temResposta) { '' } else { 'O agente terminou sem escrever a resposta. Veja o log.' }
      Terminar $id 'ok' @{ codigo = $codigo; resposta = $temResposta; mensagem = $msg }
    } else {
      Terminar $id 'erro' @{ codigo = $codigo; resposta = $temResposta; mensagem = "O agente saiu com código $codigo. Veja o log." }
    }
  }
  elseif ($r.fase -eq 'disparo') {
    if ($codigo -ne 0) { Terminar $id 'erro' @{ codigo = $codigo; mensagem = 'O gh não conseguiu disparar o workflow. Veja o log.' }; return }
    $run = Achar-Run $r
    if (-not $run) { Terminar $id 'erro' @{ mensagem = 'Disparei o workflow, mas não achei a execução no GitHub.' }; return }
    $log = Join-Path $dados "logs\$id.log"
    [System.IO.File]::AppendAllText($log, "Execução: $($run.url)`r`n", $UTF8)
    $p = Iniciar 'gh' @('run','watch',[string]$run.databaseId,'--repo',$r.repo,'--exit-status','--interval','15') (Join-Path $dados 'trabalho') $log $true
    $r.proc = $p; $r.fase = 'acompanhando'; $r.runId = $run.databaseId
    Status $id @{ fase = 'acompanhando'; runId = [string]$run.databaseId; runUrl = [string]$run.url }
  }
  elseif ($r.fase -eq 'acompanhando') {
    $gh = Resolver 'gh'
    $conc = ''
    $out = & $gh run view ([string]$r.runId) --repo $r.repo --json conclusion 2>$null
    if ($LASTEXITCODE -eq 0 -and $out) { $conc = [string](($out -join "`n") | ConvertFrom-Json).conclusion }
    $ok = ($conc -eq 'success') -or (-not $conc -and $codigo -eq 0)
    Terminar $id ($(if ($ok) { 'ok' } else { 'erro' })) @{ codigo = $codigo; conclusao = $conc; mensagem = $(if ($ok) { '' } else { "Workflow terminou: $conc" }) }
  }
}

function Iniciar-Pedido([System.IO.FileInfo]$arq) {
  $id = $arq.BaseName
  if ($id -notmatch $RE_ID) { Log "Ignorado: nome inválido $($arq.Name)"; Move-Item -LiteralPath $arq.FullName -Destination (Join-Path $dados "arquivo\invalido-$($arq.Name)") -Force; return }
  try {
    $job = Ler-Json $arq.FullName
    if ([string]$job.id -ne $id) { throw 'O id do pedido não bate com o nome do arquivo.' }
    if ($job.tipo -eq 'esteira') { Iniciar-Esteira $job $id }
    elseif ($job.tipo -eq 'radar') { Status $id @{ estado = 'rodando'; inicio = (Agora) }; $rid = Radar-Rodar 'pedido no painel'; Terminar $id 'ok' @{ mensagem = $(if ($rid) { "Radar $rid pronto." } else { 'Sem radar.json: salve a lista de repositórios no painel.' }) } }
    elseif ($job.tipo -eq 'diagnostico') { Status $id @{ estado = 'rodando'; inicio = (Agora) }; Diagnostico $job $id }
    elseif ($job.tipo -eq 'descobrir') { Status $id @{ estado = 'rodando'; inicio = (Agora) }; Descobrir $job $id }
    elseif ($job.tipo -eq 'rerun') { Status $id @{ estado = 'rodando'; inicio = (Agora) }; Rerun $job $id }
    elseif ($job.tipo -eq 'editarPR') { Status $id @{ estado = 'rodando'; inicio = (Agora) }; Editar-PR $job $id }
    elseif ($TIPOS_AGENTE -contains [string]$job.tipo) { Iniciar-Agente $job $id }
    else { throw "Tipo de pedido desconhecido: $($job.tipo)" }
    Log "Iniciado $id ($($job.tipo))"
  } catch {
    Log "Erro ao iniciar $id : $($_.Exception.Message)"
    $rodando.Remove($id)
    Terminar $id 'erro' @{ mensagem = $_.Exception.Message }
  }
}

# Pedidos que ficaram "rodando" de uma ponte anterior
Get-ChildItem -LiteralPath (Join-Path $dados 'status') -Filter '*.json' | ForEach-Object {
  try { $s = Ler-Json $_.FullName; if ($s.estado -eq 'rodando') { Terminar $_.BaseName 'erro' @{ mensagem = 'A ponte foi reiniciada no meio da execução.' } } } catch {}
}

Log "Ponte iniciada. Dados em $dados"
$proxAcomp = (Get-Date).AddSeconds(20)
$proxVigia = Get-Date
$proxRadar = (Get-Date).AddSeconds(30)
$iniciada = Agora
while ($true) {
  try {
    Gravar-Json (Join-Path $dados 'ponte.json') ([pscustomobject]@{
      versao = $VERSAO; pid = $PID; iniciada = $iniciada; em = (Agora)
      emMs = [DateTimeOffset]::Now.ToUnixTimeMilliseconds()
      rodando = @($rodando.Keys); agentes = @($cfg.agentes.PSObject.Properties.Name)
      repos = @(if ($cfg.pastasRepos) { $cfg.pastasRepos.PSObject.Properties.Name })
    })

    # Cancelamentos e pedido para parar a ponte
    foreach ($c in Get-ChildItem -LiteralPath (Join-Path $dados 'cancelar') -File) {
      $cid = $c.BaseName
      Remove-Item -LiteralPath $c.FullName -Force
      if ($cid -eq '_ponte') {
        foreach ($k in @($rodando.Keys)) { Matar $rodando[$k].proc.Id; Terminar $k 'cancelado' @{ mensagem = 'Ponte parada pelo painel.' } }
        Log 'Ponte parada pelo painel.'
        Remove-Item -LiteralPath (Join-Path $dados 'ponte.json') -Force -ErrorAction SilentlyContinue
        exit 0
      }
      if ($rodando.ContainsKey($cid)) {
        Matar $rodando[$cid].proc.Id
        Terminar $cid 'cancelado' @{ mensagem = 'Cancelado pelo painel.' }
      } elseif ($cid -match $RE_ID -and (Test-Path -LiteralPath (Join-Path $dados "fila\$cid.json"))) {
        Terminar $cid 'cancelado' @{ mensagem = 'Cancelado antes de começar.' }
      }
    }

    # Execuções que terminaram
    foreach ($k in @($rodando.Keys)) {
      if ($rodando[$k].proc.HasExited) {
        try { Ao-Sair $k } catch { Log "Erro ao fechar $k : $($_.Exception.Message)"; Terminar $k 'erro' @{ mensagem = $_.Exception.Message } }
      }
    }

    # Radar dos repositórios nos horários do painel
    if ((Get-Date) -ge $proxRadar) {
      try { if (Radar-Devido) { $null = Radar-Rodar 'horário' } } catch { Log "Erro no radar: $($_.Exception.Message)" }
      $proxRadar = (Get-Date).AddMinutes(1)
    }

    # Repositórios de teste: execuções e PRs a cada vigiarSeg segundos
    if ($vigiarSeg -gt 0 -and (Get-Date) -ge $proxVigia) {
      try { Vigiar } catch { Log "Erro ao vigiar: $($_.Exception.Message)" }
      $proxVigia = (Get-Date).AddSeconds($vigiarSeg)
    }

    # PRs e execuções no GitHub
    if ($acompMin -gt 0 -and (Get-Date) -ge $proxAcomp) {
      try { Acompanhar } catch { Log "Erro no acompanhamento: $($_.Exception.Message)" }
      $proxAcomp = (Get-Date).AddMinutes($acompMin)
    }

    # Pedidos novos, do mais antigo para o mais novo
    if ($rodando.Count -lt $maxParalelo) {
      $novos = Get-ChildItem -LiteralPath (Join-Path $dados 'fila') -Filter '*.json' | Sort-Object LastWriteTime |
        Where-Object { -not $rodando.ContainsKey($_.BaseName) -and -not (Test-Path -LiteralPath (Join-Path $dados "status\$($_.BaseName).json")) }
      foreach ($a in $novos) {
        if ($rodando.Count -ge $maxParalelo) { break }
        Iniciar-Pedido $a
      }
    }
  } catch {
    Log "Erro no ciclo: $($_.Exception.Message)"
  }
  Start-Sleep -Seconds $intervalo
}
