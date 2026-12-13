<#
.SYNOPSIS
    Abre o Cozy Nomad diretamente pelo Godot 4.7+ (sem precisar abrir o editor).

.EXAMPLE
    .\Jogar.ps1
    Abre o jogo diretamente.

.EXAMPLE
    .\Jogar.ps1 -Console
    Abre o jogo mostrando o console de logs.

.EXAMPLE
    .\Jogar.ps1 -Editor
    Abre o projeto no editor do Godot.
#>
param(
    [switch]$Console,
    [switch]$Editor
)

$ErrorActionPreference = "Stop"

function Find-Godot([bool]$PreferConsole) {
    if ($env:GODOT_BIN -and (Test-Path $env:GODOT_BIN)) {
        return $env:GODOT_BIN
    }

    $wingetDir = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"
    if (Test-Path $wingetDir) {
        if (-not $PreferConsole) {
            $gui = Get-ChildItem -Path $wingetDir -Filter "Godot_v4.*_win64.exe" -Recurse -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notlike "*_console.exe" } |
                Sort-Object Name -Descending | Select-Object -First 1
            if ($gui) { return $gui.FullName }
        }
        $con = Get-ChildItem -Path $wingetDir -Filter "Godot_v4.*_win64_console.exe" -Recurse -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | Select-Object -First 1
        if ($con) { return $con.FullName }
    }

    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    return $null
}

$godot = Find-Godot ($Console.IsPresent)
if (-not $godot -or -not (Test-Path $godot)) {
    Write-Host "Godot 4 não encontrado (defina GODOT_BIN, adicione godot ao PATH ou instale via WinGet)." -ForegroundColor Red
    exit 2
}

$cache = Join-Path $PSScriptRoot ".godot\global_script_class_cache.cfg"
if (-not (Test-Path $cache)) {
    Write-Host "Preparando cache inicial do projeto (--import)..." -ForegroundColor DarkGray
    $imp = Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", $PSScriptRoot, "--import") `
        -WorkingDirectory $PSScriptRoot -NoNewWindow -Wait -PassThru
    if ($imp.ExitCode -ne 0) {
        Write-Host "Falha ao importar o projeto." -ForegroundColor Red
        exit $imp.ExitCode
    }
}

$argsList = @("--path", $PSScriptRoot)
if ($Editor) {
    $argsList = @("--editor", "--path", $PSScriptRoot)
}

if ($Console) {
    & $godot @argsList
} else {
    Start-Process -FilePath $godot -ArgumentList $argsList -WorkingDirectory $PSScriptRoot
}
