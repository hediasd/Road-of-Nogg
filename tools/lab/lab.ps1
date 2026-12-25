## The Lab: look at one reaction, spell or window of the formation battle.
##
##   lab.ps1                        opens it on the last setup used
##   lab.ps1 -Case <name>           opens that case
##   lab.ps1 -Case <name> -Shots    renders its pictures into battle_output/lab/<name>/ and quits,
##                                  without showing a window
##   lab.ps1 -List                  prints every case with its title
##
## A case is a file in tools/lab/cases/, named with or without .json; a path to one from
## elsewhere works too. With -Shots the name may hold wildcards, "reactions_*".
##
## Never prompts. Returns when the Lab is closed, with Godot's exit code: 1 when there is no
## such case, or something was wrong with one that was rendered.
##
## --fixed-fps makes every frame 1/60 s of battle time, which is what the Lab's clock and the
## pictures stand on.

[CmdletBinding()]
param(
	[string]$Case = '',
	[switch]$Shots,
	[switch]$List
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

if ($List) {
	foreach ($file in Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'cases') -Filter '*.json' | Sort-Object Name) {
		$title = (Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json).title
		Write-Output ('{0,-34} {1}' -f $file.BaseName, $title)
	}
	exit 0
}

if ($Case -ne '' -and (Test-Path -LiteralPath $Case -PathType Leaf)) {
	$Case = (Resolve-Path -LiteralPath $Case).ProviderPath
}

if ($Shots) {
	$arguments = @('--fixed-fps', '60', '--resolution', '320x180', 'res://tools/lab/Lab.tscn', '--', '--from-command')
	if ($Case -ne '') {
		$arguments += '--case={0}' -f $Case
	}
	$arguments += '--shots'
	if (-not $env:NOGG_QUIET_TIMEOUT) {
		$env:NOGG_QUIET_TIMEOUT = 3600
	}
	& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'tools/godot_quiet.ps1') @arguments
	exit $LASTEXITCODE
}

$arguments = @('--path', '.', '--fixed-fps', '60', 'res://tools/lab/Lab.tscn', '--', '--from-command')
if ($Case -ne '') {
	$arguments += '"--case={0}"' -f $Case
}
$process = Start-Process -FilePath (Join-Path $root 'Godot_v4.4-stable_win64.exe') -ArgumentList $arguments `
	-WorkingDirectory $root -NoNewWindow -Wait -PassThru
exit $process.ExitCode
