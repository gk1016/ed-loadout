# Forge (git.tacops.io) git + API calls for a forge code wave, with the token in
# $env:FORGE_TOKEN (a write:repository token, set by the lane). Repo from
# $env:FORGE_REPO or the `forge` remote. Pushes go to the forge by URL, never to
# any GitHub remote. The token is never printed: header / extraHeader only.
#
#   forge.ps1 push [-Force] <refspec>...          git push <forge url> <refspec>... (cwd repo)
#   forge.ps1 branch-exists <branch>              prints yes|no; exit 0 either way
#   forge.ps1 pr -Title <t> -BodyFile <f> -Head <branch> [-Base main]
#                                                 draft PR ('WIP: ' prefix); prints PR_URL=<url>
param(
  [Parameter(Mandatory = $true, Position = 0)][ValidateSet('push', 'branch-exists', 'pr')][string]$Op,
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
}
exit 0
