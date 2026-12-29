using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Text.RegularExpressions;

namespace DirtTown.Installer
{
    // POCO property names follow the engine's versioned snapshot. These DTOs carry
    // data only; no paths or executable actions are taken from a saved selection.
    public sealed class Snapshot
    {
        public int schema { get; set; }
        public string version { get; set; }
        public string language { get; set; }
        public string source { get; set; }
        public string gameDir { get; set; }
        public string workshopDir { get; set; }
        public string profileDir { get; set; }
        public string stateDir { get; set; }
        public bool gameValid { get; set; }
        public bool hasDataPack { get; set; }
        public bool profileValid { get; set; }
        public int saveFiles { get; set; }
        public bool gameMatchesManifest { get; set; }
        public string stateToken { get; set; }
        public bool workshopValid { get; set; }
        public bool backupSaves { get; set; }
        public string branch { get; set; }
        public bool branchOk { get; set; }
        public bool pendingSwitch { get; set; }
        public string buildId { get; set; }
        public string[] running { get; set; }
        public string bundleDir { get; set; }
        public string packVersion { get; set; }
        public bool bundleConflict { get; set; }
        public ModState[] mods { get; set; }
        public Backup[] backups { get; set; }

        internal static Snapshot Read(string text, Catalog catalog)
        {
            var s = Json.Parse<Snapshot>(text);
            if (s == null || s.schema != 1 || s.version != BuildInfo.Version || s.running == null || s.backups == null ||
                !Regex.IsMatch(s.stateToken ?? "", @"\A[a-f0-9]{64}\z") ||
                s.mods == null || !Options.Sources.Contains(s.source) || string.IsNullOrWhiteSpace(s.stateDir) ||
                s.mods.Length != catalog.Entries.Length || s.mods.Any(m => m == null || m.warnings == null || string.IsNullOrEmpty(m.status)) ||
                !new HashSet<string>(s.mods.Select(m => m.id)).SetEquals(catalog.Entries.Select(x => x.id)))
                throw new InvalidDataException("Installer snapshot / catalog mismatch.");
            return s;
        }
    }

    public sealed class ModState
    {
        public string id { get; set; }
        public string status { get; set; }
        public bool installed { get; set; }
        public bool foreign { get; set; }
        public bool duplicate { get; set; }
        public bool broken { get; set; }
        public bool inBundle { get; set; }
        public string current { get; set; }
        public string available { get; set; }
        public string[] warnings { get; set; }
        public string[] legacyPaths { get; set; }
        // Historical wire name: actual Workshop files, not an update provider.
        internal bool LegacyWorkshop => status == "ManagedBySteam" || (id == "g350d_pack" && duplicate);
        internal bool Update => status == "UpdateAvailable";
        internal bool Conflict => foreign || status == "ConflictForeign";
        internal bool HasVersion => !string.IsNullOrWhiteSpace(available) && available != "-";
    }

    public sealed class Backup
    {
        public string id { get; set; }
        public string modId { get; set; }
        public string action { get; set; }
        public string timestamp { get; set; }
        public bool includesSaves { get; set; }
        public int files { get; set; }

        internal bool ValidId => id != null && Regex.IsMatch(id, @"\A[0-9]{8}-[0-9]{6}_[A-Za-z0-9_-]{1,160}\z", RegexOptions.CultureInvariant);
    }

    public sealed class Catalog
    {
        public int app_id { get; set; }
        public string author_name { get; set; }
        public Entry[] mods { get; set; }
        internal Entry[] Entries { get; private set; }
        internal Entry Find(string id) => Entries.FirstOrDefault(x => x.id == id);
        internal static Catalog Load()
        {
            using (var stream = Assets.Open("Catalog.json"))
            {
                var catalog = (Catalog)new DataContractJsonSerializer(typeof(Catalog)).ReadObject(stream);
                if (catalog?.app_id != 5275590 || catalog.author_name != "druidqwerty") throw new InvalidDataException("Catalog");
                catalog.Entries = catalog.mods.Where(x => x.install_type != "self_tool" && x.install_type != "discovered_remote").ToArray();
                if (catalog.Entries.Length == 0 || catalog.Entries.Any(x => !Regex.IsMatch(x.id, "^[a-z0-9_]+$")) ||
                    catalog.Entries.Select(x => x.id).Distinct().Count() != catalog.Entries.Length) throw new InvalidDataException("Catalog IDs");
                return catalog;
            }
        }
    }

    public sealed class Entry
    {
        public string id { get; set; }
        public string install_type { get; set; }
        public string name_en { get; set; }
        public string name_ru { get; set; }
        public string description_en { get; set; }
        public string description_ru { get; set; }
        public string notes_en { get; set; }
        public string notes_ru { get; set; }
        public string[] files { get; set; }
        public string[] directories { get; set; }
        public string native_mod_folder { get; set; }
        public string workshop_id { get; set; }
        public string verified_tag { get; set; }
        public int verified_revision { get; set; }
        internal string ReferenceVersion => string.IsNullOrWhiteSpace(verified_tag) ? "" :
            verified_tag + (verified_revision > 0 ? " · rev. " + verified_revision : "");
        public bool allow_prerelease { get; set; }
        internal bool Native => install_type == "native_workshop_mod";
    }

    public sealed class SelectionFile
    {
        public int schema { get; set; }
        public int appId { get; set; }
        public string[] mods { get; set; }
        internal static string[] Read(string path, Catalog catalog)
        {
            using (var file = File.OpenRead(path))
            {
                if (file.Length > 16384) throw new InvalidDataException("16 KiB");
                var value = (SelectionFile)new DataContractJsonSerializer(typeof(SelectionFile)).ReadObject(file);
                if (value == null || value.appId != 5275590 || value.schema != 1 || value.mods == null || value.mods.Length == 0 ||
                    value.mods.Distinct().Count() != value.mods.Length || value.mods.Any(id => catalog.Find(id) == null))
                    throw new InvalidDataException("Dirt Town / 5275590");
                return value.mods;
            }
        }
        internal static void Write(string path, IEnumerable<string> selected)
        {
            using (var file = new FileStream(path, FileMode.Create, FileAccess.Write, FileShare.None))
                new DataContractJsonSerializer(typeof(SelectionFile)).WriteObject(file, new SelectionFile { schema = 1, appId = 5275590, mods = selected.ToArray() });
        }
    }

    internal static class Json
    {
        public static T Parse<T>(string input)
        {
            using (var stream = new MemoryStream(Encoding.UTF8.GetBytes(input)))
                return (T)new DataContractJsonSerializer(typeof(T)).ReadObject(stream);
        }
    }

    internal static class Assets
    {
        public static Stream Open(string name) => Assembly.GetExecutingAssembly().GetManifestResourceStream(name)
            ?? throw new InvalidDataException("Embedded resource missing: " + name);
    }

    internal sealed class Options
    {
        public static readonly string[] Sources = { "github", "bundle" };
        public string Language = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "ru" ? "ru" : "en";
        public string Game, Profile, Workshop, State, Source, Bundle;
        public bool Offline, Software, Background;
        public bool? Saves;
        public Options Clone() => (Options)MemberwiseClone();

        public static string Folder(string input)
        {
            if (string.IsNullOrWhiteSpace(input)) return null;
            string v = input.Trim().Trim('"');
            if (v.Length == 0 || v.StartsWith("-", StringComparison.Ordinal) || v.IndexOfAny(Path.GetInvalidPathChars()) >= 0 || v.Any(char.IsControl))
                throw new ArgumentException("Invalid folder: " + input);
            string full = Path.GetFullPath(v);
            if (!Regex.IsMatch(full, @"\A[a-zA-Z]:\\")) throw new ArgumentException("Local drive required: " + input);
            return full.Length == 3 ? full : full.TrimEnd('\\');
        }

        public static Options Parse(string[] args)
        {
            var o = new Options();
            for (int i = 0; i < args.Length; i++)
            {
                var key = args[i].ToLowerInvariant();
                string Next()
                {
                    if (++i == args.Length || string.IsNullOrWhiteSpace(args[i]) || args[i].StartsWith("--", StringComparison.Ordinal))
                        throw new ArgumentException(key);
                    return args[i];
                }
                switch (key)
                {
                    case "--game-dir": o.Game = Folder(Next()); break;
                    case "--workshop-dir": o.Workshop = Folder(Next()); break;
                    case "--profile-dir": o.Profile = Folder(Next()); break;
                    case "--state-dir": o.State = Folder(Next()); break;
                    case "--bundle-dir": o.Bundle = Folder(Next()); break;
                    case "--source": o.Source = Next().ToLowerInvariant(); if (!Sources.Contains(o.Source)) throw new ArgumentException(key); break;
                    case "--lang": o.Language = Next().ToLowerInvariant(); if (o.Language != "ru" && o.Language != "en") throw new ArgumentException(key); break;
                    case "--offline": o.Offline = true; break;
                    case "--software": o.Software = true; break;
                    case "--no-activate": o.Background = true; break;
                    default: throw new ArgumentException(key + " → DirtTownModInstaller.Console.exe --help");
                }
            }
            return o;
        }

        // Bind the operation to the exact paths reviewed in the window. Path or
        // source changes clear the selection and trigger a fresh local inspection.
        public string[] Arguments(string command, Snapshot pinned = null, string value = null,
            bool online = false, bool preview = false, bool restoreSaves = false)
        {
            var a = new List<string> { command };
            if (!string.IsNullOrEmpty(value)) a.Add(value);
            void Add(string flag, string item) { if (!string.IsNullOrWhiteSpace(item)) { a.Add(flag); a.Add(item); } }
            Add("--lang", Language);
            Add("--game-dir", Folder(pinned?.gameDir ?? Game));
            Add("--workshop-dir", Folder(pinned?.workshopDir ?? Workshop));
            Add("--profile-dir", Folder(pinned?.profileDir ?? Profile));
            Add("--state-dir", Folder(pinned?.stateDir ?? State));
            var source = pinned?.source ?? Source;
            if (source != null && !Sources.Contains(source)) throw new ArgumentException("--source");
            Add("--source", source);
            if (source == "bundle" || source == null) Add("--bundle-dir", Folder(pinned?.bundleDir ?? Bundle));
            if (Offline || !online || preview || source != "github") a.Add("--offline");
            else if (command == "--snapshot") a.Add("--online");
            if (command == "--install-set") a.Add("--strict-target");
            if (command == "--install-set" || command == "--uninstall" || command == "--repair-clean" || command == "--rollback")
            {
                if (pinned == null || !Regex.IsMatch(pinned.stateToken ?? "", @"\A[a-f0-9]{64}\z"))
                    throw new InvalidDataException("Missing local state token.");
                Add("--expect-state", pinned.stateToken);
            }
            bool? saves = pinned != null && !pinned.profileValid ? false : (Saves ?? pinned?.backupSaves);
            if (saves.HasValue) a.Add(saves.Value ? "--backup-saves" : "--no-save-backup");
            if (preview) a.Add("--dry-run");
            if (restoreSaves && command == "--rollback") a.Add("--restore-saves");
            return a.ToArray();
        }
    }
}
