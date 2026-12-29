using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;

namespace DirtTown.Installer
{
    // Headless WPF: no Window.Show, desktop capture, mouse or keyboard input.
    // Instantiate production views, invoke WPF automation peers and render the actual visual tree.
    internal static class GlassChecks
    {
        static Dashboard view;
        static string root,game,workshop,profile,state,pack;
        static int passed;
        static readonly Size Normal=new Size(1200,824);
        static Size viewport=Normal;
        static void Require(bool condition,string message)
        {
            if (!condition) throw new Exception(message);
            Console.WriteLine("PASS  "+message);passed++;
        }
        static T Get<T>(string id) where T:FrameworkElement
        {
            var e=Dashboard.Find(view.Root,id) as T;
            if(e==null){var title=(Dashboard.Find(view.Root,"DialogTitle") as TextBlock)?.Text;throw new Exception("Missing "+id+". Current dialog: "+title);}
            return e;
        }
        static void Layout()
        {
            view.Resize(viewport);view.Root.Measure(viewport);view.Root.Arrange(new Rect(viewport));view.Root.UpdateLayout();
        }
        static void CheckAllRows()
        {
            var last=Get<CheckBox>("Pick_g350d_pack");
            var bot=last.TranslatePoint(new Point(0,last.ActualHeight),view.Root);
            var action=Get<Button>("Primary");
            var coords=action.TranslatePoint(new Point(action.ActualWidth,action.ActualHeight),view.Root);
            Require(bot.Y<=viewport.Height && coords.X<=viewport.Width+1 && coords.Y<=viewport.Height+1 && last.ActualHeight>40 && action.ActualWidth>200,"Catalog and action fit "+viewport);
        }
        static string PreviewText(string text)
        {
            if (text==game.Substring(0,3)+"…"+game.Substring(game.Length-30)) return @"D:\Steam\steamapps\common\Dirt Town";
            var paths=Regex.Escape(root.TrimEnd('\\'))+@"([\\/]site)?|[a-z]:[\\/]Users[\\/][^\\/\r\n]+";
            return Regex.Replace(text.Replace(Path.GetFileName(profile),"123456789"),paths,
                m=>m.Groups[1].Success?"D:":@"D:\Demo",RegexOptions.IgnoreCase);
        }
        static void Save(string tag, int scale=1)
        {
            Layout();
            // Redact every rendered view, including settings, report text and the background under a modal.
            // Restore controls immediately; never pass screenshot paths to the engine.
            var bitmap=new RenderTargetBitmap((int)viewport.Width*scale,(int)viewport.Height*scale,96*scale,96*scale,PixelFormats.Pbgra32);
            var restore=new List<Action>();
            var source=Dashboard.Find(view.Root,"ChooseSource") as Button;
            bool enabled=source?.IsEnabled==true;
            try
            {
                foreach(var node in Descendants(view.Root).ToArray())
                {
                    string raw=(node as TextBlock)?.Text??(node as TextBox)?.Text;
                    if (string.IsNullOrEmpty(raw)) continue;
                    var sample=PreviewText(raw);
                    if (raw==sample) continue;
                    if (node is TextBlock label) {restore.Add(()=>label.Text=raw);label.Text=sample;}
                    else if (node is TextBox field) {restore.Add(()=>field.Text=raw);field.Text=sample;}
                }
                if (source!=null) source.IsEnabled=enabled;
                Layout();bitmap.Render(view.Root);
            }
            finally { foreach(var reset in restore) reset(); Layout(); }
            var encoder=new PngBitmapEncoder();encoder.Frames.Add(BitmapFrame.Create(bitmap));
            using(var file=File.Create(Path.Combine(root,"Screens",tag+".png")))encoder.Save(file);
        }
        static async Task Idle()
        {
            var watch=Stopwatch.StartNew();
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);
            while(view.Busy){ if (watch.Elapsed.TotalSeconds>60) throw new TimeoutException("UI action"); await Task.Delay(35); }
            await Dispatcher.Yield(DispatcherPriority.ApplicationIdle);Layout();
        }
        static async Task Tap(string id)
        {
            var control=Get<ButtonBase>(id);
            if(!control.IsEnabled)throw new Exception("Disabled "+id);
            if(control is CheckBox toggle) ((IToggleProvider)new CheckBoxAutomationPeer(toggle).GetPattern(PatternInterface.Toggle)).Toggle();
            else ((IInvokeProvider)new ButtonAutomationPeer((Button)control).GetPattern(PatternInterface.Invoke)).Invoke();
            await Idle();
        }
        static Options Args(string source,string language="ru")=>Options.Parse(new[]{"--game-dir",game,"--workshop-dir",workshop,"--profile-dir",profile,"--state-dir",state,"--source",source,"--bundle-dir",pack,"--lang",language,"--offline"});
        static async Task Start(Options options)
        {
            viewport=Normal;view=new Dashboard(options);Layout();await view.ScanAsync();await Idle();
            if(view.Current==null){Save("failure");throw new Exception("No engine snapshot: "+string.Join(" ",Descendants(view.Root).OfType<TextBlock>().Select(t=>t.Text)));}
            Require(view.Current.mods.Length==5&&view.Current.profileValid&&view.Current.branchOk&&view.Current.gameValid,"Real engine snapshot with 5 synthetic mods and staging5");
        }
        static IEnumerable<FrameworkElement> Descendants(DependencyObject rootNode)
        {
            for(int i=0;i<VisualTreeHelper.GetChildrenCount(rootNode);i++)
            {
                var child=VisualTreeHelper.GetChild(rootNode,i);if(child is FrameworkElement fe)yield return fe;
                foreach(var nested in Descendants(child))yield return nested;
            }
        }
        static bool InGame(string file)=>File.Exists(Path.Combine(game,file));
        static string DialogText()=>string.Join("\n",Descendants(Get<Border>("Dialog")).OfType<TextBlock>().Select(t=>t.Text));
        static async Task Pick(string id)
        {
            await Tap(id);
            if (!view.DialogOpen) return;
            var warnings=view.Current.mods.Where(m=>id=="SelectAll"||id=="Pick_"+m.id).SelectMany(m=>m.warnings).ToArray();
            var text=DialogText();
            Require(warnings.Length>0 && warnings.All(text.Contains),"Selection lists all engine warnings: "+id);
            await Tap("Understood");
        }
        static async Task CheckLegacy(Catalog cat)
        {
            var data=view.Current;
            view=new Dashboard(new Options { Language="ru",Offline=true });
            var g=data.mods.Single(m=>m.id=="g350d_pack");
            g.status="InstalledLocal";g.installed=true;g.current="Installed";g.available="-";
            g.warnings=new[]{"Старая запись без файлов","Дополнительное предупреждение"};
            view.ShowState(data);Layout();
            var row=Get<CheckBox>("Pick_g350d_pack");
            Require(row.IsEnabled && Descendants(row).OfType<TextBlock>().All(t=>t.Text!="Installed"),"A stale record alone does not block or become a version");
            await Tap("Pick_g350d_pack");Require(g.warnings.All(DialogText().Contains),"Both warnings shown when selecting a single mod");await Tap("Understood");
            g.status="UpdateAvailable";g.current="rev. 10";view.ShowState(data);Layout();
            Require(Descendants(Get<CheckBox>("Pick_g350d_pack")).OfType<TextBlock>().Any(t=>t.Text.Contains("rev. 10")),"Offline update shows current revision, not an invented target");
            g.status="ManagedBySteam";g.current="Steam Workshop";g.warnings=Array.Empty<string>();g.legacyPaths=null;view.ShowState(data);Layout();
            var legacy=Get<CheckBox>("Pick_g350d_pack");
            Require(!legacy.IsEnabled && Get<TextBlock>("Count").Text=="0 / 5" && legacy.ToolTip.ToString().Contains(Path.Combine(workshop,"3862313240")),"Workshop files invalidate selection; old snapshots use the Workshop fallback");
            g.duplicate=true;g.legacyPaths=new[]{Path.Combine(workshop,"3862313240"),Path.Combine(profile,"workshop-mods","3862313240")};view.ShowState(data);Layout();
            bool BothCopies(string text)=>text.Contains(Path.Combine(profile,"mods",cat.Find(g.id).native_mod_folder)) && g.legacyPaths.All(text.Contains) && text.Contains("F5") && text.Contains("GitHub");
            await Tap("About_g350d_pack");
            Require(BothCopies(DialogText()) && Dashboard.Find(view.Root,"Remove")==null && Dashboard.Find(view.Root,"ToggleDetail")==null,"Duplicate details explain both paths without offering replacement or removal");
            await Tap("Dismiss");await Tap("SelectAll");
            Require(BothCopies(DialogText()) && Get<TextBlock>("Count").Text=="4 / 5","Select all skips duplicate and explains migration");
            Save("legacy-ru");await Tap("Understood");
            g.duplicate=false;g.legacyPaths=Array.Empty<string>();g.status="ConflictForeign";view.ShowState(data);Layout();
            await Tap("About_g350d_pack");
            Require(DialogText().Contains("53") && DialogText().Contains("вне mods") && Dashboard.Find(view.Root,"Remove")==null && Dashboard.Find(view.Root,"ToggleDetail")==null,"Modified local G 350 d is not replaced or offered for removal");
            await Tap("Dismiss");
        }
        static async Task Run(bool smoke)
        {
            var cat=Catalog.Load();
            Require(cat.Entries.Length==5 && cat.Find("dirt_radio").allow_prerelease && cat.Entries.All(m=>m.ReferenceVersion!="") &&
                cat.Find("g350d_pack").ReferenceVersion.Contains("rev. 11"),"All five reference tags and the G 350 d revision are available");
            var o=Args("github");
            Require(o.Arguments("--snapshot",online:true).Contains("--offline"),"Offline flag cannot be silently lifted");
            var net=o.Clone();net.Offline=false;
            var query=net.Arguments("--snapshot",online:true);
            Require(query.Contains("--online") && query.Contains("github") && query.Contains("--workshop-dir") && query.Contains(workshop),"GitHub version check retains the local legacy scan path");
            net.Source="bundle";
            Require(net.Arguments("--snapshot",online:true).Contains("--offline"),"Local bundle never uses the network");
            bool retired=false;try{Options.Parse(new[]{"--source","workshop"});}catch(ArgumentException){retired=true;}
            Require(retired,"Retired Workshop source rejected");
            var sample=PreviewText(string.Join("\n",new[]{game,profile,workshop,state,pack}));
            Require(!sample.Contains(root) && !sample.Contains(Path.GetFileName(profile)) && sample.Contains(@"D:\Steam"),"Screenshot paths omit the fixture root and account");
            var pinned=new Snapshot { stateToken=new string('a',64) };
            var plan=o.Arguments("--install-set",pinned,"mod_economy");
            Require(!plan.Contains("--force-branch")&&plan.Contains("--expect-state")&&plan.Contains("--strict-target"),"GUI pins the state and has no force switches");
            bool blocked=false;try{Options.Parse(new[]{"--install","all"});}catch(ArgumentException){blocked=true;}
            Require(blocked,"No write action accepted as a Glass launch option");
            var file=Path.Combine(root,"selection.json");
            SelectionFile.Write(file,new[]{"dirt_radio","mod_economy"});
            Require(SelectionFile.Read(file,cat).SequenceEqual(new[]{"dirt_radio","mod_economy"}),"Loadout round trip");
            foreach(var bad in new[]{"mod_installer","../../fake","--allow-foreign","not_known"}){
                SelectionFile.Write(file,new[]{bad});bool denied=false;try{SelectionFile.Read(file,cat);}catch(InvalidDataException){denied=true;}Require(denied,"Invalid selection rejected: "+bad);
            }
            await Start(o);
            // Show the GitHub plan only; do not confirm it or request live metadata.
            var detectedProcesses=view.Current.running;o.Offline=false;
            view.Current.running=Array.Empty<string>();view.ShowState(view.Current);
            Save("catalog-ru");CheckAllRows();
            await Pick("Pick_mod_economy");await Pick("Pick_fast_load");await Pick("Pick_character_skins");
            Require(Get<TextBlock>("Count").Text=="3 / 5","Automation toggles exactly three requested rows");
            Save("selection-ru");Save("selection-2x",2);
            viewport=new Size(1024,680);Save("small-ru");CheckAllRows();
            viewport=new Size(850,560);Save("minimum-ru");CheckAllRows();
            viewport=new Size(1680,960);Save("large-ru");CheckAllRows();
            viewport=new Size(1280,960);Save("tall-ru");CheckAllRows();
            viewport=Normal;Layout();await Tap("About_dirt_radio");Save("details-ru");await Tap("Dismiss");
            await Tap("Settings");Save("settings-ru");
            Require(Get<TextBox>("ProfileInput").Text==view.Current.profileDir && Get<TextBox>("WorkshopInput").Text==view.Current.workshopDir && Get<Button>("ChooseSource").IsEnabled,"Screenshot masking restores editable paths");
            var edit=Get<TextBox>("ProfileInput");var validPath=edit.Text;edit.Text=Path.GetDirectoryName(validPath);await Idle();
            Require(!Get<Button>("ChooseSource").IsEnabled,"Source switch cannot discard a path draft");
            await Tap("ApplySettings");
            Require(view.DialogOpen && edit.Text==Path.GetDirectoryName(validPath),"Reject a parent folder instead of an account");
            await Tap("Dismiss");
            await Tap("Source");Save("source-ru");
            Require(Get<Button>("Use_github").IsEnabled && Get<Button>("Use_bundle").IsEnabled && Dashboard.Find(view.Root,"Use_workshop")==null,"Only GitHub and an existing bundle are offered");
            await Tap("Dismiss");await Tap("Sets");Save("sets-ru");await Tap("Dismiss");
            await Tap("Primary");Save("plan-ru");await Tap("Cancel");
            await Pick("Pick_dirt_radio");await Tap("Primary");
            Require(DialogText().Contains("Preview") && DialogText().Contains("Скачать и установить") && Get<Button>("ConfirmInstall").IsEnabled,"GitHub preview download requires explicit confirmation");
            await Tap("Cancel");await Pick("Pick_dirt_radio");
            Require(!InGame("VERSION.dll")&&!InGame("DirtRadio.exe")&&!Directory.Exists(Path.Combine(state,"backups")),"Cancelling GitHub review leaves game and backups untouched");
            o.Offline=true;
            view.Current.running=new[]{"dirttown.exe"};view.ShowState(view.Current);await Tap("Primary");
            Require(Dashboard.Find(view.Root,"ConfirmInstall")==null && Get<Button>("Understood")!=null,"Running game blocks installation before confirmation");
            await Tap("Understood");view.Current.running=detectedProcesses;
            await Tap("Language");Require(view.Current.language=="en"&&Get<TextBlock>("Count").Text=="3 / 5","Language switch preserves the selection");Save("catalog-en");
            await Tap("Tab1");Save("diagnostics-en");await Tap("Tab2");Save("empty-history-en");
            await CheckLegacy(cat);
            await Start(Args("bundle"));Require(view.Current.source=="bundle"&&view.Current.mods.All(m=>m.inBundle),"Local bundle identified");
            Save("bundle-ru");
            if(smoke)return;
            await Tap("Primary");Require(Get<TextBox>("ReportText").Text.Contains("5 / 5"),"Whole fixture preflight without installation");await Tap("Finish");
            await Pick("SelectAll");Require(Get<TextBlock>("Count").Text=="5 / 5","Select all");await Tap("SelectAll");
            Require(Get<TextBlock>("Count").Text=="0 / 5","Clear selection");
            await Pick("Pick_mod_economy");await Pick("Pick_fast_load");await Tap("Primary");Save("bundle-plan");
            Require(!InGame("VERSION.dll")&&!Directory.Exists(Path.Combine(state,"backups")),"Bundle review is write-free");
            await Tap("Cancel");await Tap("Primary");await Tap("ConfirmInstall");Save("installed-report");
            Require(InGame("VERSION.dll")&&InGame("WinPixEventRuntime.dll")&&!InGame("WINMM.dll")&&!InGame("dxgi.dll"),"Only selected mods installed by GUI");
            Require(view.Current.backups.Length==2&&view.Current.backups.All(b=>b.includesSaves),"Automatic save backups, one per mod");
            await Tap("Finish");Save("installed-ru");
            await Tap("Tab1");await Tap("Verify");Save("integrity");
            Require(Get<TextBox>("ReportText").Text.Contains("3 / 3"),"SHA-256 inspection of all installed fixture files");await Tap("Finish");
            await Tap("Diagnose");Save("diag-report");
            Require(Get<TextBox>("ReportText").Text.Contains("staging5")&&Get<TextBox>("ReportText").Text.Contains("WinPixEventRuntime.dll"),"Full launch diagnostics run through the engine");await Tap("Finish");
            await Tap("Clean");Require(Get<Button>("ConfirmChange")!=null&&InGame("VERSION.dll"),"Cleanup requires confirmation");await Tap("ConfirmChange");await Tap("Finish");
            Require(!InGame("VERSION.dll")&&!InGame("WinPixEventRuntime.dll")&&InGame("mod_shop_prices.local.toml"),"Safe Clean preserves custom files");
            await Tap("Tab2");Save("history-ru");
            var last=view.Current.backups.First();Require(last.modId=="all_dlls","Newest backup first");
            string save=Path.Combine(profile,@"saves\slot1.sav");File.WriteAllText(save,"SAVE CHANGED");
            await Tap("Undo_"+last.id);Save("recovery");await Tap("PreviewUndo");Save("recovery-review");await Tap("ConfirmChange");await Tap("Finish");
            Require(InGame("VERSION.dll")&&InGame("WinPixEventRuntime.dll")&&File.ReadAllText(save)=="SAVE CHANGED","Rollback restores loaders, never saves by default");
            await Tap("Tab0");await Tap("About_fast_load");await Tap("Remove");await Tap("ConfirmChange");await Tap("Finish");
            Require(!InGame("WinPixEventRuntime.dll") && InGame("fast_load_config.toml"),"Uninstall removes loader but not user configuration");
            await Tap("BackupSaves");await Pick("Pick_dirt_radio");await Tap("Primary");await Tap("ConfirmInstall");await Tap("Finish");
            Require(InGame("WINMM.dll")&&InGame("DirtRadio.exe")&&!view.Current.backups.First().includesSaves,"Radio paired; backup preference honored");
            File.WriteAllText(Path.Combine(game,"dxgi.dll"),"third-party");
            File.WriteAllText(Path.Combine(workshop,@"3862313240\mod.toml"),"test");
            await Tap("Rescan");await Tap("SelectAll");
            Require(DialogText().Contains("F5") && DialogText().Contains("GitHub"),"Workshop migration shown for a real legacy fixture");
            await Tap("Understood");Save("blocked");
            Require(!Get<CheckBox>("Pick_character_skins").IsEnabled&&!Get<CheckBox>("Pick_g350d_pack").IsEnabled&&Get<TextBlock>("Count").Text=="3 / 5","Select all excludes foreign loader and legacy Workshop files");
            var manifest=Path.Combine(root,@"site\Steam\steamapps\appmanifest_5275590.acf");File.WriteAllText(manifest,File.ReadAllText(manifest).Replace("staging5","staging4"));
            await Tap("Rescan");await Tap("Primary");Save("wrong-branch");
            Require(!view.Current.branchOk&&Dashboard.Find(view.Root,"ConfirmInstall")==null&&Get<Button>("Understood")!=null,"No confirmation for wrong branch");await Tap("Understood");
            Require(File.ReadAllText(Path.Combine(game,"dxgi.dll"))=="third-party"&&File.ReadAllText(save)=="SAVE CHANGED","Unrelated files unchanged");
        }
        [STAThread] public static int Main(string[] args)
        {
            try
            {
                root=Path.GetFullPath(args[0]);
                if(File.ReadAllText(Path.Combine(root,"installer-test.marker"))!="DTMI-WPF-TEST-1")throw new Exception("Not a test root");
                game=Path.Combine(root,@"site\Steam\steamapps\common\Dirt Town");
                if(File.ReadAllText(Path.Combine(game,"dirttown.exe"))!="FAKE_DIRTTOWN_EXE_BINARY")throw new Exception("Not a test game");
                workshop=Path.Combine(root,@"site\Steam\steamapps\workshop\content\5275590");
                Directory.CreateDirectory(Path.Combine(workshop,"3862313240"));
                profile=Path.Combine(root,@"site\AppData\Dirt Town\900000001");state=Path.Combine(root,@"site\State");pack=Path.Combine(root,"pack");
                Environment.SetEnvironmentVariable("APPDATA",Path.Combine(root,"Roaming"));Environment.SetEnvironmentVariable("LOCALAPPDATA",Path.Combine(root,"Local"));
                Environment.SetEnvironmentVariable("TMP",Path.Combine(root,"Temp"));Environment.SetEnvironmentVariable("TEMP",Path.Combine(root,"Temp"));
                SynchronizationContext.SetSynchronizationContext(new DispatcherSynchronizationContext());
                var task=Run(args.Skip(1).Contains("--screens"));var frame=new DispatcherFrame();
                task.GetAwaiter().OnCompleted(()=>frame.Continue=false);Dispatcher.PushFrame(frame);task.GetAwaiter().GetResult();
                Console.WriteLine("PASS  Total assertions: "+passed);return 0;
            }
            catch (Exception e){ Console.Error.WriteLine(e);return 1; }
        }
    }
}
