<#
.SYNOPSIS
    Set or remove the CRT shader in Windows Terminal's settings.json.

.DESCRIPTION
    Sets "experimental.pixelShaderPath" on the default profile (defaultProfile).
    Backs up settings.json to *.bak before making changes.

.PARAMETER Uninstall
    When specified, removes the shader setting and reverts.

.PARAMETER SettingsPath
    Use to specify the settings.json path explicitly (auto-detected otherwise).

.EXAMPLE
    ./install.ps1
    ./install.ps1 -Uninstall
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,

    [string]$SettingsPath
)

$ErrorActionPreference = 'Stop'

# --- Locate settings.json ---------------------------------------------------
function Find-SettingsPath {
    $candidates = @(
        # Store version of Windows Terminal
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'),
        # Preview version
        (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json'),
        # Non-Store version (winget/scoop, etc.)
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\settings.json')
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { return $c }
    }
    return $null
}

if (-not $SettingsPath) {
    $SettingsPath = Find-SettingsPath
}

if (-not $SettingsPath -or -not (Test-Path $SettingsPath)) {
    Write-Error "Could not find settings.json. Specify it explicitly with -SettingsPath."
    return
}

# --- Resolve the absolute shader path ---------------------------------------
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$shaderFile = 'crt.hlsl'
$shaderPath = Join-Path $scriptRoot "shaders\$shaderFile"

if (-not $Uninstall -and -not (Test-Path $shaderPath)) {
    Write-Error "Shader file not found: $shaderPath"
    return
}

# --- Load (minimal preprocessing to tolerate JSONC comments) ----------------
$raw = Get-Content -Raw -LiteralPath $SettingsPath
# Strip line comments (// ...); only at line start / after whitespace so URLs' // survive
$jsonText = [regex]::Replace($raw, '(?m)^\s*//.*$', '')
$settings = $jsonText | ConvertFrom-Json

# --- Backup -----------------------------------------------------------------
$backup = "$SettingsPath.bak"
Copy-Item -LiteralPath $SettingsPath -Destination $backup -Force
Write-Host "Created a backup: $backup"

# --- Determine the target profile (defaultProfile) --------------------------
$defaultGuid = $settings.defaultProfile
$target = $null
foreach ($p in $settings.profiles.list) {
    if ($p.guid -eq $defaultGuid) { $target = $p; break }
}
if (-not $target) {
    # Fall back to the first profile if not found
    $target = $settings.profiles.list[0]
}

$propName = 'experimental.pixelShaderPath'

if ($Uninstall) {
    if ($target.PSObject.Properties.Name -contains $propName) {
        $target.PSObject.Properties.Remove($propName)
        Write-Host "Removed the shader setting from profile '$($target.name)'."
    } else {
        Write-Host "Profile '$($target.name)' had no shader setting."
    }
} else {
    if ($target.PSObject.Properties.Name -contains $propName) {
        $target.$propName = $shaderPath
    } else {
        $target | Add-Member -NotePropertyName $propName -NotePropertyValue $shaderPath
    }
    Write-Host "Set $shaderFile on profile '$($target.name)'."
    Write-Host "  -> $shaderPath"
}

# --- Write back -------------------------------------------------------------
$settings | ConvertTo-Json -Depth 32 | Set-Content -LiteralPath $SettingsPath -Encoding UTF8
Write-Host "Done. Open a new tab in Windows Terminal to verify."
