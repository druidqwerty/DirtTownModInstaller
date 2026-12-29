using System;
using System.Linq;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyCompany("druidqwerty")]
[assembly: AssemblyProduct("Dirt Town Mod Installer")]
[assembly: AssemblyCopyright("Copyright © 2026 druidqwerty")]
[assembly: ComVisible(false)]
#if CONSOLE
[assembly: AssemblyTitle("Dirt Town Mod Installer • Console")]
#else
[assembly: AssemblyTitle("Dirt Town Mod Installer • Glass")]
#endif

namespace DirtTown.Installer
{
    internal static class Program
    {
        [STAThread]
        public static int Main(string[] args)
        {
#if CONSOLE
            return Engine.ConsoleMain(args);
#else
            if (args.Length > 0 && args[0].Equals("--console", StringComparison.OrdinalIgnoreCase))
                return OpenConsole(args.Skip(1).ToArray());
            try { return Glass.Run(args); }
            catch (Exception ex)
            {
                // A failed GUI launcher can never replay an action in the console.
                var ru = System.Globalization.CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ru";
                if (args.Length!=0)
                {
                    var info=ru?"Не удалось открыть Glass с этими параметрами. Запустите DirtTownModInstaller.Console.exe.":"Could not start Glass with these options. Run DirtTownModInstaller.Console.exe.";
                    MessageBoxW(IntPtr.Zero,info+"\n\n"+ex.GetBaseException().Message,"Dirt Town Mod Installer",0x30);
                    return 1;
                }
                var msg = ru ? "Не удалось открыть Glass. Запустить консольное меню?" : "Unable to open Glass. Start the console menu?";
                if (MessageBoxW(IntPtr.Zero, msg + "\n\n" + ex.GetBaseException().Message,
                    "Dirt Town Mod Installer", 0x00000134) == 6) return OpenConsole(Array.Empty<string>());
                return 1;
            }
#endif
        }
#if !CONSOLE
        [DllImport("kernel32.dll")] private static extern bool AttachConsole(uint processId);
        [DllImport("kernel32.dll")] private static extern bool AllocConsole();
        [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
        private static extern int MessageBoxW(IntPtr parent, string message, string caption, uint options);
        private static int OpenConsole(string[] args)
        {
            if (!AttachConsole(0xffffffff) && !AllocConsole()) return 1;
            return Engine.ConsoleMain(args);
        }
#endif
    }
}
