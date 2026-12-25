## Runs Godot with a real renderer and no window on the user's screen.
##
##   powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot_quiet.ps1 --script checks/battle/capture_formation_battle.gd
##
## Every argument goes to Godot as it is; --path and a silent audio driver are added. Output
## comes back on this console, and the exit code is Godot's, or 124 when it ran past the time
## limit: 600 seconds, or the NOGG_QUIET_TIMEOUT environment variable. NOGG_QUIET_GODOT names
## another Godot to run.
##
## The window opens on a Windows desktop of its own, which is never shown. So it covers
## nothing, has no taskbar button and cannot take the keyboard, and still renders in full.
## A minimized window would not do: Godot stops drawing those.
##
## Godot is tied to this script: if the script is stopped, Godot closes too, so nothing
## invisible is left running. Never use it for a window somebody has to look at or play.

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Text;

public static class QuietDesktop
{
	const uint GENERIC_ALL = 0x10000000;
	const uint CREATE_SUSPENDED = 0x4;
	const int STARTF_USESTDHANDLES = 0x100;
	const uint HANDLE_FLAG_INHERIT = 1;
	const uint JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE = 0x2000;
	const int JobObjectExtendedLimitInformation = 9;
	const uint WAIT_TIMEOUT = 0x102;

	[StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
	struct STARTUPINFO
	{
		public int cb;
		public string lpReserved, lpDesktop, lpTitle;
		public int dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars, dwFillAttribute, dwFlags;
		public short wShowWindow, cbReserved2;
		public IntPtr lpReserved2, hStdInput, hStdOutput, hStdError;
	}

	[StructLayout(LayoutKind.Sequential)]
	struct PROCESS_INFORMATION { public IntPtr hProcess, hThread; public int dwProcessId, dwThreadId; }

	[StructLayout(LayoutKind.Sequential)]
	struct JOB_LIMITS
	{
		public long PerProcessUserTimeLimit, PerJobUserTimeLimit;
		public uint LimitFlags;
		public UIntPtr MinimumWorkingSetSize, MaximumWorkingSetSize;
		public uint ActiveProcessLimit;
		public UIntPtr Affinity;
		public uint PriorityClass, SchedulingClass;
		public ulong ReadOps, WriteOps, OtherOps, ReadBytes, WriteBytes, OtherBytes;
		public UIntPtr ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemoryUsed, PeakJobMemoryUsed;
	}

	[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern IntPtr CreateDesktop(string name, IntPtr device, IntPtr mode, int flags, uint access, IntPtr security);
	[DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr desktop);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern bool CreateProcess(string app, StringBuilder commandLine, IntPtr processSecurity, IntPtr threadSecurity,
		bool inherit, uint flags, IntPtr environment, string directory, ref STARTUPINFO startup, out PROCESS_INFORMATION process);
	[DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int which);
	[DllImport("kernel32.dll")] static extern bool SetHandleInformation(IntPtr handle, uint mask, uint flags);
	[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
	static extern IntPtr CreateJobObject(IntPtr security, string name);
	[DllImport("kernel32.dll", SetLastError = true)]
	static extern bool SetInformationJobObject(IntPtr job, int kind, ref JOB_LIMITS limits, int size);
	[DllImport("kernel32.dll", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
	[DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr process, uint code);
	[DllImport("kernel32.dll")] static extern uint ResumeThread(IntPtr thread);
	[DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr handle, uint milliseconds);
	[DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr process, out uint code);
	[DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr handle);

	static void Check(bool worked, string what)
	{
		if (!worked) throw new Win32Exception(Marshal.GetLastWin32Error(), what);
	}

	static string Quote(string value)
	{
		if (value.Length > 0 && value.IndexOfAny(new[] { ' ', '\t', '"' }) < 0) return value;
		var quoted = new StringBuilder("\"");
		int slashes = 0;
		foreach (char letter in value)
		{
			if (letter == '\\') { slashes++; continue; }
			quoted.Append('\\', letter == '"' ? slashes * 2 + 1 : slashes).Append(letter);
			slashes = 0;
		}
		return quoted.Append('\\', slashes * 2).Append('"').ToString();
	}

	static IntPtr Inherited(int which)
	{
		IntPtr handle = GetStdHandle(which);
		SetHandleInformation(handle, HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT);
		return handle;
	}

	public static int Run(string exe, string[] arguments, string directory, int timeoutSeconds)
	{
		string name = "nogg-quiet-" + Guid.NewGuid().ToString("N");
		IntPtr desktop = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, GENERIC_ALL, IntPtr.Zero);
		Check(desktop != IntPtr.Zero, "CreateDesktop");
		IntPtr job = CreateJobObject(IntPtr.Zero, null);
		Check(job != IntPtr.Zero, "CreateJobObject");
		var limits = new JOB_LIMITS { LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE };
		Check(SetInformationJobObject(job, JobObjectExtendedLimitInformation, ref limits, Marshal.SizeOf(limits)), "SetInformationJobObject");

		var line = new StringBuilder(Quote(exe));
		foreach (string argument in arguments) line.Append(' ').Append(Quote(argument));
		var startup = new STARTUPINFO { lpDesktop = name, dwFlags = STARTF_USESTDHANDLES };
		startup.cb = Marshal.SizeOf(startup);
		startup.hStdInput = Inherited(-10);
		startup.hStdOutput = Inherited(-11);
		startup.hStdError = Inherited(-12);
		PROCESS_INFORMATION process;
		Check(CreateProcess(exe, line, IntPtr.Zero, IntPtr.Zero, true, CREATE_SUSPENDED, IntPtr.Zero, directory, ref startup, out process), "CreateProcess");
		if (!AssignProcessToJobObject(job, process.hProcess))
		{
			int error = Marshal.GetLastWin32Error();
			TerminateProcess(process.hProcess, 1);
			throw new Win32Exception(error, "AssignProcessToJobObject");
		}
		ResumeThread(process.hThread);
		uint code = 124;
		if (WaitForSingleObject(process.hProcess, (uint)timeoutSeconds * 1000) == WAIT_TIMEOUT)
			Console.Error.WriteLine("godot_quiet: stopped after " + timeoutSeconds + " seconds");
		else
			GetExitCodeProcess(process.hProcess, out code);
		CloseHandle(process.hThread);
		CloseHandle(process.hProcess);
		CloseHandle(job);
		CloseDesktop(desktop);
		return unchecked((int)code);
	}
}
'@

$timeout = 600
if ($env:NOGG_QUIET_TIMEOUT) {
	$timeout = [int]$env:NOGG_QUIET_TIMEOUT
}
$godot = Join-Path $root 'Godot_v4.4-stable_win64.exe'
if ($env:NOGG_QUIET_GODOT) {
	$godot = $env:NOGG_QUIET_GODOT
}
[string[]]$godotArguments = @('--path', '.', '--audio-driver', 'Dummy') + $args
exit [QuietDesktop]::Run($godot, $godotArguments, $root, $timeout)
