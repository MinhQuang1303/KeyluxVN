# Exercises Setup under a private test APPDATA while preserving the real profile.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Installer)

$ErrorActionPreference = 'Stop'
$appId = '{9379B0F9-95E5-4A9F-A4E5-81D4D16A4812}_is1'
$uninstallKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$appId"
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$signInSuffix = ' --sign-in'
$shell = New-Object -ComObject WScript.Shell
$startMenuShortcut = Join-Path $shell.SpecialFolders('Programs') 'Keylux VN\Keylux VN.lnk'
$desktopShortcut = Join-Path $shell.SpecialFolders('Desktop') 'Keylux VN.lnk'
$originalAppData = $env:APPDATA
$originalTestAppData = $env:KEYLUX_TEST_APPDATA
if ([string]::IsNullOrWhiteSpace($originalAppData)) {
    throw 'APPDATA is not set; refusing to run the installer test.'
}
$realUserData = Join-Path $originalAppData 'keylux-vn'
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('keylux-vn-setup-' + [guid]::NewGuid())
$testAppData = Join-Path $testRoot 'Roaming'
$testUserData = Join-Path $testAppData 'keylux-vn'
$installDir = Join-Path $testRoot 'Custom install folder'
$installerPath = (Resolve-Path -LiteralPath $Installer).Path
$originalStartup = (Get-ItemProperty $runKey -Name 'Keylux VN' -ErrorAction SilentlyContinue).'Keylux VN'
$startMenuExisted = Test-Path -LiteralPath $startMenuShortcut
$desktopExisted = Test-Path -LiteralPath $desktopShortcut
$startupWasModified = $false
$testStartupCommand = $null
$testPassed = $false

if (Test-Path -LiteralPath $uninstallKey) {
    throw 'Keylux VN is already installed for this account; refusing to overwrite it.'
}
if ($startMenuExisted -or $desktopExisted) {
    throw 'A Keylux VN shortcut already exists; refusing to replace or remove it.'
}
if (@(Get-Process -Name KeyluxVN -ErrorAction SilentlyContinue).Count -gt 0) {
    throw 'Keylux VN is running; close it before testing the installer.'
}
if (Test-Path -LiteralPath $testRoot) {
    throw "The unique temporary test path already exists: $testRoot"
}

function Get-FileManifest([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return @()
    }

    $root = (Resolve-Path -LiteralPath $Path).Path
    $entries = Get-ChildItem -LiteralPath $root -Force -Recurse
    if (@($entries | Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint }).Count -gt 0) {
        throw "Refusing to hash data containing reparse points: $root"
    }

    $manifest = @(
        Get-ChildItem -LiteralPath $root -Force -File -Recurse | ForEach-Object {
            [pscustomobject]@{
                Path   = $_.FullName.Substring($root.Length + 1)
                Length = $_.Length
                Hash   = (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            }
        }
    )
    return $manifest
}

function Assert-ManifestUnchanged($Expected, [string]$Path) {
    $actual = @(Get-FileManifest $Path)
    if ($actual.Count -ne $Expected.Count) {
        throw "User data file count changed during testing: $Path"
    }
    foreach ($entry in $Expected) {
        $match = @($actual | Where-Object { $_.Path -ceq $entry.Path })
        if ($match.Count -ne 1 -or
            $match[0].Length -ne $entry.Length -or
            $match[0].Hash -ne $entry.Hash) {
            throw "User data changed during testing: $($entry.Path)"
        }
    }
}

function Get-StartupValue {
    (Get-ItemProperty $runKey -Name 'Keylux VN' -ErrorAction SilentlyContinue).'Keylux VN'
}

function Assert-TestEnvironment {
    if ($env:APPDATA -ne $testAppData -or $env:KEYLUX_TEST_APPDATA -ne $testAppData) {
        throw 'Installer/app environment escaped the isolated test APPDATA.'
    }
}

function Invoke-Setup([string[]]$SetupArgs) {
    Assert-TestEnvironment
    $process = Start-Process -FilePath $installerPath -ArgumentList $SetupArgs -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Setup exited with code $($process.ExitCode)." }
}

function Invoke-Uninstall([string]$DataChoice) {
    Assert-TestEnvironment
    if (-not (Test-Path -LiteralPath $uninstallKey)) {
        throw 'Keylux VN registration is missing; refusing to run an uninstaller.'
    }
    $entry = Get-ItemProperty -LiteralPath $uninstallKey
    $registeredDir = [IO.Path]::GetFullPath($entry.InstallLocation).TrimEnd('\')
    $expectedDir = [IO.Path]::GetFullPath($installDir).TrimEnd('\')
    if ($entry.DisplayName -ne 'Keylux VN' -or
        $entry.DisplayVersion -ne '1.0.0' -or
        $entry.Publisher -ne 'Do Minh Quang' -or
        -not [string]::Equals($registeredDir, $expectedDir, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to uninstall an app outside the isolated test directory: $registeredDir"
    }
    $uninstaller = Join-Path $installDir 'unins000.exe'
    if (-not (Test-Path -LiteralPath $uninstaller)) {
        throw "Uninstaller is missing: $uninstaller"
    }
    $process = Start-Process -FilePath $uninstaller `
        -ArgumentList @('/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', $DataChoice) `
        -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Uninstaller exited with code $($process.ExitCode)." }
}

function Invoke-Keylux([string]$Argument, [string]$OutputPath) {
    Assert-TestEnvironment
    $process = Start-Process -FilePath (Join-Path $installDir 'KeyluxVN.exe') `
        -ArgumentList $Argument -RedirectStandardOutput $OutputPath `
        -WindowStyle Hidden -PassThru -Wait
    if ($process.ExitCode -ne 0) { throw "Installed Keylux VN failed: $Argument" }
    Get-Content -LiteralPath $OutputPath -Raw
}

function Assert-Shortcut([string]$Path, [string]$ExpectedTarget) {
    if (-not (Test-Path -LiteralPath $Path)) { throw "Shortcut was not created: $Path" }
    $shortcut = $shell.CreateShortcut($Path)
    if (-not [string]::Equals($shortcut.TargetPath, $ExpectedTarget, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Shortcut points to '$($shortcut.TargetPath)' instead of '$ExpectedTarget'."
    }
}

function Assert-VietnameseUi([IntPtr]$WindowHandle) {
    Add-Type -AssemblyName UIAutomationClient
    $expectedLabel = 'Thi' + [char]0x1EBF + 't b' + [char]0x1ECB
    $condition = [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::NameProperty,
        $expectedLabel
    )
    $label = $null
    for ($attempt = 0; $attempt -lt 20; $attempt++) {
        $window = [System.Windows.Automation.AutomationElement]::FromHandle($WindowHandle)
        $label = $window.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $condition)
        if ($null -ne $label) { break }
        Start-Sleep -Milliseconds 250
    }
    if ($null -eq $label) {
        throw 'The expected Vietnamese UI label was not exposed to Windows UI Automation.'
    }
}

function Assert-GuiLaunch([string]$ShortcutPath) {
    $process = $null
    try {
        Assert-TestEnvironment
        $target = $shell.CreateShortcut($ShortcutPath).TargetPath
        $process = Start-Process -FilePath $target -PassThru
        for ($attempt = 0; $attempt -lt 40; $attempt++) {
            $process.Refresh()
            if ($process.MainWindowTitle -eq 'Keylux VN') { break }
            if ($process.HasExited) { throw "Keylux VN exited while opening from $ShortcutPath." }
            Start-Sleep -Milliseconds 250
        }
        if ($process.MainWindowTitle -ne 'Keylux VN') {
            throw "Keylux VN did not show its window from $ShortcutPath."
        }
        Assert-VietnameseUi $process.MainWindowHandle
    } finally {
        if ($null -ne $process) {
            $process.Refresh()
            if (-not $process.HasExited) {
                Stop-Process -Id $process.Id
                $process.WaitForExit(5000) | Out-Null
            }
        }
    }
}

function Assert-SingleInstance([string]$FirstShortcut, [string]$SecondShortcut) {
    $first = $null
    $second = $null
    try {
        Assert-TestEnvironment
        $firstTarget = $shell.CreateShortcut($FirstShortcut).TargetPath
        $first = Start-Process -FilePath $firstTarget -PassThru
        for ($attempt = 0; $attempt -lt 40; $attempt++) {
            $first.Refresh()
            if ($first.MainWindowTitle -eq 'Keylux VN') { break }
            if ($first.HasExited) { throw 'Keylux VN exited before its window was ready.' }
            Start-Sleep -Milliseconds 250
        }
        if ($first.MainWindowTitle -ne 'Keylux VN') { throw 'Keylux VN did not show its window.' }

        $secondTarget = $shell.CreateShortcut($SecondShortcut).TargetPath
        $second = Start-Process -FilePath $secondTarget -PassThru
        if (-not $second.WaitForExit(10000)) {
            throw 'A second Keylux VN process remained running.'
        }
        $first.Refresh()
        if ($first.HasExited) { throw 'Opening a second shortcut stopped the first Keylux VN instance.' }
    } finally {
        foreach ($process in @($second, $first)) {
            if ($null -ne $process) {
                $process.Refresh()
                if (-not $process.HasExited) {
                    Stop-Process -Id $process.Id
                    $process.WaitForExit(5000) | Out-Null
                }
            }
        }
    }
}

$originalUserData = @(Get-FileManifest $realUserData)

try {
    New-Item -ItemType Directory -Path $testAppData -Force | Out-Null
    $env:APPDATA = $testAppData
    $env:KEYLUX_TEST_APPDATA = $testAppData
    Assert-TestEnvironment

    New-Item -Path $runKey -Force | Out-Null
    Set-ItemProperty $runKey -Name 'Keylux VN' -Value '"C:\Old portable folder\KeyluxVN.exe" --sign-in'
    $startupWasModified = $true

    Invoke-Setup @(
        '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART',
        '/TASKS=desktopicon,startup',
        ('/DIR="' + $installDir + '"')
    )
    $exe = Join-Path $installDir 'KeyluxVN.exe'
    $testStartupCommand = '"' + $exe + '"' + $signInSuffix
    if (-not (Test-Path -LiteralPath $exe)) { throw 'The selected per-user install folder was not used.' }
    if (-not (Test-Path -LiteralPath $uninstallKey)) { throw 'Keylux VN is missing from Windows installed apps.' }
    $appEntry = Get-ItemProperty $uninstallKey
    if ($appEntry.DisplayVersion -ne '1.0.0') { throw "Unexpected Windows display version: $($appEntry.DisplayVersion)" }
    if ($appEntry.Publisher -ne 'Do Minh Quang') { throw "Unexpected Windows publisher: $($appEntry.Publisher)" }
    if (-not (Test-Path -LiteralPath (Join-Path $installDir 'licenses\NotoSans-Vietnamese.ttf'))) {
        throw 'The Vietnamese font license/resource was not installed.'
    }
    if ((Get-ChildItem -LiteralPath (Join-Path $installDir 'effects') -Filter '*.rhai').Count -lt 3) {
        throw 'The bundled RGB effects were not installed.'
    }
    Assert-Shortcut $startMenuShortcut $exe
    Assert-Shortcut $desktopShortcut $exe
    if ((Get-StartupValue) -ne ('"' + $exe + '"' + $signInSuffix)) {
        throw 'The selected Windows startup task was not registered.'
    }

    $settings = Join-Path $testUserData 'settings.json'
    [IO.Directory]::CreateDirectory($testUserData) | Out-Null
    [IO.File]::WriteAllText(
        $settings,
        '{"language":"vietnamese"}',
        ([System.Text.UTF8Encoding]::new($false))
    )
    Assert-GuiLaunch $desktopShortcut
    Assert-GuiLaunch $startMenuShortcut
    Assert-SingleInstance $desktopShortcut $startMenuShortcut

    $version = (Invoke-Keylux '--version' (Join-Path $testRoot 'version.txt')).Trim()
    if ($version -ne 'KeyluxVN 1.0.0') { throw "Unexpected executable version: $version" }
    $listing = Invoke-Keylux 'list' (Join-Path $testRoot 'effects.txt')
    if ($listing -notmatch '\[script: breathe\.rhai\]') { throw 'Installed effects were not discovered.' }

    $effects = Join-Path $testUserData 'content\effects'
    $editedEffect = Join-Path $effects 'breathe.rhai'
    if (-not (Test-Path -LiteralPath $editedEffect)) { throw 'User effects were not seeded in isolated APPDATA.' }
    Add-Content -LiteralPath $editedEffect '// preserved test edit'
    $effectHash = (Get-FileHash -LiteralPath $editedEffect).Hash
    $animation = Join-Path $testUserData 'content\animations\test-animation.json'
    [IO.Directory]::CreateDirectory((Split-Path -Parent $animation)) | Out-Null
    [IO.File]::WriteAllText($animation, '{"name":"preserve me"}', ([System.Text.UTF8Encoding]::new($false)))

    Invoke-Setup @(
        '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART',
        '/TASKS=desktopicon,startup',
        ('/DIR="' + $installDir + '"')
    )
    if (-not (Test-Path -LiteralPath $exe)) { throw 'In-place upgrade removed the installed executable.' }
    if ((Get-FileHash -LiteralPath $editedEffect).Hash -ne $effectHash -or
        -not (Test-Path -LiteralPath $animation) -or
        -not (Test-Path -LiteralPath $settings)) {
        throw 'Upgrade changed or removed isolated settings, effects, or animations.'
    }

    Invoke-Uninstall '/KEEPDATA'
    if ((Test-Path -LiteralPath $exe) -or (Test-Path -LiteralPath $uninstallKey)) {
        throw 'Keep-data uninstall left the app executable or Windows app registration.'
    }
    if (-not (Test-Path -LiteralPath $settings) -or
        (Get-FileHash -LiteralPath $editedEffect).Hash -ne $effectHash -or
        -not (Test-Path -LiteralPath $animation)) {
        throw 'The keep-data uninstall option did not preserve isolated user data.'
    }

    Invoke-Setup @(
        '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART',
        ('/DIR="' + $installDir + '"')
    )
    Invoke-Uninstall '/DELETEDATA'
    if ((Test-Path -LiteralPath $testUserData) -or (Test-Path -LiteralPath $uninstallKey)) {
        throw 'Delete-data uninstall left isolated data or app registration.'
    }
    if ((Test-Path -LiteralPath $startMenuShortcut) -or (Test-Path -LiteralPath $desktopShortcut)) {
        throw 'Uninstall left a test-created shortcut.'
    }
    if ((Get-StartupValue) -ne $null) {
        throw 'Uninstall left the test startup registration.'
    }

    Assert-ManifestUnchanged $originalUserData $realUserData
    $testPassed = $true
    Write-Output 'PASS: isolated install/upgrade/uninstall, shortcuts, GUI/Vietnamese UI, startup, version, effects, font, and data-preservation checks.'
} finally {
    $cleanupErrors = @()
    $env:APPDATA = $testAppData
    $env:KEYLUX_TEST_APPDATA = $testAppData

    if (Test-Path -LiteralPath $uninstallKey) {
        try {
            $entry = Get-ItemProperty -LiteralPath $uninstallKey
            $registeredDir = [IO.Path]::GetFullPath($entry.InstallLocation).TrimEnd('\')
            $expectedDir = [IO.Path]::GetFullPath($installDir).TrimEnd('\')
            if (-not [string]::Equals($registeredDir, $expectedDir, [StringComparison]::OrdinalIgnoreCase)) {
                throw "Registration points outside the isolated test directory: $registeredDir"
            }
            Invoke-Uninstall '/DELETEDATA'
        } catch {
            $cleanupErrors += "Isolated uninstall cleanup failed: $($_.Exception.Message)"
        }
    }

    foreach ($shortcutPath in @($startMenuShortcut, $desktopShortcut)) {
        if (Test-Path -LiteralPath $shortcutPath) {
            $shortcut = $shell.CreateShortcut($shortcutPath)
            if ([string]::Equals(
                $shortcut.TargetPath,
                (Join-Path $installDir 'KeyluxVN.exe'),
                [StringComparison]::OrdinalIgnoreCase
            )) {
                Remove-Item -LiteralPath $shortcutPath -Force
            } else {
                $cleanupErrors += "A shortcut changed during the test and was preserved: $shortcutPath"
            }
        }
    }

    $currentStartup = Get-StartupValue
    $expectedTestStartup = if ($null -ne $testStartupCommand) { $testStartupCommand } else { '"C:\Old portable folder\KeyluxVN.exe" --sign-in' }
    if ($startupWasModified -and
        ($currentStartup -eq $expectedTestStartup -or $null -eq $currentStartup)) {
        if ($null -ne $originalStartup) {
            Set-ItemProperty $runKey -Name 'Keylux VN' -Value $originalStartup
        } else {
            Remove-ItemProperty $runKey -Name 'Keylux VN' -ErrorAction SilentlyContinue
        }
    } elseif ($currentStartup -ne $originalStartup) {
        $cleanupErrors += 'The startup registry value changed independently during testing and was left untouched.'
    }

    $env:APPDATA = $originalAppData
    if ($null -ne $originalTestAppData) {
        $env:KEYLUX_TEST_APPDATA = $originalTestAppData
    } else {
        Remove-Item Env:\KEYLUX_TEST_APPDATA -ErrorAction SilentlyContinue
    }

    try {
        Assert-ManifestUnchanged $originalUserData $realUserData
    } catch {
        $cleanupErrors += "Real user-data integrity check failed: $($_.Exception.Message)"
    }

    if ($testPassed -and $cleanupErrors.Count -eq 0 -and
        -not (Test-Path -LiteralPath $uninstallKey) -and
        -not (Test-Path -LiteralPath $testUserData)) {
        Remove-Item -LiteralPath $testRoot -Recurse -Force
    } elseif (Test-Path -LiteralPath $testRoot) {
        Write-Warning "Isolated test files were retained for inspection: $testRoot"
    }

    if ($cleanupErrors.Count -gt 0) {
        throw ($cleanupErrors -join [Environment]::NewLine)
    }
}
