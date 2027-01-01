// Opens one scene of the project in Godot, with no console window. tools/launchers/build.ps1
// fills in the names between the percent signs and makes one EXE per scene.
//
// The project is the folder the EXE is in, or else the one it was built from, so the EXE also
// works from the desktop. Arguments given to it go to Godot. It stays until Godot closes and
// passes on its exit code, which is what lets tools/godot_quiet.ps1 run it unseen.

using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;

static class Launcher
{
	const string Title = @"%TITLE%";
	const string Arguments = @"%ARGUMENTS%";
	const string BuiltFrom = @"%ROOT%";
	const string Godot = "Godot_v4.4-stable_win64.exe";

	static bool IsProject(string folder)
	{
		return File.Exists(Path.Combine(folder, "project.godot")) && File.Exists(Path.Combine(folder, Godot));
	}

	static int Main(string[] extra)
	{
		string root = AppDomain.CurrentDomain.BaseDirectory;
		if (!IsProject(root)) root = BuiltFrom;
		if (!IsProject(root))
		{
			return Fail("No project found in\n" + root + "\n\nThat folder needs both project.godot and " + Godot + ".");
		}
		var line = new StringBuilder("--path .");
		foreach (string argument in extra) line.Append(" \"").Append(argument).Append('"');
		line.Append(' ').Append(Arguments);
		try
		{
			var start = new ProcessStartInfo(Path.Combine(root, Godot), line.ToString());
			start.WorkingDirectory = root;
			start.UseShellExecute = false;
			using (Process godot = Process.Start(start))
			{
				godot.WaitForExit();
				return godot.ExitCode;
			}
		}
		catch (Exception error)
		{
			return Fail("Godot did not start.\n\n" + error.Message);
		}
	}

	static int Fail(string what)
	{
		MessageBox.Show(what, Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
		return 1;
	}
}
