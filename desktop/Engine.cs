using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace DirtTown.Installer
{
    // Both front ends carry their own copy of the same readable BAT engine. Never
    // execute a neighbouring script, and never compose a command out of user input.
    internal static class Engine
    {
        internal const string Bootstrap = @"
$ErrorActionPreference='Stop';
$env:DTINST_LIBRARY_ONLY='1';
$env:DTINST_ARG_PACK='';
$module=[Reflection.Assembly]::Load([IO.File]::ReadAllBytes($env:DTINST_SELF));
$stream=$module.GetManifestResourceStream('Installer.bat');
$reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true));
try { $text=$reader.ReadToEnd() } finally { $reader.Dispose() };
$offset=$text.IndexOf([char]10+'###DTINST_PS_BEGIN###',[StringComparison]::Ordinal);
if($offset -lt 0){throw 'Installer engine is incomplete.'};
. ([scriptblock]::Create($text.Substring($offset+1)));
$values=[Collections.Generic.List[string]]::new();
for($argIndex=0;$argIndex -lt [int]$env:DTINST_ARG_COUNT;$argIndex++){
 $values.Add([Environment]::GetEnvironmentVariable('DTINST_OPT_'+$argIndex))
};
try { $resultCode=Invoke-Main -CliArgs $values.ToArray(); exit ([int]$resultCode) }
catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }";

        internal static ProcessStartInfo CreateStart(IReadOnlyList<string> options, bool capture)
        {
            var system = Environment.GetFolderPath(Environment.SpecialFolder.System);
            var ps = Path.Combine(system, @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(ps)) throw new FileNotFoundException("Windows PowerShell 5.1: " + ps);
            var info = new ProcessStartInfo {
                FileName = ps,
                Arguments = "-NoLogo -NoProfile " + (capture ? "-NonInteractive " : "") + "-Command \"" + Bootstrap + "\"",
                UseShellExecute = false,
                CreateNoWindow = capture,
                RedirectStandardOutput = capture,
                RedirectStandardError = capture,
                RedirectStandardInput = capture,
                WorkingDirectory = capture ? system : Environment.CurrentDirectory
            };
            if (capture) info.StandardOutputEncoding = info.StandardErrorEncoding = new UTF8Encoding(false);
            info.EnvironmentVariables["DTINST_SELF"] = Assembly.GetExecutingAssembly().Location;
            info.EnvironmentVariables["DTINST_ARG_COUNT"] = options.Count.ToString(CultureInfo.InvariantCulture);
            // Pass each option literally, including &, quotes, percent signs and non-ASCII paths.
            for (var i = 0; i < options.Count; ++i)
            {
                if (string.IsNullOrEmpty(options[i])) throw new ArgumentException("Empty argument: " + (i + 1));
                info.EnvironmentVariables["DTINST_OPT_" + i.ToString(CultureInfo.InvariantCulture)] = options[i];
            }
            return info;
        }

        public static int ConsoleMain(string[] args)
        {
            try
            {
                using (var process = Process.Start(CreateStart(args, false)))
                {
                    process.WaitForExit();
                    return process.ExitCode;
                }
            }
            catch (Exception ex) { Console.Error.WriteLine(ex.Message); return 1; }
        }

#if !CONSOLE
        internal sealed class Reply
        {
            public int ExitCode;
            public string Text;
            public bool Success => ExitCode == 0;
        }

        // Only read-only queries can be interrupted. In particular, never kill a
        // writer, not even if its window receives a close request during rollback.
        internal static Task<Reply> QueryAsync(string[] args, CancellationToken token, IProgress<string> progress = null)
        {
            if (token.CanBeCanceled && (args.Length == 0 || (args[0] != "--snapshot" && args[0] != "--diagnose" && args[0] != "--verify-files")))
                throw new InvalidOperationException("Only inspections can be cancelled.");
            return Task.Run(() =>
            {
                token.ThrowIfCancellationRequested();
                using (var p = new Process { StartInfo = CreateStart(args, true) })
                {
                    var stdout = new StringBuilder();
                    p.OutputDataReceived += (_, line) => {
                        if (line.Data == null) return;
                        stdout.AppendLine(line.Data);
                        if (progress != null && line.Data.Length > 0 && line.Data.Length <= 500)
                            progress.Report(line.Data);
                    };
                    p.Start();
                    p.StandardInput.Close();
                    var errors = p.StandardError.ReadToEndAsync();
                    p.BeginOutputReadLine();
                    using (token.Register(() => {
                        try { if (!p.HasExited) p.Kill(); } catch (InvalidOperationException) { }
                        catch (System.ComponentModel.Win32Exception) { }
                    })) p.WaitForExit();
                    token.ThrowIfCancellationRequested();
                    var stderr = errors.GetAwaiter().GetResult();
                    if (!string.IsNullOrWhiteSpace(stderr)) stdout.AppendLine(stderr);
                    return new Reply { ExitCode = p.ExitCode, Text = stdout.ToString().Trim() };
                }
            }, token);
        }
#endif
    }
}
