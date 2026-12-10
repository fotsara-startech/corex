# ============================================================
#  COREX - Build + deploiement web sur Firebase Hosting
# ============================================================
#
#  Usage :
#    .\deploy_web.ps1                  # build + deploie les deux sites
#    .\deploy_web.ps1 -Site app        # seulement l'app principale
#    .\deploy_web.ps1 -Site client     # seulement le portail client
#    .\deploy_web.ps1 -SkipBuild       # deploie le build existant
#    .\deploy_web.ps1 -Preview         # canal de preview (URL temporaire, 7 jours)
#
#  Prerequis : flutter, firebase-tools (firebase login deja fait)
# ============================================================

[CmdletBinding()]
param(
    [ValidateSet('all', 'app', 'client')]
    [string]$Site = 'all',

    [switch]$SkipBuild,

    [switch]$Preview
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot

# Cible -> dossier du projet Flutter
$projects = @{
    'app'    = 'corex_desktop'
    'client' = 'corex_client_web'
}

if ($Site -eq 'all') {
    $targets = @('app', 'client')
} else {
    $targets = @($Site)
}

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments, [string]$WorkDir)

    Push-Location $WorkDir
    try {
        & $Exe @Arguments
        if ($LASTEXITCODE -ne 0) {
            throw "$Exe $($Arguments -join ' ') a echoue (code $LASTEXITCODE)"
        }
    } finally {
        Pop-Location
    }
}

Write-Host '============================================' -ForegroundColor Green
Write-Host '  COREX - Deploiement web Firebase Hosting' -ForegroundColor Green
Write-Host '============================================' -ForegroundColor Green
Write-Host "Cibles : $($targets -join ', ')"

# --- Verification des outils -------------------------------
foreach ($tool in @('flutter', 'firebase')) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "'$tool' est introuvable dans le PATH."
    }
}

# --- Build -------------------------------------------------
if ($SkipBuild) {
    Write-Step 'Build ignore (-SkipBuild)'
} else {
    foreach ($t in $targets) {
        $dir = Join-Path $root $projects[$t]
        Write-Step "Build web de $($projects[$t]) (release)"

        Invoke-Checked -Exe 'flutter' -Arguments @('pub', 'get') -WorkDir $dir

        # Identifiant propre a ce build (minutes ecoulees depuis le 2026-01-01,
        # UTC). Il est ecrit dans version.json (--build-number) ET compile dans
        # l'application (COREX_BUILD_ID) : l'app peut ainsi comparer sa version a
        # celle du serveur et proposer l'actualisation (BandeauMiseAJour).
        # Sans cela, version.json affiche toujours le meme numero.
        $buildId = [int][math]::Floor(((Get-Date).ToUniversalTime() - [datetime]'2026-01-01').TotalMinutes)
        Write-Host "  Identifiant de build : $buildId"

        Invoke-Checked -Exe 'flutter' -Arguments @(
            'build', 'web',
            '--release',
            '--base-href', '/',
            '--build-number', "$buildId",
            "--dart-define=COREX_BUILD_ID=$buildId"
        ) -WorkDir $dir
    }
}

# --- Controle des dossiers a publier -----------------------
foreach ($t in $targets) {
    $buildDir = Join-Path $root (Join-Path $projects[$t] 'build\web')
    if (-not (Test-Path (Join-Path $buildDir 'index.html'))) {
        throw "Build absent pour la cible '$t' : $buildDir\index.html introuvable. Relancez sans -SkipBuild."
    }

    $sizeMb = [math]::Round(
        ((Get-ChildItem $buildDir -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB), 1)
    Write-Host ("  {0,-8} {1,6} Mo  ({2})" -f $t, $sizeMb, $buildDir)
}

# --- Deploiement -------------------------------------------
$only = ($targets | ForEach-Object { "hosting:$_" }) -join ','

if ($Preview) {
    Write-Step "Deploiement sur le canal de preview ($only)"
    Invoke-Checked -Exe 'firebase' -Arguments @(
        'hosting:channel:deploy', 'preview',
        '--only', $only,
        '--expires', '7d'
    ) -WorkDir $root
} else {
    Write-Step "Deploiement en production ($only)"
    Invoke-Checked -Exe 'firebase' -Arguments @(
        'deploy',
        '--only', $only
    ) -WorkDir $root
}

Write-Host ''
Write-Host '============================================' -ForegroundColor Green
Write-Host '  Deploiement termine' -ForegroundColor Green
Write-Host '============================================' -ForegroundColor Green
Write-Host 'App principale  : https://corex-a1c1e.web.app'
Write-Host 'Portail client  : https://corex-client.web.app'
Write-Host ''
Write-Host "Rappel : tout nouveau domaine doit etre ajoute dans" -ForegroundColor Yellow
Write-Host "Firebase Console > Authentication > Settings > Authorized domains" -ForegroundColor Yellow
