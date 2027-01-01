## Makes the EXEs that open one part of the game, in the project folder:
##
##   World Map.exe    the desert world map, the scene the game opens on
##   Debug Lab.exe    the Lab, on the last setup used
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/launchers/build.ps1
##
## They run the project as it is on disk, so a change to the game needs no new build. Build them
## again only when Launcher.cs or the list below changed, or the project folder moved. To add
## one, add it to the list. They are not committed. Needs Windows PowerShell 5.1, nothing else.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

$launchers = @(
	@{ Title = 'World Map'; Arguments = 'res://scenes/WorldMapScreen.tscn' }
	# The same arguments as tools/lab/lab.ps1, which says why the frame rate is fixed.
	@{ Title = 'Debug Lab'; Arguments = '--fixed-fps 60 res://tools/lab/Lab.tscn -- --from-command' }
)

# The project's icon as it is, in the container Windows wants: a 22 byte header, then the PNG.
$png = [IO.File]::ReadAllBytes((Join-Path $root 'assets/textures/icon.png'))
$header = [byte[]](0, 0, 1, 0, 1, 0, $png[19], $png[23], 0, 0, 1, 0, 32, 0) +
	[BitConverter]::GetBytes([int]$png.Length) + [BitConverter]::GetBytes([int]22)
$icon = Join-Path ([IO.Path]::GetTempPath()) ('nogg-{0}.ico' -f [guid]::NewGuid().ToString('N'))
[IO.File]::WriteAllBytes($icon, [byte[]]($header + $png))

try {
	$source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Launcher.cs'))
	foreach ($launcher in $launchers) {
		$exe = Join-Path $root ($launcher.Title + '.exe')
		$options = New-Object System.CodeDom.Compiler.CompilerParameters
		$options.GenerateExecutable = $true
		$options.OutputAssembly = $exe
		$options.CompilerOptions = '/target:winexe /optimize "/win32icon:{0}"' -f $icon
		[void]$options.ReferencedAssemblies.AddRange(@('System.dll', 'System.Windows.Forms.dll'))
		$code = $source.Replace('%TITLE%', $launcher.Title).Replace('%ARGUMENTS%', $launcher.Arguments).Replace('%ROOT%', $root)
		$result = (New-Object Microsoft.CSharp.CSharpCodeProvider).CompileAssemblyFromSource($options, $code)
		if ($result.Errors.HasErrors) {
			throw ('{0}: {1}' -f $exe, ($result.Errors -join "`n"))
		}
		Write-Output "built $exe"
	}
} finally {
	Remove-Item -LiteralPath $icon
}
