# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (C) 2027 DeBoenni

param(
    [string]$Version = '7.6.11',
    [string]$Rid = 'win-x64'
)

$ErrorActionPreference = 'Stop'

$dest = Join-Path $PSScriptRoot "PowerShell-$Version-$Rid"

if (Test-Path (Join-Path $dest 'pwsh.exe')) {
    Write-Host "already installed"
    return
}

$url = "https://github.com/PowerShell/PowerShell/releases/download/v$Version/PowerShell-$Version-$Rid.zip"
$zip = Join-Path $env:TEMP "pwsh-$Version.zip"

Invoke-WebRequest -Uri $url -OutFile $zip
Expand-Archive -Path $zip -DestinationPath $dest -Force

& (Join-Path $dest 'pwsh.exe') -NoProfile -Command '$PSVersionTable.PSVersion.ToString()'