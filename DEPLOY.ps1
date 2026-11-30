# Windows PowerShell 5.1+; initial deployment, not a general update installer.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
function Invoke-Checked([string]$Exe, [string[]]$Arguments) {
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed (exit $LASTEXITCODE): $($Arguments -join ' ')" }
}
function Capture([string]$Exe, [string[]]$Arguments) {
    $result = & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe failed (exit $LASTEXITCODE): $($Arguments -join ' ')" }
    return ($result -join "`n").Trim()
}
try {
    $src = $PSScriptRoot
    $local = 'C:\codex\PersonalLauncher'
    $repoName = 'PersonalLauncher-iOS'
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git not installed. Install Git for Windows and rerun.' }
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { throw 'Install GitHub CLI from https://cli.github.com/ then rerun.' }
        Write-Host 'Installing official GitHub CLI using winget...'
        Invoke-Checked 'winget' @('install','--id','GitHub.cli','--exact','--source','winget','--accept-package-agreements','--accept-source-agreements')
        $env:Path = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User') + ';' + $env:Path
        if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'GitHub CLI installed; reopen PowerShell and rerun the same command.' }
    }
    & gh auth status --hostname github.com
    if ($LASTEXITCODE -ne 0) { Invoke-Checked 'gh' @('auth','login','--hostname','github.com','--git-protocol','https','--web','--scopes','repo,workflow') }
    $owner = Capture 'gh' @('api','user','--jq','.login')
    if ($owner -notmatch '^[A-Za-z0-9-]+$') { throw 'Unexpected GitHub account.' }
    if ($owner -ne 'Ihitu25052') { throw "Signed in as $owner, expected Ihitu25052. Switch GitHub CLI account and rerun." }
    $repo = "$owner/$repoName"
    $remote = "https://github.com/$repo.git"
    Write-Host "Target: $repo (private), $local"
    Invoke-Checked 'gh' @('auth','setup-git','--hostname','github.com')
    $repos = Capture 'gh' @('api','--paginate','user/repos?affiliation=owner&per_page=100','--jq','.[].full_name')
    $exists = ($repos -split "`n") -contains $repo
    if (Test-Path -LiteralPath $local) {
        if (-not (Test-Path -LiteralPath (Join-Path $local '.git') -PathType Container)) { throw 'Target folder already exists without .git. Nothing overwritten.' }
        if ((Capture 'git' @('-C',$local,'remote','get-url','origin')) -ne $remote) { throw 'Unexpected origin. Nothing overwritten.' }
        if ((Capture 'git' @('-C',$local,'branch','--show-current')) -ne 'main') { throw 'Expected main branch.' }
        if (Capture 'git' @('-C',$local,'status','--porcelain','--untracked-files=all')) { throw 'Local repository has changes. Nothing overwritten.' }
        # Only permit reruns of this identical baseline package. Never apply this initial installer over a newer project.
        $expected = @(Get-ChildItem -LiteralPath $src -Recurse -Force -File | ForEach-Object { $_.FullName.Substring($src.Length+1).Replace('\','/') })
        $tracked = @((Capture 'git' @('-C',$local,'ls-files')) -split "`n")
        if (Compare-Object ($expected | Sort-Object) ($tracked | Sort-Object)) { throw 'Existing project differs from this baseline. Use a scoped update package instead.' }
        foreach ($rel in $expected) {
            if ((Get-FileHash -LiteralPath (Join-Path $src $rel)).Hash -ne (Get-FileHash -LiteralPath (Join-Path $local $rel)).Hash) { throw "Existing file differs: $rel. Nothing overwritten." }
        }
        if (-not $exists) { throw 'Local repo exists but remote not found; inspect before retrying.' }
    } else {
        if ($exists) { throw 'Remote already exists but local folder is missing. Refusing to overwrite an existing project.' }
        New-Item -ItemType Directory -Path $local -Force | Out-Null
        Get-ChildItem -LiteralPath $src -Force | Copy-Item -Destination $local -Recurse -Force
        Invoke-Checked 'git' @('-C',$local,'init','-b','main')
        Invoke-Checked 'git' @('-C',$local,'config','core.autocrlf','false')
        $identity = Capture 'gh' @('api','user','--jq','.id')
        if ($identity -notmatch '^\d+$') { throw 'Invalid account ID.' }
        Invoke-Checked 'git' @('-C',$local,'config','user.name',$owner)
        Invoke-Checked 'git' @('-C',$local,'config','user.email',"$identity+$owner@users.noreply.github.com")
        Invoke-Checked 'git' @('-C',$local,'add','--all')
        $staged = Capture 'git' @('-C',$local,'diff','--cached','--name-only')
        if ($staged -match '(?im)\.(ipa|p12|mobileprovision|pem|key|pfx)$|(^|/)\.env($|\.)') { throw 'Forbidden sensitive/binary file staged.' }
        Invoke-Checked 'git' @('-C',$local,'diff','--cached','--check')
        Invoke-Checked 'git' @('-C',$local,'commit','-m','Initial PersonalLauncher V0.3 runtime probe')
        Invoke-Checked 'gh' @('repo','create',$repo,'--private','--source',$local,'--remote','origin')
    }
    $visibility = Capture 'gh' @('repo','view',$repo,'--json','visibility','--jq','.visibility')
    if ($visibility -ne 'PRIVATE') { throw 'Repository is not private. Push blocked.' }
    Invoke-Checked 'git' @('-C',$local,'push','-u','origin','main')
    $sha = Capture 'git' @('-C',$local,'rev-parse','HEAD')
    $remoteSha = Capture 'gh' @('api',"repos/$repo/commits/main",'--jq','.sha')
    if ($sha -ne $remoteSha) { throw 'Remote commit does not match local.' }
    # Wait until newly pushed workflow is indexed.
    $ready = $false
    for ($i=0; $i -lt 24; $i++) {
        $workflows = Capture 'gh' @('api',"repos/$repo/actions/workflows",'--jq','.workflows[].path')
        if (($workflows -split "`n") -contains '.github/workflows/build.yml') { $ready=$true; break }
        Start-Sleep -Seconds 5
    }
    if (-not $ready) { throw 'Workflow not indexed. Check Actions settings and rerun.' }
    $deployment = [Guid]::NewGuid().ToString('N')
    $out = Join-Path ([Environment]::GetFolderPath('Desktop')) "PersonalLauncher_RuntimeProbe_$deployment"
    New-Item -ItemType Directory -Path $out | Out-Null
    $runs = @{}
    foreach ($variant in @('A','B')) {
        Invoke-Checked 'gh' @('workflow','run','build.yml','--repo',$repo,'--ref','main','-f',"variant=$variant",'-f',"deployment_id=$deployment")
    }
    foreach ($variant in @('A','B')) {
        $title = "Runtime Probe $variant - $deployment"
        $run = $null
        for ($i=0; $i -lt 36; $i++) {
            $json = Capture 'gh' @('run','list','--repo',$repo,'--workflow','build.yml','--branch','main','--event','workflow_dispatch','--limit','50','--json','databaseId,displayTitle,headSha')
            $run = @($json | ConvertFrom-Json | Where-Object { $_.displayTitle -eq $title -and $_.headSha -eq $sha }) | Select-Object -First 1
            if ($null -ne $run) { break }
            Start-Sleep -Seconds 5
        }
        if ($null -eq $run) { throw "Run $variant not found. See https://github.com/$repo/actions" }
        $id = [string]$run.databaseId
        $runs[$variant] = $id
        Write-Host "Build $variant : https://github.com/$repo/actions/runs/$id"
    }
    foreach ($variant in @('A','B')) {
        $id = $runs[$variant]
        Invoke-Checked 'gh' @('run','watch',$id,'--repo',$repo,'--exit-status','--interval','10')
        Invoke-Checked 'gh' @('run','download',$id,'--repo',$repo,'--name',"PersonalLauncher-RuntimeProbe-$variant",'--dir',$out)
        $ipa = Join-Path $out "PersonalLauncher-RuntimeProbe-$variant-unsigned.ipa"
        $hashfile = "$ipa.sha256"
        $expectedHash = ((Get-Content -LiteralPath $hashfile -Raw).Trim() -split '\s+')[0]
        if ($expectedHash -notmatch '^[a-fA-F0-9]{64}$' -or (Get-FileHash -LiteralPath $ipa -Algorithm SHA256).Hash -ne $expectedHash) { throw "SHA256 mismatch for $variant" }
        Write-Host "PASS SHA256 $variant"
    }
    Write-Host "PASS: both builds downloaded and verified: $out" -ForegroundColor Green
    Write-Host 'STOP-HERE: install A first using Sideloadly; follow DEVICE_TEST.md before installing B.'
    Copy-Item -LiteralPath (Join-Path $local 'Docs\DEVICE_TEST.md') -Destination $out
} catch {
    Write-Host "STOP-HERE: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'Do not delete the local repo or uninstall the iPhone app. Send the error/log for a scoped fix.'
    exit 1
}
