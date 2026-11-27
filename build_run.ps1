# 用法：.\build_run.ps1   →  dist\zmhj3.exe
$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    $py = Join-Path $PSScriptRoot ".venv\Scripts\python.exe"
    if (-not (Test-Path $py)) { $py = "python" }

    & $py -m pip install --quiet --disable-pip-version-check -r requirements-build.txt
    if ($LASTEXITCODE -ne 0) { Write-Host "pip install -r requirements-build.txt failed"; exit 1 }

    & $py -m PyInstaller --onefile --name zmhj3 `
        --collect-submodules backends.private `
        --clean --noconfirm --distpath build\out --workpath build\temp --specpath build run.py
    if ($LASTEXITCODE -ne 0) { Write-Host "PyInstaller failed: $LASTEXITCODE"; exit 1 }

    New-Item -ItemType Directory -Force -Path dist | Out-Null
    Copy-Item build\out\zmhj3.exe dist\zmhj3.exe -Force
    Write-Host "Done: dist\zmhj3.exe（把 exe 和 out/、.env 放一起即可分发）"
} finally { Pop-Location }
