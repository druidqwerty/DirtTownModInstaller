using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using Microsoft.Win32;
using Forms = System.Windows.Forms;

namespace DirtTown.Installer
{
    internal sealed partial class Dashboard
    {
        private sealed class DialogOwner : Forms.IWin32Window
        {
            public IntPtr Handle { get; }
            internal DialogOwner(Window window) { Handle=new WindowInteropHelper(window).Handle; }
        }
        private FrameworkElement FolderInput(string label,string path,string id, out TextBox input)
        {
            var edit=Named(new TextBox { Text=path??"",FontSize=14,VerticalContentAlignment=VerticalAlignment.Center,
                Height=41, MaxLength=2000, TextWrapping=TextWrapping.NoWrap },id,label);
            var choose=Tool("Browse_"+id,L("Обзор: ","Browse: ")+label,"folder",()=>{
                try
                {
                    using(var picker=new Forms.FolderBrowserDialog { Description=label,ShowNewFolderButton=false })
                    {
                        if (Directory.Exists(edit.Text)) picker.SelectedPath=edit.Text;
                        if (picker.ShowDialog(new DialogOwner(owner))==Forms.DialogResult.OK) edit.Text=picker.SelectedPath;
                    }
                }
                catch(Exception ex){Problem(ex.Message);}
            },39,21);
            choose.Background=B(Tint);choose.BorderBrush=B(Line);
            input=edit;
            return Marg(V(Marg(Text(label,13,Light,true),1,0,0,6),Cols("* a",edit,Marg(choose,8))),0,0,0,13);
        }
        private void Settings()
        {
            if (Busy) return;
            var fields=V(FolderInput(L("Папка игры · dirttown.exe и data.pack","Game folder · dirttown.exe and data.pack"),Current?.gameDir??options.Game,"GameInput",out var game),
                FolderInput(L("Профиль · папка с saves и player","Profile · folder containing saves and player"),Current?.profileDir??options.Profile,"ProfileInput",out var profile),
                FolderInput(L("Workshop · content\\5275590 · только поиск старых копий","Workshop · content\\5275590 · legacy detection only"),Current?.workshopDir??options.Workshop,"WorkshopInput",out var workshop));
            var source=Btn("ChooseSource",L("Источник установки","Installation source"),"cloud",Sources,"soft",38,Light,13);
            // Editing folders and changing source are separate transactions. Do not
            // discard a draft when the source chooser replaces this dialog.
            TextChangedEventHandler changed=(_,__)=>{
                source.IsEnabled=game.Text==(Current?.gameDir??options.Game??"") && profile.Text==(Current?.profileDir??options.Profile??"") && workshop.Text==(Current?.workshopDir??options.Workshop??"");
                source.ToolTip=source.IsEnabled?null:L("Сначала нажмите «Применить», чтобы не потерять введённые пути.","Click Apply first to keep your folder edits.");
                ToolTipService.SetShowOnDisabled(source,true);
            };
            game.TextChanged+=changed;profile.TextChanged+=changed;workshop.TextChanged+=changed;
            var auto=Btn("Detect",L("Автопоиск","Detect paths"),"refresh",()=>{game.Clear();profile.Clear();workshop.Clear();},"soft",38,Light,13);
            fields.Children.Add(Cols("* 12 *",auto,null,source));
            fields.Children.Add(Marg(Message(L("Пустые поля заполняются автоматически. Изменения действуют до закрытия окна. Смена папок сбросит выбор модов.",
                "Empty fields use automatic detection. Changes apply to this window only. Changing folders clears selected mods.")),0,16));
            var error=Text("",13,Red,false,true);fields.Children.Add(Marg(error,0,7));
            var apply=Btn("ApplySettings",L("Применить","Apply"),"check",()=>{
                try
                {
                    var next=options.Clone(); next.Game=Options.Folder(game.Text);next.Profile=Options.Folder(profile.Text);next.Workshop=Options.Folder(workshop.Text);
                    if (next.Game!=null && (!File.Exists(Path.Combine(next.Game,"dirttown.exe")) || !File.Exists(Path.Combine(next.Game,"data.pack"))))
                        throw new IOException(L("В папке игры должны быть dirttown.exe и data.pack.","The game folder must contain dirttown.exe and data.pack."));
                    if (next.Profile!=null && (!System.Text.RegularExpressions.Regex.IsMatch(Path.GetFileName(next.Profile),@"\A[0-9]{1,20}\z") ||
                        !(Directory.Exists(Path.Combine(next.Profile,"saves")) || Directory.Exists(Path.Combine(next.Profile,"player")) || File.Exists(Path.Combine(next.Profile,"settings.machine.toml")))))
                        throw new IOException(L("Выберите числовую папку профиля внутри Dirt Town с saves, player или settings.machine.toml.","Choose the numeric profile folder inside Dirt Town with saves, player or settings.machine.toml."));
                    ApplyOptions(next);
                } catch (Exception ex) {error.Text=ex.Message;}
            },"main",43);
            Modal(L("Папки и источники","Folders and sources"),fields,ConfirmBar(apply),"gear",655,true,"GameInput");
        }
        private void ApplyOptions(Options next)
        {
            Dismiss();options=next;selected.Clear();tab=0;
            // A cancelled or failed rescan must not leave the previous target armed.
            Current=null;lastError=null;lastTime=null;onlineChecked=false;Draw();
            _=ScanAsync();
        }
        private void Sources()
        {
            var stack=V();
            string active=Current?.source??options.Source;
            void Offer(string key,string name,string detail,string icon,Action use)
            {
                var content=Cols("a * a",Marg(Icon(icon,22,key==active?Sun:Light),0,0,14),
                    Center(V(Text(name,15,Snow,true),Marg(Text(detail,13.5,Muted,false,true),0,4))),Marg(Icon(key==active?"check":"chev",18,key==active?Sun:Light),12));
                var b=Prepare(new Button(),"Use_"+key,name,content,use,"soft",0);
                b.Padding=new Thickness(16,14,16,14);b.HorizontalContentAlignment=HorizontalAlignment.Stretch;
                if (key==active) { b.BorderBrush=B("#81FFB654");b.Background=B("#14FFBD68"); }
                stack.Children.Add(Marg(b,0,0,0,11));
            }
            void Choose(string source)
            {
                var next=options.Clone();next.Source=source;next.Bundle=null;ApplyOptions(next);
            }
            Offer("github","GitHub Releases",options.Offline?L("Сеть отключена параметром --offline. Только локальные статусы.","Network disabled by --offline. Local status only."):
                L("Проверка запрашивает только версии на GitHub. Моды скачиваются после подтверждения плана.","Checks query GitHub for release versions only. Mods download after you confirm the plan."),"cloud",()=>Choose("github"));
            Offer("bundle",L("Локальный архив","Local bundle"),L("Старый набор снят с публикации. Если он у вас есть, выберите распакованную папку с PACK_MANIFEST.json. Без сети.","The old bundle is no longer distributed. If you already have it, select the extracted folder with PACK_MANIFEST.json. Works offline."),"pack",BundleDialog);
            stack.Children.Add(Marg(Text(L("Выбор источника обновит статус и снимет отметки с модов.","Switching source rescans local files and clears the selection."),13,Muted,false,true),0,4));
            Modal(L("Источник установки","Installation source"),stack,null,"switch",600);
        }
        private void BundleDialog()
        {
            string guess=options.Bundle??Current?.bundleDir;
            var field=FolderInput(L("Папка распакованного архива","Extracted bundle folder"),guess,"BundleInput",out var edit);
            var error=Text("",13,Red,false,true);
            var apply=Btn("ApplyBundle",L("Проверить","Check folder"),"shield",()=>{
                try
                {
                    var dir=Options.Folder(edit.Text);
                    if(dir==null||!File.Exists(Path.Combine(dir,"PACK_MANIFEST.json"))||!File.Exists(Path.Combine(dir,"SHA256SUMS.txt")))
                        throw new InvalidDataException(L("Не найдены PACK_MANIFEST.json и SHA256SUMS.txt. Выберите корневую папку распакованного архива.","Missing PACK_MANIFEST.json or SHA256SUMS.txt. Select the root of the extracted bundle."));
                    var next=options.Clone();next.Bundle=dir;next.Source="bundle";ApplyOptions(next);
                } catch(Exception ex){error.Text=ex.Message;}
            },"main",42);
            Modal(L("Локальный архив","Local bundle"),V(field,Message(L("Используйте только доверенные архивы. Контрольные суммы проверяют целостность, а не происхождение.","Only use trusted bundles. Checksums verify integrity, not publisher identity."),"shield"),Marg(error,0,8)),
                Cols("* 12 *",Btn("BackSources",L("Назад","Back"),null,Sources,"soft",42),null,apply),"pack",610,true,"BundleInput");
        }
        private void Loadouts()
        {
            var updates=Current.mods.Where(x=>x.Update && Blocked(x)==null).ToArray();
            var installed=Current.mods.Where(x=>x.installed && Blocked(x)==null).ToArray();
            void Choose(ModState[] items) {selected.Clear();selected.UnionWith(items.Select(x=>x.id));Dismiss();SyncSelection();SelectionWarnings(items);}
            var fromInstalled=Btn("PickInstalled",L("Установленные","Installed")+"  ·  "+installed.Length,"check",()=>Choose(installed),"soft",43);
            var fromUpdates=Btn("PickUpdates",L("Обновления","Updates")+"  ·  "+updates.Length,"refresh",()=>Choose(updates),"soft",43);
            fromInstalled.IsEnabled=installed.Length>0;fromUpdates.IsEnabled=updates.Length>0;
            var export=Btn("ExportSet",L("Сохранить выбор","Save selection"),"download",ExportSet,"main",44);
            export.IsEnabled=selected.Count>0;
            var import=Btn("ImportSet",L("Открыть набор","Load selection"),"upload",ImportSet,"soft",44);
            var help=Message(L("В наборе только идентификаторы модов. Можно передать файл другу. Открытие набора меняет отметки, а не файлы игры.","A loadout contains mod IDs only and can be shared. Loading changes your selection, not game files."),"layers");
            var picksPanel=Cols("* 12 *",fromInstalled,null,fromUpdates);
            var controls=V(picksPanel,Marg(help,0,15));
            if (CanContact) controls.Children.Add(Marg(Btn("OnlineScan",L("Проверить обновления на GitHub","Check GitHub for updates"),"cloud",()=>_=ScanAsync(true),"plain",36,Light),0,10));
            Modal(L("Наборы модов","Mod loadouts"),controls,Cols("* 12 *",import,null,export),"layers",580);
        }
        private void ExportSet()
        {
            if(selected.Count==0||Current==null) return;
            var save=new SaveFileDialog { FileName="DirtTown.mods.json",Filter="Dirt Town (*.json)|*.json",DefaultExt=".json",OverwritePrompt=true };
            try
            {
                if(save.ShowDialog(owner)!=true) return;
                if(!string.Equals(Path.GetExtension(save.FileName),".json",StringComparison.OrdinalIgnoreCase))throw new InvalidDataException(".json");
                SelectionFile.Write(save.FileName,Chosen().Select(m=>m.id));
                Dismiss();
            }catch(Exception ex){Problem(ex.Message);}
        }
        private void ImportSet()
        {
            if (Current==null) return;
            var pick=new OpenFileDialog { Filter="Dirt Town (*.json)|*.json",CheckFileExists=true,Multiselect=false };
            try
            {
                if(pick.ShowDialog(owner)!=true) return;
                var ids=SelectionFile.Read(pick.FileName,catalog);
                var requested=Current.mods.Where(m=>ids.Contains(m.id)).ToArray();
                selected.Clear();selected.UnionWith(requested.Where(m=>Blocked(m)==null).Select(m=>m.id));
                Dismiss();tab=0;Draw();SelectionWarnings(requested);
            }catch(Exception ex){Problem(L("Не удалось прочитать набор. Выбор не изменён.\n","Could not read this loadout. Selection unchanged.\n")+ex.Message);}
        }
    }
}
