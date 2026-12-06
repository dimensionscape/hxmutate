# Sends Ctrl-C to the console of the process with the pid PID, as the keyboard does.
param([uint32]$ProcessId)
Add-Type -Namespace W -Name K -MemberDefinition @"
[DllImport("kernel32.dll")] public static extern bool FreeConsole();
[DllImport("kernel32.dll")] public static extern bool AttachConsole(uint p);
[DllImport("kernel32.dll")] public static extern bool SetConsoleCtrlHandler(IntPtr h, bool add);
[DllImport("kernel32.dll")] public static extern bool GenerateConsoleCtrlEvent(uint e, uint g);
"@
[void][W.K]::FreeConsole()
[void][W.K]::AttachConsole($ProcessId)
[void][W.K]::SetConsoleCtrlHandler([IntPtr]::Zero, $true)
[void][W.K]::GenerateConsoleCtrlEvent(0, 0)
Start-Sleep 1