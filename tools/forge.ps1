# Forge (git.tacops.io) git + API calls for a forge code wave, with the token in
# $env:FORGE_TOKEN (a write:repository token, set by the lane). Repo from
# $env:FORGE_REPO or the `forge` remote. Pushes go to the forge by URL, never to
# any GitHub remote. The token is never printed: header / extraHeader only.
#
#   forge.ps1 push [-Force] <refspec>...          git push <forge url> <refspec>... (cwd repo)
#   forge.ps1 branch-exists <branch>              prints yes|no; exit 0 either way
#   forge.ps1 pr -Title <t> -BodyFile <f> -Head <branch> [-Base main]
#                                                 draft PR ('WIP: ' prefix); prints PR_URL=<url>
#   forge.ps1 decide "<text>"                     Graham has to decide something: posts
#                                                 "[<repo>] Decide: <text>" on the lane issue, labels it
#                                                 needs-graham, then sends the same line to Discord.
#                                                 Comment first, label second.
# decide only: $env:LANE_ISSUE (default: .gitea/forge-lane.env, then 1); the webhook in
# $env:DISCORD_WEBHOOK or $env:HOOK (never printed); the issue calls use $env:FORGE_ISSUE_TOKEN,
# else the run's $env:ACTIONS_RUNTIME_TOKEN, else FORGE_TOKEN (a wave's FORGE_TOKEN is
# write:repository only: 403 on issues; the run token can).
param(
  [Parameter(Mandatory = $true, Position = 0)][ValidateSet('push', 'branch-exists', 'pr', 'decide')][string]$Op,
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest,
  [switch]$Force,
  [string]$Title,
  [string]$BodyFile,
  [string]$Head,
  [string]$Base = 'main'
)
$ErrorActionPreference = 'Stop'
$forge = if ($env:FORGE) { $env:FORGE.TrimEnd('/') } else { 'https://git.tacops.io' }
$repo = $env:FORGE_REPO
if (-not $repo) {
  $u = (git remote get-url forge 2>$null); if (-not $u) { $u = (git remote get-url origin 2>$null) }
  if ($u -match '([^/:]+/[^/]+?)(\.git)?$') { $repo = $Matches[1] }
}
if (-not $repo) { throw 'FORGE_REPO is not set and no forge/origin remote names the repo' }
$api = "$forge/api/v1/repos/$repo"
if (-not $env:FORGE_TOKEN) { throw 'FORGE_TOKEN is not set (only a forge code-wave run has it)' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$h = @{ Authorization = "token $env:FORGE_TOKEN" }
function Hide([string]$s) { if ($env:FORGE_TOKEN) { $s.Replace($env:FORGE_TOKEN, '***') } else { $s } }

switch ($Op) {
  'push' {
    if (-not $Rest -or -not $Rest.Count) { throw 'push: no refspec' }
    $auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$env:FORGE_TOKEN"))
    $env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'
    foreach ($v in 'GIT_TRACE', 'GIT_TRACE2', 'GIT_TRACE2_EVENT', 'GIT_TRACE2_PERF', 'GIT_TRACE_CURL', 'GIT_TRACE_PACKET', 'GIT_CURL_VERBOSE') { Remove-Item "Env:$v" -ErrorAction SilentlyContinue }
    $args2 = @('-c', 'credential.helper=', '-c', "http.extraHeader=Authorization: basic $auth", 'push', '-q')
    if ($Force) { $args2 += '--force' }
    $args2 += "$forge/$repo.git"
    $args2 += $Rest
    $ErrorActionPreference = 'Continue'
    $out = @(& git @args2 2>&1 | ForEach-Object { (Hide "$_").Replace($auth, '***') })
    $rc = $LASTEXITCODE
    $out | ForEach-Object { Write-Output $_ }
    if ($rc -ne 0) { throw "forge push failed (rc $rc): $($Rest -join ' ')" }
    Write-Output "forge: pushed $($Rest -join ' ')"
  }
  'branch-exists' {
    if (-not $Rest -or $Rest.Count -ne 1) { throw 'branch-exists: one branch name' }
    $b = [Uri]::EscapeDataString($Rest[0])
    try { Invoke-RestMethod -Uri "$api/branches/$b" -Headers $h -TimeoutSec 30 | Out-Null; Write-Output 'yes' }
    catch {
      $code = 0; if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
      if ($code -eq 404) { Write-Output 'no' } else { throw "forge GET branch failed (HTTP $code): $(Hide $_.Exception.Message)" }
    }
  }
  'pr' {
    if (-not $Title -or -not $Head -or -not $BodyFile) { throw 'pr: -Title, -Head and -BodyFile are required' }
    $body = [IO.File]::ReadAllText((Resolve-Path $BodyFile))
    $t = if ($Title -match '^(WIP:|\[WIP\])') { $Title } else { "WIP: $Title" }
    $json = @{ title = $t; body = $body; head = $Head; base = $Base } | ConvertTo-Json -Compress
    try { $pr = Invoke-RestMethod -Uri "$api/pulls" -Method Post -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) -TimeoutSec 60 }
    catch {
      $code = 0; if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
      throw "forge PR create failed (HTTP $code; stop-and-ask: no personal token substituted): $(Hide $_.Exception.Message)"
    }
    Write-Output "PR_URL=$($pr.html_url)"
  }
  'decide' {
    $text = ("$($Rest -join ' ')" -replace '[\r\n]+', ' ').Trim()
    if (-not $text) { throw 'decide: no text (forge.ps1 decide "<what Graham has to decide>")' }
    if ($text.Length -gt 1800) { $text = $text.Substring(0, 1800) }
    $issue = "$env:LANE_ISSUE"
    if (-not $issue -and (Test-Path -LiteralPath '.gitea/forge-lane.env')) {
      $m = Select-String -LiteralPath '.gitea/forge-lane.env' -Pattern '^LANE_ISSUE=(\d+)' | Select-Object -Last 1
      if ($m) { $issue = $m.Matches[0].Groups[1].Value }
    }
    if ($issue -notmatch '^\d+$') { $issue = '1' }
    $itok = if ($env:FORGE_ISSUE_TOKEN) { $env:FORGE_ISSUE_TOKEN } elseif ($env:ACTIONS_RUNTIME_TOKEN) { $env:ACTIONS_RUNTIME_TOKEN } else { $env:FORGE_TOKEN }
    $ih = @{ Authorization = "token $itok" }
    $line = "[$(($repo -split '/')[-1])] Decide: $text"
    function Code($e) { if ($e.Exception.Response) { [int]$e.Exception.Response.StatusCode } else { 0 } }
    function ICall([string]$Path, $Obj) {
      Invoke-RestMethod -Uri "$api/$Path" -Method Post -Headers $ih -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes(($Obj | ConvertTo-Json -Compress))) -TimeoutSec 60
    }
    try { ICall "issues/$issue/comments" @{ body = $line } | Out-Null }
    catch { throw "decide: forge comment on #$issue failed (HTTP $(Code $_))" }
    Write-Output "forge: Decide line on #$issue"
    # the label by id (created if the repo has none: forge repos are born without it)
    $lab = $true
    try {
      $all = Invoke-RestMethod -Uri "$api/labels?limit=100" -Headers $ih -TimeoutSec 30
      $l = $all | ForEach-Object { $_ } | Where-Object { $_.name -eq 'needs-graham' } | Select-Object -First 1
      if (-not $l) { $l = ICall 'labels' @{ name = 'needs-graham'; color = '#b60205'; description = 'Waiting on Graham' } }
      ICall "issues/$issue/labels" @{ labels = @([int64]$l.id) } | Out-Null
      Write-Output "forge: #$issue labelled needs-graham"
    }
    catch { $lab = $false; Write-Output "decide: needs-graham not set on #$issue (HTTP $(Code $_))" }
    $hook = if ($env:DISCORD_WEBHOOK) { $env:DISCORD_WEBHOOK } else { $env:HOOK }
    if (-not $hook) { throw 'decide: no DISCORD_WEBHOOK/HOOK in the environment; Discord not told (the issue has the line)' }
    $msg = @{ content = "$([char]0x2192) $line`n$forge/$repo/issues/$issue"; allowed_mentions = @{ parse = @() } } | ConvertTo-Json -Compress -Depth 4
    try { Invoke-RestMethod -Uri $hook -Method Post -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($msg)) -TimeoutSec 30 | Out-Null }
    catch { throw "decide: discord post failed (HTTP $(Code $_))" }
    Write-Output 'discord: Decide line sent'
    if (-not $lab) { throw "decide: needs-graham not set on #$issue" }
  }
}
exit 0
