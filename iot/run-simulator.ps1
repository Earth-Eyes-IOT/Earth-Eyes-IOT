param([switch]$VirtuelsSeuls)

$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot '.venv/Scripts/python.exe'
if (-not (Test-Path -LiteralPath $runner)) {
    throw 'Lancer install.ps1 avant le simulateur.'
}
$simulator = Join-Path $PSScriptRoot 'simulate_nodes.py'
$options = @()
if ($VirtuelsSeuls) { $options += '--virtuels-seuls' }
& $runner $simulator @options
exit $LASTEXITCODE
