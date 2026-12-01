[CmdletBinding()]
param(
    [string]$Compiler,
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$binaryDir = Join-Path $repo 'target\release'
$distDir = Join-Path $repo 'dist'
$installerPath = Join-Path $distDir 'Keylux-VN-Setup-x64.exe'
$portablePath = Join-Path $distDir 'Keylux-VN-Portable-x64.zip'
$checksumPath = Join-Path $distDir 'SHA256SUMS.txt'
$iconPath = Join-Path $distDir 'Keylux-VN.ico'
$issPath = Join-Path $PSScriptRoot 'keylux.iss'

function Find-Cargo {
    $command = Get-Command cargo.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    $candidates = @(
        (Join-Path $env:USERPROFILE '.cargo\bin\cargo.exe')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    throw 'Cargo was not found. Install Rust from https://rustup.rs/ and reopen PowerShell.'
}

function Find-InnoSetup([string]$RequestedCompiler) {
    if ($RequestedCompiler) {
        if (-not (Test-Path -LiteralPath $RequestedCompiler)) {
            throw "Inno Setup compiler not found: $RequestedCompiler"
        }
        return (Resolve-Path -LiteralPath $RequestedCompiler).Path
    }

    $command = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7\ISCC.exe'),
        (Join-Path $env:ProgramFiles 'Inno Setup 7\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 7\ISCC.exe'),
        (Join-Path $env:LOCALAPPDATA 'Programs\Inno\ISCC.exe')
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    throw @'
Inno Setup was not found. Download the official installer from:
https://jrsoftware.org/isdl.php
Install Inno Setup 6 or later, then rerun this script. If installed elsewhere, pass -Compiler "C:\path\to\ISCC.exe".
'@
}

function Import-VisualStudioEnvironment {
    if (Get-Command link.exe -ErrorAction SilentlyContinue) { return }

    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (-not (Test-Path -LiteralPath $vswhere)) {
        throw 'MSVC was not found. Install Visual Studio Build Tools with the Desktop development with C++ workload.'
    }
    $vsPath = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if ($LASTEXITCODE -ne 0 -or -not $vsPath) {
        throw 'The MSVC x64 C++ toolchain was not found. Install the Desktop development with C++ workload.'
    }
    $vsDevCmd = Join-Path $vsPath 'Common7\Tools\VsDevCmd.bat'
    if (-not (Test-Path -LiteralPath $vsDevCmd)) {
        throw "Visual Studio developer environment script is missing: $vsDevCmd"
    }

    $environment = & $env:ComSpec /d /c "call `"$vsDevCmd`" -arch=x64 -host_arch=x64 >nul && set"
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the MSVC x64 build environment.' }
    foreach ($line in $environment) {
        $separator = $line.IndexOf('=')
        if ($separator -le 0) { continue }
        $name = $line.Substring(0, $separator)
        if ($name -match '^[A-Za-z_][A-Za-z0-9_]*$') {
            Set-Item -Path "Env:$name" -Value $line.Substring($separator + 1)
        }
    }
    if (-not (Get-Command link.exe -ErrorAction SilentlyContinue)) {
        throw 'MSVC initialization completed but link.exe is still unavailable.'
    }
}

$cargo = Find-Cargo
$env:PATH = "$(Split-Path -Parent $cargo);$env:PATH"
$rustcCommand = Get-Command rustc.exe -ErrorAction SilentlyContinue
$rustcPath = if ($rustcCommand) {
    $rustcCommand.Source
} else {
    Join-Path (Split-Path -Parent $cargo) 'rustc.exe'
}
if (-not (Test-Path -LiteralPath $rustcPath)) {
    throw 'rustc was not found alongside Cargo. Repair the Rust installation with rustup.'
}
$rustInfo = & $rustcPath -Vv
if ($LASTEXITCODE -ne 0 -or (($rustInfo -join "`n") -notmatch '(?m)^host: x86_64-pc-windows-msvc$')) {
    throw 'The active Rust toolchain must target x86_64-pc-windows-msvc.'
}
Import-VisualStudioEnvironment
$innoCompiler = $null
$innoError = $null
try {
    $innoCompiler = Find-InnoSetup $Compiler
} catch {
    if ($Compiler) { throw }
    $innoError = $_.Exception.Message
    Write-Warning $innoError
}

$manifest = Get-Content (Join-Path $repo 'Cargo.toml') -Raw
$version = [regex]::Match($manifest, '(?m)^version = "([^"]+)"').Groups[1].Value
if (-not $version) { throw 'Could not read the workspace version.' }

New-Item -ItemType Directory -Force -Path $distDir | Out-Null
foreach ($generatedFile in @($installerPath, $portablePath, $checksumPath, $iconPath)) {
    if (Test-Path -LiteralPath $generatedFile) {
        Remove-Item -LiteralPath $generatedFile -Force
    }
}

Push-Location $repo
try {
    & $cargo fmt --all -- --check
    if ($LASTEXITCODE -ne 0) { throw 'cargo fmt check failed.' }
    & $cargo check --workspace --locked
    if ($LASTEXITCODE -ne 0) { throw 'cargo check --workspace --locked failed.' }
    & $cargo clippy --workspace --all-targets --locked -- -D warnings
    if ($LASTEXITCODE -ne 0) { throw 'cargo clippy failed.' }
    if (-not $SkipTests) {
        & $cargo test --workspace --locked
        if ($LASTEXITCODE -ne 0) { throw 'cargo test --workspace --locked failed.' }
    }

    $env:KEYLUX_ICON_OUTPUT = $iconPath
    & $cargo build --release --locked
    if ($LASTEXITCODE -ne 0) { throw 'cargo build --release --locked failed.' }
} finally {
    Remove-Item Env:\KEYLUX_ICON_OUTPUT -ErrorAction SilentlyContinue
    Pop-Location
}

$versionOutput = Join-Path $env:TEMP ('keylux-vn-version-' + [guid]::NewGuid() + '.txt')
try {
    $process = Start-Process -FilePath (Join-Path $binaryDir 'KeyluxVN.exe') `
        -ArgumentList '--version' -RedirectStandardOutput $versionOutput `
        -WindowStyle Hidden -PassThru -Wait
    $binaryVersion = (Get-Content -LiteralPath $versionOutput -Raw).Trim()
} finally {
    Remove-Item -LiteralPath $versionOutput -Force -ErrorAction SilentlyContinue
}
if ($process.ExitCode -ne 0 -or $binaryVersion -ne "KeyluxVN $version") {
    throw "Release executable version mismatch; expected KeyluxVN $version."
}
if (-not (Test-Path -LiteralPath $iconPath)) {
    $generatedIcon = Get-ChildItem -Path (Join-Path $repo 'target\release\build\aula-app\*\out\Keylux-VN.ico') `
        -File -ErrorAction SilentlyContinue |
        Sort-Object -Property LastWriteTime -Descending |
        Select-Object -First 1
    if ($generatedIcon) {
        Copy-Item -LiteralPath $generatedIcon.FullName -Destination $iconPath
    } else {
        throw 'The Windows app icon was not generated for the installer.'
    }
}

if (-not (Test-Path -LiteralPath (Join-Path $binaryDir 'KeyluxVN.exe'))) {
    throw 'The release executable is missing.'
}

$stageDir = Join-Path $env:TEMP ('keylux-vn-portable-' + [guid]::NewGuid())
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $stageDir 'effects'), `
        (Join-Path $stageDir 'animations'), (Join-Path $stageDir 'docs'), `
        (Join-Path $stageDir 'licenses') | Out-Null
    Copy-Item -LiteralPath (Join-Path $binaryDir 'KeyluxVN.exe') -Destination $stageDir
    Copy-Item -Path (Join-Path $repo 'effects\*.rhai') -Destination (Join-Path $stageDir 'effects')
    Copy-Item -Path (Join-Path $repo 'docs\*.md') -Destination (Join-Path $stageDir 'docs')
    Copy-Item -LiteralPath (Join-Path $repo 'README.md'), `
        (Join-Path $repo 'CHANGELOG.md'), (Join-Path $repo 'LICENSE-MIT'), `
        (Join-Path $repo 'LICENSE-APACHE') -Destination $stageDir
    Copy-Item -LiteralPath (Join-Path $repo 'crates\aula-app\assets\NotoSans-Vietnamese.ttf'), `
        (Join-Path $repo 'crates\aula-app\assets\OFL.txt') -Destination (Join-Path $stageDir 'licenses')
    Set-Content -LiteralPath (Join-Path $stageDir 'animations\README.txt') `
        -Encoding UTF8 -Value 'Place personal animation files in this folder.'
    Compress-Archive -Path (Join-Path $stageDir '*') -DestinationPath $portablePath `
        -CompressionLevel Optimal -Force
} finally {
    if (Test-Path -LiteralPath $stageDir) {
        Remove-Item -LiteralPath $stageDir -Recurse -Force
    }
}

if ($innoCompiler) {
    if (-not (Test-Path -LiteralPath $iconPath)) {
        throw 'The Windows app icon was not exported for the installer.'
    }
    & $innoCompiler "/DAppVersion=$version" "/DSourceDir=$binaryDir" `
        "/DOutputDir=$distDir" "/DIconFile=$iconPath" $issPath
    if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compilation failed.' }
    if (-not (Test-Path -LiteralPath $installerPath)) {
        throw "Inno Setup reported success but the installer is missing: $installerPath"
    }
}

$packageFiles = @($portablePath)
if (Test-Path -LiteralPath $installerPath) { $packageFiles += $installerPath }
$hashLines = foreach ($packageFile in $packageFiles) {
    $hash = (Get-FileHash -LiteralPath $packageFile -Algorithm SHA256).Hash.ToLowerInvariant()
    '{0}  {1}' -f $hash, (Split-Path -Leaf $packageFile)
}
$encoding = New-Object -TypeName System.Text.UTF8Encoding -ArgumentList $false
[System.IO.File]::WriteAllLines($checksumPath, [string[]]$hashLines, $encoding)

$portable = Get-Item -LiteralPath $portablePath
Write-Output ("Created {0} ({1:N2} MiB)" -f $portable.FullName, ($portable.Length / 1MB))
if (Test-Path -LiteralPath $installerPath) {
    $installer = Get-Item -LiteralPath $installerPath
    Write-Output ("Created {0} ({1:N2} MiB)" -f $installer.FullName, ($installer.Length / 1MB))
}
Write-Output "Created $checksumPath"
if ($innoError) {
    throw "Portable package created, but the installer could not be built. $innoError"
}
