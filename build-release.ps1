# =============================================================
#  大狗叫音乐播放器 - Release 打包（Electron 桌面版）
#  用法（在项目根目录）：
#      powershell -ExecutionPolicy Bypass -File .\build-release.ps1
#
#  产物：<项目根>\release\Desktop\
#      大狗叫播放器.exe            Electron 外壳（双击即开窗口）
#      resources\app\              外壳脚本（main.js）
#      resources\backend\          .NET 后端（自包含单文件 + wwwroot + 酷狗侧车）
# =============================================================
$ErrorActionPreference = 'Stop'

$root  = $PSScriptRoot
$fe    = Join-Path $root 'Dagoujiao.Frontend'
$be    = Join-Path $root 'Dagoujiao.Backend'
$sh    = Join-Path $root 'Dagoujiao.Shell'
$stage = Join-Path $root 'release'
$out   = Join-Path $stage 'Desktop'
$tmpBe = Join-Path $stage '_backend'

function Step([string]$msg) { Write-Host ''; Write-Host "==> $msg" -ForegroundColor Cyan }
function Fail([string]$msg) { Write-Host "ERROR: $msg" -ForegroundColor Red; exit 1 }

Step 'Check toolchain'
foreach ($t in @('node', 'npm', 'dotnet')) {
    if (-not (Get-Command $t -ErrorAction SilentlyContinue)) { Fail "$t not found in PATH" }
}
Write-Host ('    node   ' + (node -v))
Write-Host ('    dotnet ' + (dotnet --version))

Step 'Prepare Electron runtime'
Push-Location $sh
if (-not (Test-Path 'node_modules\electron')) {
    npm install --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { Pop-Location; Fail 'npm install (electron) failed' }
}
if (-not (Test-Path 'node_modules\electron\dist\electron.exe')) {
    Write-Host '    downloading electron binary...'
    $env:ELECTRON_MIRROR = 'https://npmmirror.com/mirrors/electron/'
    node node_modules/electron/install.js
    if ($LASTEXITCODE -ne 0) { Pop-Location; Fail 'electron binary download failed' }
}
Pop-Location

Step 'Clean previous output'
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Path $out -Force | Out-Null

Step 'Build frontend (tsc + vite build)'
Push-Location $fe
if (-not (Test-Path 'node_modules')) { npm install --no-audit --no-fund }
npm run build
$code = $LASTEXITCODE
Pop-Location
if ($code -ne 0) { Fail 'frontend build failed' }

Step 'Publish backend (self-contained single file)'
dotnet publish $be -c Release -r win-x64 --self-contained true `
    -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true `
    -p:EnableCompressionInSingleFile=true --nologo -o $tmpBe
if ($LASTEXITCODE -ne 0) { Fail 'backend publish failed' }

Step 'Copy frontend into wwwroot'
$www = Join-Path $tmpBe 'wwwroot'
New-Item -ItemType Directory -Path $www -Force | Out-Null
Copy-Item (Join-Path $fe 'dist\*') $www -Recurse -Force

Step 'Copy KuGou sidecar'
$sideSrc = Join-Path $be 'KuGouMusicApi'
robocopy $sideSrc (Join-Path $tmpBe 'KuGouMusicApi') /E /NFL /NDL /NJH /NJS /NP /XD '.git' '.github' 'docs' | Out-Null
if ($LASTEXITCODE -ge 8) { Fail 'sidecar copy failed' }
$LASTEXITCODE = 0
Remove-Item (Join-Path $tmpBe 'appsettings.Development.json') -ErrorAction SilentlyContinue
Remove-Item (Join-Path $tmpBe 'web.config') -ErrorAction SilentlyContinue

Step 'Assemble Electron shell'
$dist = Join-Path $sh 'node_modules\electron\dist'
robocopy $dist $out /E /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { Fail 'electron copy failed' }
$LASTEXITCODE = 0

Rename-Item (Join-Path $out 'electron.exe') '大狗叫播放器.exe'
Remove-Item (Join-Path $out 'resources\default_app.asar') -ErrorAction SilentlyContinue

$appDir = Join-Path $out 'resources\app'
New-Item -ItemType Directory -Path $appDir -Force | Out-Null
Copy-Item (Join-Path $sh 'main.js') $appDir -Force
Copy-Item (Join-Path $sh 'package.json') $appDir -Force

Move-Item $tmpBe (Join-Path $out 'resources\backend')

Step 'Report'
$files = Get-ChildItem $out -Recurse -File
$mb = [math]::Round((($files | Measure-Object -Property Length -Sum).Sum / 1MB), 1)
Write-Host ''
Write-Host ('    output : ' + $out)
Write-Host ('    files  : ' + $files.Count)
Write-Host ('    size   : ' + $mb + ' MB')
Write-Host ''
Write-Host 'Done. 双击 大狗叫播放器.exe 即可开窗使用。' -ForegroundColor Green
