#requires -Version 5.1
<#
.SYNOPSIS
    造梦西游3 离线版搭建：下载依赖 → 建 venv → 配 .env / Flash 信任 → 初始化游戏。

.DESCRIPTION
    源码自带 swfutil\prebuilt\swfutil.jar，常规搭建不需要 Maven / JDK17 / FFDec。
    只有改过 swfutil\src\**\Main.kt 时才加 -RebuildJar。

.EXAMPLE
    .\setup-speculum.ps1
    .\setup-speculum.ps1 -Proxy http://127.0.0.1:7890
    .\setup-speculum.ps1 -RebuildJar -Proxy http://127.0.0.1:7890

.NOTES
    - 需要能写 C:\（用来建 ASCII 联接，避开中文路径坑）。
    - 幂等：已存在的东西会跳过。
#>
[CmdletBinding()]
param(
    [string]$Proxy = "",
    [string]$SourceRepo = (Split-Path $PSScriptRoot -Parent),
    [string]$Tools = "C:\sp4399-tools",
    [string]$RunRoot = "C:\sp4399",
    [string]$GameUrl = "https://www.4399.com/flash/zmhj.htm?g=3",
    [switch]$RebuildJar,
    [switch]$SkipInit
)

$ErrorActionPreference = "Stop"
$dl = Join-Path $Tools "dl"
foreach ($d in @($Tools, $dl)) { New-Item -ItemType Directory -Force $d | Out-Null }

if ($Proxy) {
    $env:HTTPS_PROXY = $Proxy; $env:HTTP_PROXY = $Proxy
    $port = ([uri]$Proxy).Port
    $env:MAVEN_OPTS = "-Dhttps.proxyHost=127.0.0.1 -Dhttps.proxyPort=$port -Dhttp.proxyHost=127.0.0.1 -Dhttp.proxyPort=$port"
    $curlProxy = @("-x", $Proxy)
} else {
    $curlProxy = @()
}

function Fetch([string]$Url, [string]$Out) {
    if (Test-Path $Out) { Write-Host "  [skip] $([IO.Path]::GetFileName($Out))"; return }
    Write-Host "  [get ] $Url"
    & curl.exe -sSL @curlProxy -m 1800 -o $Out $Url
    if ($LASTEXITCODE -ne 0 -or (Get-Item $Out).Length -eq 0) { throw "下载失败: $Url" }
}

function Unzip([string]$Zip, [string]$Dest) {
    if (Test-Path $Dest) { Write-Host "  [skip] $Dest"; return }
    New-Item -ItemType Directory -Force $Dest | Out-Null
    tar -xf $Zip -C $Dest
}

function Junction([string]$Link, [string]$Target) {
    if (Test-Path $Link) { Write-Host "  [skip] $Link"; return }
    cmd /c mklink /J "`"$Link`"" "`"$Target`"" | Out-Null
}

$prebuilt = Join-Path $SourceRepo "swfutil\prebuilt\swfutil.jar"
$needBuild = $RebuildJar -or (-not (Test-Path $prebuilt))

if ($needBuild) {
    Write-Host "== 1/7 第三方件（含 Maven / JDK17 / FFDec-lib，用于重建 jar）=="
    Fetch "https://archive.apache.org/dist/maven/maven-3/3.9.9/binaries/apache-maven-3.9.9-bin.zip" "$dl\maven.zip"
    Fetch "https://github.com/jindrapetrik/jpexs-decompiler/releases/download/version20.1.0/ffdec_lib_20.1.0.zip" "$dl\ffdec_lib.zip"
    Fetch "https://api.adoptium.net/v3/binary/latest/17/ga/windows/x64/jdk/hotspot/normal/eclipse?project=jdk" "$dl\jdk17.zip"
} else {
    Write-Host "== 1/7 第三方件（发现 prebuilt\swfutil.jar，跳过 Maven/JDK17/FFDec）=="
}
Fetch "https://archive.apache.org/dist/flex/4.16.1/binaries/apache-flex-sdk-4.16.1-bin.zip" "$dl\flex.zip"
Fetch "https://fpdownload.macromedia.com/get/flashplayer/updaters/32/playerglobal32_0.swc" "$dl\playerglobal32_0.swc"
Fetch "https://fpdownload.macromedia.com/get/flashplayer/updaters/32/flashplayer_32_sa.exe" "$dl\flashplayer.exe"

Write-Host "== 2/7 解压 =="
Unzip "$dl\flex.zip" "$Tools\flex"
if ($needBuild) {
    Unzip "$dl\ffdec_lib.zip" "$Tools\ffdec_lib"
    if (-not (Get-ChildItem $Tools -Directory -Filter "apache-maven-*" -ErrorAction SilentlyContinue)) { tar -xf "$dl\maven.zip" -C $Tools }
    if (-not (Get-ChildItem $Tools -Directory -Filter "jdk-17*" -ErrorAction SilentlyContinue)) { tar -xf "$dl\jdk17.zip" -C $Tools }
}
New-Item -ItemType Directory -Force "$Tools\flashplayer" | Out-Null
Copy-Item "$dl\flashplayer.exe" "$Tools\flashplayer\flashplayer_32_sa.exe" -Force

$jdkHome = $null
if ($needBuild) {
    $jdkHome = (Get-ChildItem $Tools -Directory -Filter "jdk-17*" | Select-Object -First 1).FullName
}
$mvnDir = Get-ChildItem $Tools -Directory -Filter "apache-maven-*" -ErrorAction SilentlyContinue | Select-Object -First 1
$mvn = if ($mvnDir) { Join-Path $mvnDir.FullName "bin\mvn.cmd" } else { $null }

New-Item -ItemType Directory -Force "$Tools\flex\frameworks\libs\player\32.0" | Out-Null
Copy-Item "$dl\playerglobal32_0.swc" "$Tools\flex\frameworks\libs\player\32.0\playerglobal.swc" -Force

Write-Host "== 3/7 ASCII 联接 =="
Junction $RunRoot $SourceRepo
Junction "$RunRoot-tools" $Tools

Write-Host "== 4/7 swfutil.jar =="
if ($needBuild) {
    New-Item -ItemType Directory -Force "$SourceRepo\swfutil\libs" | Out-Null
    Copy-Item "$Tools\ffdec_lib\ffdec_lib.jar" "$SourceRepo\swfutil\libs\ffdec_lib.jar" -Force
    $env:JAVA_HOME = $jdkHome
    $env:PATH = "$jdkHome\bin;$env:PATH"
    Push-Location "$SourceRepo\swfutil"
    try {
        & $mvn -B -q install:install-file "-Dfile=libs/ffdec_lib.jar" "-DgroupId=com.jpexs.decompiler" `
            "-DartifactId=ffdec_lib" "-Dversion=20.1.0" "-Dpackaging=jar"
        if ($LASTEXITCODE -ne 0) { throw "install-file 失败" }
        & $mvn -B -DskipTests package
        if ($LASTEXITCODE -ne 0) { throw "mvn package 失败" }
    } finally { Pop-Location }
    New-Item -ItemType Directory -Force "$SourceRepo\swfutil\prebuilt" | Out-Null
    Copy-Item "$SourceRepo\out\swfutil\swfutil-1.0-jar-with-dependencies.jar" $prebuilt -Force
    Write-Host "  [ok  ] 已更新 $prebuilt"
} else {
    Write-Host "  [skip] 使用 $prebuilt"
}

Write-Host "== 5/7 Python 环境 =="
Push-Location $SourceRepo
try {
    if (-not (Test-Path ".venv")) { py -3 -m venv .venv }
    # 用 python -m pip，避免通过联接调用 pip.exe 时报 "To modify pip"
    .\.venv\Scripts\python.exe -m pip install -q --disable-pip-version-check --upgrade pip
    if (Test-Path "requirements.txt") {
        .\.venv\Scripts\python.exe -m pip install -q --disable-pip-version-check -r requirements.txt
    } else {
        .\.venv\Scripts\python.exe -m pip install -q --disable-pip-version-check playwright requests rich python-dotenv
    }
    if ($LASTEXITCODE -ne 0) { throw "pip install 失败" }
    .\.venv\Scripts\python.exe -m playwright install chromium
} finally { Pop-Location }

Write-Host "== 6/7 .env 与 Flash 信任 =="
$envLines = @(
    "BACKEND_PORT=8888",
    "FLEX_PATH=$Tools\flex",
    "FLASH_PLAYER_PATH=$Tools\flashplayer\flashplayer_32_sa.exe",
    "PLAYERGLOBAL_HOME=$Tools\flex\frameworks\libs\player"
)
if ($jdkHome) { $envLines += "JAVA_HOME=$jdkHome" }
[IO.File]::WriteAllText("$RunRoot\.env", (($envLines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

# trust.cfg 必须用「系统 ANSI 代码页」写：Flash 不按 UTF-8 解析，
# 中文路径写成 UTF-8 会匹配不上，表现为 Error #2148 无法访问本地资源。
$trust = "$env:APPDATA\Macromedia\Flash Player\#Security\FlashPlayerTrust"
New-Item -ItemType Directory -Force $trust | Out-Null
$ansi = [System.Text.Encoding]::GetEncoding([System.Globalization.CultureInfo]::CurrentCulture.TextInfo.ANSICodePage)
$trustBody = "$RunRoot\out`r`n$SourceRepo\out`r`n"
# 发布版也要信任，否则双击成品会报 #2148
$releaseOut = Join-Path (Split-Path $SourceRepo -Parent) "成品\out"
if (Test-Path $releaseOut) { $trustBody += "$releaseOut`r`n" }
[IO.File]::WriteAllBytes("$trust\speculum.cfg", $ansi.GetBytes($trustBody))

if (-not $SkipInit) {
    Write-Host "== 7/7 初始化游戏 =="
    Push-Location $RunRoot
    try {
        & .\.venv\Scripts\python.exe main.py init $GameUrl
        if ($LASTEXITCODE -ne 0) { throw "init 失败" }
    } finally { Pop-Location }
}

Write-Host @"

完成。
  启动：cd $RunRoot; .\.venv\Scripts\python.exe main.py run
  说明：mxmlc 通过 PATH 里的 java 启动（JDK 8+ 都行，实测 25 可编译）；
        只有 -RebuildJar 时才需要 JDK17（Kotlin 1.9 不支持更新的 JDK）。
"@
