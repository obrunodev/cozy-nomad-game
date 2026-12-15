<#
.SYNOPSIS
    Roda a checagem rápida e os testes automatizados do Cozy Nomad (Godot 4.7+) e retorna código != 0 se algo falhar.

.DESCRIPTION
    1. Garante que o cache de classes globais (.godot/global_script_class_cache.cfg) está sincronizado (--import se necessário).
    2. Roda a checagem rápida (--headless --quit-after 30) e compila todas as ferramentas de teste (--check-tools).
    3. Roda sequencialmente os modos pedidos em -Modos.
    Um modo falha se ExitCode != 0, ou se houver "SCRIPT ERROR", "Parse Error" ou "[FALHOU]" na saída.

.EXAMPLE
    .\Testar.ps1
    Roda apenas a checagem rápida + compilação dos testes.

.EXAMPLE
    .\Testar.ps1 smoke,save
    Roda checagem rápida + suítes smoke e save.

.EXAMPLE
    .\Testar.ps1 todos -Fotos C:\temp\cozy_nomad_fotos
    Roda a suíte completa definida em "todos".
#>
param(
    [string[]]$Modos = @(),
    [string]$Fotos = ""
)

$ErrorActionPreference = "Stop"

# --- Localiza executável console do Godot 4 ---
$godot = $env:GODOT_BIN
if (-not $godot) {
    $cmd = Get-Command godot -ErrorAction SilentlyContinue
    if ($cmd) { $godot = $cmd.Source }
}
if (-not $godot) {
    $wingetDir = Join-Path $env:LOCALAPPDATA "Microsoft\WinGet\Packages"
    if (Test-Path $wingetDir) {
        $match = Get-ChildItem -Path $wingetDir -Filter "Godot_v4.*_win64_console.exe" -Recurse -ErrorAction SilentlyContinue |
            Sort-Object Name -Descending | Select-Object -First 1
        if ($match) { $godot = $match.FullName }
    }
}
if (-not $godot -or -not (Test-Path $godot)) {
    Write-Host "Godot 4 não encontrado (defina GODOT_BIN, adicione godot ao PATH ou instale via WinGet)." -ForegroundColor Red
    exit 2
}

$projeto = (Split-Path -Leaf $PSScriptRoot) -replace '[^a-zA-Z0-9_-]', '_'
$pasta = Join-Path $env:TEMP "${projeto}_testes"
New-Item -ItemType Directory -Force $pasta | Out-Null

$fotosArg = @()
if ($Fotos -ne "") {
    New-Item -ItemType Directory -Force $Fotos | Out-Null
    $fotosAbs = (Resolve-Path $Fotos).Path -replace '\\', '/'
    $fotosArg = @("--shots=$fotosAbs")
}

# --- Tabela de modos do Cozy Nomad (novos modos entram conforme suas issues) ---
$tabela = [ordered]@{
    "smoke"    = @("--headless", "--path", ".", "--", "--smoke-test")
    "save"     = @("--headless", "--path", ".", "--", "--save-test")
    "map"      = @("--path", ".", "--", "--map-test") + $fotosArg
    "gallery"  = @("--path", ".", "--", "--gallery") + $fotosArg
    "drive"    = @("--path", ".", "--", "--drive-test") + $fotosArg
    "camp"     = @("--path", ".", "--", "--camp-test") + $fotosArg
    "lighting" = @("--path", ".", "--", "--lighting-test") + $fotosArg
    "sound"       = @("--path", ".", "--", "--sound-test")
    "vibetube"    = @("--path", ".", "--", "--vibetube-test") + $fotosArg
    "progression" = @("--path", ".", "--", "--progression-test") + $fotosArg
    "fishing"     = @("--path", ".", "--", "--fishing-test") + $fotosArg
    "social"      = @("--path", ".", "--", "--social-test") + $fotosArg
    "bench"       = @("--path", ".", "--", "--bench")
}
$listaTodos = @("smoke", "save", "map", "gallery", "drive", "camp", "lighting", "sound", "vibetube", "progression", "fishing", "social", "bench")

$pedidos = @()
foreach ($m in $Modos) {
    foreach ($parte in ($m -split ",")) {
        $nome = $parte.Trim().ToLower()
        if ($nome -eq "") { continue }
        if ($nome -eq "todos") {
            $pedidos += $listaTodos
        } elseif ($tabela.Contains($nome)) {
            $pedidos += $nome
        } else {
            Write-Host "Modo desconhecido: $nome (disponíveis: $($tabela.Keys -join ', '), todos)" -ForegroundColor Red
            exit 2
        }
    }
}

function Test-CacheAtualizado([string]$raiz) {
    $cache = Join-Path $raiz ".godot\global_script_class_cache.cfg"
    if (-not (Test-Path $cache)) { return $false }
    $conteudo = Get-Content $cache -Raw -ErrorAction SilentlyContinue
    if ([string]::IsNullOrEmpty($conteudo)) { return $false }
    $classes = @{}
    foreach ($m in [regex]::Matches($conteudo, '(?m)^"class": &"([^"]+)"')) {
        $classes[$m.Groups[1].Value] = $true
    }
    $caminhos = @{}
    foreach ($m in [regex]::Matches($conteudo, '(?m)^"path": "res://([^"]+)"')) {
        $rel = $m.Groups[1].Value
        if (-not (Test-Path (Join-Path $raiz ($rel -replace '/', '\')))) { return $false }
        $caminhos[$rel] = $true
    }
    $scriptsDir = Join-Path $raiz "scripts"
    if (-not (Test-Path $scriptsDir)) { return $true }
    foreach ($arq in (Get-ChildItem -Path $scriptsDir -Filter "*.gd" -Recurse -File)) {
        $rel = $arq.FullName.Substring($raiz.Length + 1) -replace '\\', '/'
        foreach ($linha in (Get-Content $arq.FullName)) {
            if ($linha -match '^class_name\s+(\S+)') {
                if (-not $classes.ContainsKey($Matches[1]) -or -not $caminhos.ContainsKey($rel)) {
                    return $false
                }
                break
            }
        }
    }
    return $true
}

function Invoke-Modo([string]$nome, [string[]]$argumentos) {
    $saida = Join-Path $pasta "$nome.txt"
    $erros = Join-Path $pasta "$nome.erros.txt"
    $inicio = Get-Date
    $linha = $argumentos | ForEach-Object { if ($_ -match " ") { "`"$_`"" } else { $_ } }
    $proc = Start-Process -FilePath $godot -ArgumentList $linha -WorkingDirectory $PSScriptRoot -NoNewWindow `
        -Wait -PassThru -RedirectStandardOutput $saida -RedirectStandardError $erros
    $segundos = [int]((Get-Date) - $inicio).TotalSeconds
    $texto = (Get-Content $saida -Raw -ErrorAction SilentlyContinue) + (Get-Content $erros -Raw -ErrorAction SilentlyContinue)
    if ($null -eq $texto) { $texto = "" }
    $scriptErros = ([regex]::Matches($texto, "SCRIPT ERROR|Parse Error")).Count
    $falhas = ([regex]::Matches($texto, "\[FALHOU\]")).Count
    $ok = ($proc.ExitCode -eq 0) -and ($scriptErros -eq 0) -and ($falhas -eq 0)
    $cor = if ($ok) { "Green" } else { "Red" }
    $palavra = if ($ok) { "ok" } else { "FALHOU" }
    Write-Host ("{0,-12} {1,-7} {2,4} s | saída {3} | erros script {4} | falhas {5}" -f `
        $nome, $palavra, $segundos, $proc.ExitCode, $scriptErros, $falhas) -ForegroundColor $cor
    if (-not $ok) {
        foreach ($l in ($texto -split "`n")) {
            if ($l -match "SCRIPT ERROR|Parse Error|\[FALHOU\]|^\s+at: ") {
                Write-Host "             $($l.Trim())" -ForegroundColor DarkYellow
            }
        }
        Write-Host "             saída completa: $saida" -ForegroundColor DarkGray
    }
    return $ok
}

Write-Host "Godot: $godot" -ForegroundColor DarkGray
if (-not (Test-CacheAtualizado $PSScriptRoot)) {
    Write-Host "Atualizando cache de classes (--import)..." -ForegroundColor DarkGray
    $imp = Start-Process -FilePath $godot -ArgumentList @("--headless", "--path", ".", "--import") `
        -WorkingDirectory $PSScriptRoot -NoNewWindow -Wait -PassThru
    if ($imp.ExitCode -ne 0) {
        Write-Host "Falha ao rodar godot --headless --path . --import." -ForegroundColor Red
        exit 1
    }
}

$tudoCerto = $true
$tudoCerto = (Invoke-Modo "rapido" @("--headless", "--path", ".", "--quit-after", "30")) -and $tudoCerto
$tudoCerto = (Invoke-Modo "ferramentas" @("--headless", "--path", ".", "--", "--check-tools")) -and $tudoCerto
foreach ($nome in $pedidos) {
    $tudoCerto = (Invoke-Modo $nome $tabela[$nome]) -and $tudoCerto
}

if ($tudoCerto) {
    Write-Host "Tudo certo." -ForegroundColor Green
    exit 0
}
Write-Host "Alguma coisa falhou (veja acima)." -ForegroundColor Red
exit 1
