# Starts `neko RUN PROJECT` with a console of its own, and writes its pid to OUT.pid. The caller
# must not wait for the end of this script's pipes: neko keeps them open.
param([string]$Run, [string]$Project, [string]$Out, [string]$LibDir, [string]$Temp = '')
# The Ctrl-C test needs Ctrl-C to work in hxmutate. A parent that ignores it (a shell started in the
# background) passes that on to every process it starts, so switch it on again before starting neko.
Add-Type -Namespace W -Name C -MemberDefinition '[DllImport("kernel32.dll")] public static extern bool SetConsoleCtrlHandler(IntPtr h, bool add);'
[void][W.C]::SetConsoleCtrlHandler([IntPtr]::Zero, $false)
$env:HAXELIB_RUN = '1'
# A temporary folder of its own for hxmutate, so that the test sees what hxmutate left in it and nothing else.
if ($Temp -ne '') { $env:TEMP = $Temp; $env:TMP = $Temp }
Set-Content -Path "$Out.in" -Value ''
$p = Start-Process neko -ArgumentList @('"' + $Run + '"', '"' + $Project + '"') -WorkingDirectory $LibDir -WindowStyle Hidden -PassThru -RedirectStandardInput "$Out.in" -RedirectStandardOutput $Out -RedirectStandardError "$Out.err"
$null = $p.Handle
Set-Content -Path "$Out.pid" -Value $p.Id