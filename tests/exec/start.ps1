# Starts `neko RUN PROJECT` with a console of its own, and writes its pid to OUT.pid. The caller
# must not wait for the end of this script's pipes: neko keeps them open.
param([string]$Run, [string]$Project, [string]$Out, [string]$LibDir)
$env:HAXELIB_RUN = '1'
Set-Content -Path "$Out.in" -Value ''
$p = Start-Process neko -ArgumentList @('"' + $Run + '"', '"' + $Project + '"') -WorkingDirectory $LibDir -WindowStyle Hidden -PassThru -RedirectStandardInput "$Out.in" -RedirectStandardOutput $Out -RedirectStandardError "$Out.err"
$null = $p.Handle
Set-Content -Path "$Out.pid" -Value $p.Id