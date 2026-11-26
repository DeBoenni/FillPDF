#Requires -Version 7.0

# Dot-source the function library, then load iText and its dependencies from lib\
Get-ChildItem -Path (Join-Path $PSScriptRoot 'functions' '*.ps1') -File | ForEach-Object { . $_.FullName }

Import-iText
