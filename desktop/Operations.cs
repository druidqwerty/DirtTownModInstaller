using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using Path = System.IO.Path;
using Microsoft.Win32;

namespace DirtTown.Installer
{
    internal sealed partial class Dashboard
    {
        private TextBlock busyNote;
        private void BeginWork(string title, string text, bool cancellable, bool modifies=false)
        {
            Busy=true; writing=modifies;
            inspection=cancellable?new CancellationTokenSource():null;
            busyNote=Named(Text(text,14,Light,false,true),"ProgressNote");
            var shine=new LinearGradientBrush();
            shine.StartPoint=new Point(0,0);shine.EndPoint=new Point(1,0);
            shine.GradientStops.Add(new GradientStop(B("#453B35").Color,0));
            shine.GradientStops.Add(new GradientStop(B(Sun).Color,.5));
            shine.GradientStops.Add(new GradientStop(B("#453B35").Color,1));
            var transform=new TranslateTransform();shine.RelativeTransform=transform;
            if (SystemParameters.ClientAreaAnimation) transform.BeginAnimation(TranslateTransform.XProperty,
                new DoubleAnimation(-.82,.82,TimeSpan.FromSeconds(1.35)){RepeatBehavior=RepeatBehavior.Forever,AutoReverse=true});
            var strip = new Border { Height=4,Background=shine,CornerRadius=new CornerRadius(2) };
            var cancel=cancellable?Btn("StopScan",L("Отменить проверку","Cancel scan"),null,()=>inspection?.Cancel(),"soft",40):null;
            Modal(title,V(strip,Marg(busyNote,0,15)),cancel,modifies?"pack":"refresh",500,false,cancellable?"StopScan":null);
        }
        private void FinishWork()
        {
            inspection?.Dispose();inspection=null;writing=false;Busy=false;busyNote=null;
            Dismiss();
        }
        private void NoteLog(string title, string body)
        {
            lastTitle=title;lastLog=body;
            footer.Child=Footer();
        }
        internal void ShowState(Snapshot result, bool online=false)
        {
            if (Current!=null && (Current.source!=result.source || Current.gameDir!=result.gameDir ||
                Current.profileDir!=result.profileDir || Current.workshopDir!=result.workshopDir || Current.bundleDir!=result.bundleDir)) selected.Clear();
            Current=result;
            lastError=null;
            lastTime=DateTime.Now.ToString("HH:mm",CultureInfo.InvariantCulture);
            onlineChecked=online;
            selected.RemoveWhere(id=> !Current.mods.Any(m=>m.id==id && Blocked(m)==null));
            Draw();
        }
        internal async Task ScanAsync(bool online=false)
        {
            if (Busy) return;
            online=online && CanContact;
            var label=online?L("Проверка обновлений","Checking for updates"):L("Проверка файлов","Scanning files");
            BeginWork(label,online?L("Запрашиваю версии на GitHub. Сами моды не скачиваются.","Checking release versions on GitHub. No mods are being downloaded."):
                L("Проверяю папки, ветку Steam и резервные копии. Без сети.","Checking paths, Steam branch and backups offline."),true);
            Snapshot next=null;
            string error=null;
            try
            {
                var args=options.Arguments("--snapshot",online?Current:null,online:online);
                var reply=await Engine.QueryAsync(args,inspection.Token);
                if (!reply.Success) throw new InvalidOperationException(reply.Text);
                next=Snapshot.Read(reply.Text,catalog);
            }
            catch(OperationCanceledException) { if(Current==null) error=L("Проверка отменена.","Scan cancelled."); }
            catch(Exception ex) { error=ex.GetBaseException().Message; }
            finally { FinishWork(); }
            if (error!=null)
            {
                if (!online) { lastError=error;Current=null;selected.Clear();lastTime=null;Draw(); }
                NoteLog(label,error);Problem(error);return;
            }
            if (next==null) return;
            ShowState(next,online);
            if (online)
            {
                var known=next.mods.Count(m=>m.available!=null&&m.available.StartsWith("GH ",StringComparison.Ordinal));
                var updates=next.mods.Where(m=>m.Update&&Blocked(m)==null).ToArray();
                var title=known==0?L("Нет данных от GitHub","No GitHub data"):L("Версии модов","Mod versions");
                var body=V(Text(L("Получено версий: ","Versions retrieved: ")+known+" / "+next.mods.Length+L(". Доступно обновлений: ",". Updates available: ")+updates.Length+".",15,Light,true,true));
                foreach(var m in next.mods)
                {
                    var ver=m.HasVersion&&m.available.StartsWith("GH ",StringComparison.Ordinal)?VersionText(m.available):L("Не удалось проверить","Could not verify");
                    body.Children.Add(Marg(Cols("* *",Text(ModTitle(m.id),14,Snow,true),Text(ver,14,m.Update?Sun:Light,false,true)),0,13));
                }
                if(known!=next.mods.Length)body.Children.Add(Marg(Message(L("Не все версии доступны. Проверьте сеть или лимит GitHub и повторите позже.","Some versions are unavailable. Check your connection or GitHub rate limit and retry later."),"alert",Sun),0,16));
                var pick=updates.Length==0?null:Btn("ChooseUpdates",L("Выбрать обновления","Select updates"),"check",()=>{
                    selected.Clear(); selected.UnionWith(updates.Select(x=>x.id)); tab=0;Dismiss();Draw();SelectionWarnings(updates);},"main",42);
                Modal(title,body,Cols("* 10 *",Btn("Back",L("Закрыть","Close"),null,Dismiss,"soft",42),null,pick),"cloud",590);
            }
        }

        private async Task<Engine.Reply> InspectAction(string title, string[] args, bool canCancel=false)
        {
            if (Busy) return null;
            BeginWork(title,L("Проверяю без изменений в игре и профиле…","Checking without changing the game or profile…"),canCancel);
            Engine.Reply result=null;
            string problem=null;
            try { result=await Engine.QueryAsync(args,inspection?.Token??CancellationToken.None); }
            catch (OperationCanceledException) { }
            catch (Exception ex) { problem=ex.GetBaseException().Message; }
            finally { FinishWork(); }
            if (result!=null) NoteLog(title,result.Text);
            if (problem!=null || result?.Success==false)
            {
                Report(L("Проверка не пройдена","Check failed"),problem??result.Text,true);return null;
            }
            return result;
        }
        private static string JoinIds(IEnumerable<ModState> mods) => string.Join(",",mods.Select(m=>m.id));
        private async Task CheckBundle()
        {
            var items=Current.mods.Where(x=>x.inBundle && Blocked(x)==null).ToArray();
            if (items.Length==0) {Problem(L("В архиве нет доступных модов для проверки.","No applicable mods in this bundle.")); return;}
            var result=await InspectAction(L("Проверка архива","Bundle check"),options.Arguments("--install-set",Current,JoinIds(items),preview:true));
            if (result!=null)
            {
                var skipped=Current.mods.Where(m=>!items.Contains(m)).Select(m=>ModTitle(m.id)).ToArray();
                var text=L("Проверены файлы для установки: ","Checked installation payloads: ")+items.Length+" / "+Current.mods.Length+".\n";
                if (skipped.Length>0) text+=L("Пропущены из-за конфликта или отсутствия в архиве: ","Skipped due to a conflict or missing bundle files: ")+string.Join(", ",skipped)+".\n";
                Report(L("Проверка без установки","Dry run complete"),text+"\n"+result.Text);
            }
        }
        private async Task ReviewInstall()
        {
            if (Busy || Current==null) return;
            var items=Chosen();
            if(items.Length==0) return;
            var problem=Readiness(items);
            if (problem!=null) { Problem(problem);return; }
            var input=Current;
            var ids=JoinIds(items);
            var execute=options.Arguments("--install-set",input,ids,online:IsGithub);
            bool checkedLocal=!IsGithub;
            if (checkedLocal && await InspectAction(L("Проверка выбранных файлов","Checking selected files"),
                    options.Arguments("--install-set",input,ids,preview:true))==null) return;
            var body=V();
            foreach(var m in items)
            {
                string note=m.Update?L("Обновить","Update"):m.installed?L("Переустановить","Reinstall"):L("Установить","Install");
                var label=ModTitle(m.id)+(catalog.Find(m.id).allow_prerelease?"  ·  Preview":"");
                var tag=VersionText(m.available);
                if (tag=="" && m.Update && IsGithub) tag=L("Версия уточнится при загрузке","Version checked at download");
                body.Children.Add(Marg(Cols("a * a",Marg(Cover(m.id,36),0,0,12),Center(V(Text(label,15,Snow,true),
                    string.IsNullOrEmpty(tag)?null:Text(tag,12,Muted))),Text(note,13,m.installed?Sun:Mint,true)),0,0,0,10));
                foreach(var warning in m.warnings) body.Children.Add(Marg(Text(warning,13,Sun,false,true),0,0,0,9));
            }
            body.Children.Add(Marg(Rule(),0,5,0,10));
            body.Children.Add(Text(SourceLabel+(input.source=="bundle"?"  ·  "+input.packVersion:""),14,Snow,true,true));
            if (items.Any(x=>!catalog.Find(x.id).Native)) body.Children.Add(Marg(Text(input.gameDir,13,Light,false,true),0,6));
            if (items.Any(x=>catalog.Find(x.id).Native)) body.Children.Add(Marg(Text(input.profileDir+@"\mods",13,Light,false,true),0,6));
            if (SaveEnabled && input.profileValid)
                body.Children.Add(Marg(Text(L("Профиль: ","Profile: ")+input.profileDir+L("  ·  Файлов для копирования: ","  ·  Save files found: ")+input.saveFiles,13,Light,false,true),0,6));
            string safety=checkedLocal?L("Предварительная проверка пройдена. Перед копированием файлы проверятся снова.","Preflight passed. Files will be checked again before copying."):
                L("После подтверждения будут скачаны последние версии с GitHub и проверены контрольные суммы. Версии могут измениться до загрузки.","After confirmation, the latest GitHub releases will be downloaded and checksums verified. Versions may change before download.");
            if(items.Any(x=>catalog.Find(x.id).allow_prerelease)) safety+=" "+L("Радио — предварительная версия.","Radio is a preview build.");
            safety+="\n"+(SaveEnabled&&input.profileValid&&input.saveFiles>0?L("Для каждого мода создадим отдельную копию с сохранениями.","Each mod gets a separate backup including saves."):
                L("Для каждого мода создадим отдельную копию без сохранений.","Each mod gets a separate backup without saves."));
            if (items.Length>1) safety+=" "+L("При сбое предыдущие моды могут остаться установленными.","Earlier mods may stay installed if a later item fails.");
            body.Children.Add(Marg(Message(safety,"shield",Light),0,15));
            var confirmLabel=IsGithub?L("Скачать и установить","Download and install"):L("Установить","Install");
            var apply=Btn("ConfirmInstall",confirmLabel+"  ·  "+items.Length,"download",()=>_=WriteAction(execute,L("Установка модов","Installing mods")),"main",46);
            Modal(L("План установки","Review installation"),body,ConfirmBar(apply),"pack",610);
        }
        private Grid ConfirmBar(Button confirm) => Cols("* 12 *",Btn("Cancel",L("Отмена","Cancel"),null,Dismiss,"soft",confirm.Height),null,confirm);
        private async Task PreviewMaintenance(string command, string target=null, bool saves=false)
        {
            if (Busy || Current==null) return;
            if (Running) {Problem(L("Закройте игру и радио перед изменениями.","Close the game and radio before making changes."));return;}
            bool undo=command=="--rollback",clean=command=="--repair-clean";
            string title=undo?L("Проверка отката","Review rollback"):clean?L("Очистка загрузчиков","Loader cleanup"):L("Удаление мода","Uninstall mod");
            var execute=options.Arguments(command,Current,target,restoreSaves:saves);
            var result=await InspectAction(title,options.Arguments(command,Current,target,preview:true,restoreSaves:saves));
            if (result==null) return;
            if(result.Text.IndexOf("[DRY-RUN]",StringComparison.OrdinalIgnoreCase)<0)
            {
                Report(L("Нет изменений","No changes"),result.Text);return;
            }
            var details=V(Text(result.Text.Replace("[DRY-RUN] ",""),15,Snow,true,true));
            if (!undo && !clean)
            {
                var entry=catalog.Find(target);
                details.Children.Insert(0,Marg(Text(ModTitle(target),17,Sun,true),0,0,0,10));
                details.Children.Add(Marg(Text(entry.Native?System.IO.Path.Combine(Current.profileDir,"mods",entry.native_mod_folder):Current.gameDir,13,Light,false,true),0,8));
                if (entry.Native || entry.directories.Length>0)
                    details.Children.Add(Marg(Text(L("Если мод был установлен вручную, скопируйте свои файлы из его папки перед удалением.","For manual installs, copy personal files out of the mod folder before uninstalling."),13,Sun,false,true),0,9));
            }
            if (clean) details.Children.Add(Marg(Text(Current.gameDir,13,Light,false,true),0,8));
            string note=undo?(saves?L("Будут заменены и текущие сохранения. Это действие нельзя отменить автоматически.","Current saves will also be overwritten. This cannot be undone automatically."):
                L("Сохранения не затрагиваются. Новые файлы выбранной операции будут удалены.","Saves remain untouched. New files from this operation will be removed.")):
                clean?L("Будет создана копия распознанных загрузчиков. Сторонние файлы останутся на месте.","Recognized loaders will be backed up. Unrelated loaders will stay in place."):
                L("Перед удалением будет создана резервная копия. Личные настройки сохранятся.","A backup will be made first. Personal settings will be kept.");
            details.Children.Add(Marg(Message(note,"alert",saves?Red:Sun),0,16));
            string label=undo?(saves?L("Откатить с сейвами","Restore with saves"):L("Откатить","Roll back")):clean?L("Очистить","Clean up"):L("Удалить","Uninstall");
            var confirm=Btn("ConfirmChange",label,undo?"history":"trash",()=>_=WriteAction(execute,label),"danger",45);
            Modal(title,details,ConfirmBar(confirm),undo?"history":"alert",595);
        }
        private async Task WriteAction(string[] args,string title)
        {
            if (Busy) return;
            BeginWork(title,L("Не закрывайте установщик до завершения проверки файлов.","Keep the installer open until verification finishes."),false,true);
            Engine.Reply result=null;
            string error=null,scanError=null;
            var note=busyNote;
            var progress=new Progress<string>(line=> { if(busyNote==note) note.Text=line; });
            try { result=await Engine.QueryAsync(args,CancellationToken.None,progress); }
            catch(Exception ex) { error=ex.GetBaseException().Message; }
            try
            {
                selected.Clear();
                note.Text=L("Обновляю локальный статус…","Refreshing local state…");
                var response=await Engine.QueryAsync(options.Arguments("--snapshot",Current),CancellationToken.None);
                if (!response.Success) throw new InvalidDataException(response.Text);
                ShowState(Snapshot.Read(response.Text,catalog));
            }
            catch(Exception ex) { lastError=scanError=ex.GetBaseException().Message;Current=null;lastTime=null;Draw(); }
            finally { FinishWork(); }
            bool failed=result?.Success!=true || scanError!=null;
            var output=error??result?.Text??L("Нет ответа ядра.","No engine response.");
            if (scanError!=null) output+="\n\n"+L("Статус после операции неизвестен: ","Post-operation status is unknown: ")+scanError;
            if (failed) output+="\n\n"+L("Проверьте состояние файлов и список копий перед повтором.","Check local files and the backup list before retrying.");
            Report(failed?L("Проверьте результат","Review the result"):L("Операция завершена","Operation complete"),output,failed);
        }
        private void Report(string title,string body,bool error=false)
        {
            NoteLog(title,body);
            var output=Named(new TextBox { Text=body, FontFamily=new FontFamily("Consolas"),IsReadOnly=true,TextWrapping=TextWrapping.Wrap, FontSize=13.5,
                VerticalScrollBarVisibility=ScrollBarVisibility.Auto, HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled, MaxHeight=Math.Max(280,effectiveHeight-340), MinHeight=115,
                Background=B("#65030A12"),Foreground=B(error?Red:Light),Padding=new Thickness(15,12,15,12) },"ReportText",title);
            var save=Btn("ExportReport",L("Сохранить отчёт","Save report"),"download",()=>{
                var dialog=new SaveFileDialog { FileName="DirtTown-report-"+DateTime.Now.ToString("yyyyMMdd-HHmmss",CultureInfo.InvariantCulture)+".txt", DefaultExt=".txt",Filter=L("Текст|*.txt","Text|*.txt"),OverwritePrompt=true };
                try
                {
                    if(dialog.ShowDialog(owner)!=true) return;
                    if(!string.Equals(Path.GetExtension(dialog.FileName),".txt",StringComparison.OrdinalIgnoreCase))throw new IOException(L("Нужен файл .txt","Choose a .txt file"));
                    File.WriteAllText(dialog.FileName,body,new System.Text.UTF8Encoding(true));
                } catch(Exception ex){Problem(ex.Message);}
            },"soft",43);
            Modal(title,V(output,Marg(Text(L("В отчёте могут быть локальные пути. Проверьте его перед отправкой.","Reports may contain local paths. Review before sharing."),12,Muted,false,true),0,10)),
                Cols("* 12 *",save,null,Btn("Finish",L("Готово","Done"),"check",Dismiss,"main",43)),error?"alert":"list",710);
        }
        private async Task FullReport()
        {
            var title=L("Диагностика запуска","Launch diagnostics");
            var result=await InspectAction(title,options.Arguments("--diagnose",Current),true);
            if(result!=null)Report(title,result.Text);
        }

        private async Task VerifyFiles()
        {
            if (Current==null || Busy) return;
            var title=L("Целостность файлов","File integrity");
            BeginWork(title,L("Сверяю SHA-256 с записями установки. Ничего не заменяю.","Comparing SHA-256 with local install records. No files will change."),true);
            Engine.Reply result=null;
            string error=null;
            try { result=await Engine.QueryAsync(options.Arguments("--verify-files",Current),inspection.Token); }
            catch (OperationCanceledException) { }
            catch (Exception ex) { error=ex.GetBaseException().Message; }
            finally { FinishWork(); }
            if (error!=null) {Problem(error); return;}
            if (result==null) return;
            if (result.ExitCode==3) title=L("Нет записей установки","No installation records");
            else if (!result.Success) title=L("Есть расхождения","Check results");
            Report(title,result.Text,result.ExitCode!=0 && result.ExitCode!=3);
        }
        private UIElement Diagnostics()
        {
            var checks=V();
            void Check(string id,string icon,string name,string desc,bool good)
            {
                var badge=Capsule(Icon(good?"check":"alert",16,good?Mint:Sun,2.1),good?"#1270E5BA":"#1BFFBC60",31,Clear,7);
                var content=Cols("a * a",Marg(Icon(icon,22,good?Light:Sun),0,0,15),Center(V(Text(name,15.5,Snow,true),Marg(Text(desc,13.5,Muted,false,true),0,3))),Marg(badge,12));
                checks.Children.Add(Named(Marg(content,1,13,1,13),id,name+": "+desc));
                checks.Children.Add(Rule());
            }
            Check("GameCheck","folder",L("Файлы игры","Game files"),GameReady?Current.gameDir:L("Нужна папка с dirttown.exe и data.pack.","Locate dirttown.exe and data.pack."),GameReady);
            Check("BranchCheck","branch",L("Ветка Steam","Steam branch"),HasBranch?"staging5  ·  "+Current.buildId:BranchHint(),HasBranch);
            Check("ProcessCheck","power",L("Игра и радио","Game and radio"),Running?string.Join(", ",Current.running):L("Нет запущенных процессов","No running processes"),!Running);
            var issues=Current.mods.Where(m=>m.Conflict||m.broken||m.duplicate||m.LegacyWorkshop||m.warnings.Length>0).ToArray();
            Check("ConflictCheck","shield",L("Предупреждения каталога","Catalog warnings"),issues.Length==0?L("Нет известных конфликтов. Запустите полную диагностику для проверки DLL.","No known conflicts. Run diagnostics to inspect the loaders."):
                string.Join("\n",issues.Select(m=>ModTitle(m.id)+": "+Warnings(m))),issues.Length==0);
            Check("ProfileCheck","backup",L("Профиль игрока","Player profile"),Current.profileValid?Current.profileDir:L("Профиль не найден. Запустите игру хотя бы один раз.","Profile missing. Launch the game at least once."),Current.profileValid);
            var top=Cols("* a",Text(L("Проверка системы","System checks"),21,Snow,true),Btn("CheckAgain",L("Обновить","Refresh"),"refresh",()=>_=ScanAsync(),"soft",34,Light,13));
            var left=Panel(Marg(Rows("63 1 *",top,Rule(),Scroll(checks)),23,0,23,13));
            var actions=V(Text(L("Инструменты","Tools"),21,Snow,true),Marg(Text(L("Проверить загрузчики, комплектность радио, гардероб, .NET и WebView2. Без записи файлов.","Inspect the loaders, radio pair, wardrobe, .NET and WebView2 without changing files."),14,Light,false,true),0,14,0,14),
                Btn("Diagnose",L("Полная диагностика","Full diagnostics"),"pulse",()=>_=FullReport(),"main",45),
                Marg(Btn("Verify",L("Сверить файлы по SHA-256","Verify installed files"),"shield",()=>_=VerifyFiles(),"soft",42),0,9),Marg(Rule(),0,15,0,14),
                Text(L("Игра не запускается?","Game won’t start?"),16,Snow,true),Marg(Text(L("Можно убрать распознанные загрузчики с резервным копированием. Сначала покажем список.","Remove recognized loaders after making a backup. You will see the list first."),14,Light,false,true),0,8,0,14),
                Btn("Clean",L("Проверить очистку","Review cleanup"),"shield",()=>_=PreviewMaintenance("--repair-clean"),"soft",42),
                Marg(Btn("DiagnosticPaths",L("Настроить пути","Configure folders"),"folder",Settings,"plain",38),0,10));
            return Pair(left,Panel(Scroll(actions),22));
        }
        private static bool UsableBackup(Snapshot state, Backup b)
        {
            // Do not interpret paths in backup IDs or let a folder in the process
            // working directory shadow the selected installer record.
            if(b==null || !b.ValidId) return false;
            var dir=new DirectoryInfo(Path.Combine(state.stateDir,"backups",b.id));
            return dir.Exists && (dir.Attributes&FileAttributes.ReparsePoint)==0 && (dir.Parent.Attributes&FileAttributes.ReparsePoint)==0;
        }
        private FrameworkElement Backups()
        {
            var list=V();
            var count=Current.backups.Length;
            if(count==0) list.Children.Add(Marg(Message(L("Резервных копий пока нет. Они появятся после установки, удаления мода или очистки загрузчиков.","No backups yet. They appear after installation, removal or loader cleanup."),"history"),0,18));
            foreach (var b in Current.backups)
            {
                string action=b.action switch { "install"=>L("Установка","Install"),"update"=>L("Обновление","Update"),"uninstall"=>L("Удаление","Removal"),"repair_clean"=>L("Очистка","Cleanup"),_=>b.action };
                var stamp=b.timestamp+"   ·   "+action+(b.includesSaves?L("   ·   с сохранениями","   ·   with saves"):"");
                var review=Btn("Undo_"+b.id,L("Откатить","Roll back"),"history",()=>BackupDetails(b),"soft",36,Light,13);
                review.IsEnabled=UsableBackup(Current,b);
                var row=Cols("a * a",Marg(Icon("backup",20,Muted),0,0,13),Center(V(Text(ModTitle(b.modId),15.5,Snow,true),Marg(Text(stamp,13,Muted,false,true),0,4))),Marg(review,10));
                list.Children.Add(Marg(row,0,14,3,14));list.Children.Add(Rule());
            }
            var heading=Cols("* a",Text(L("Резервные копии","Backups")+"  ·  "+count,21,Snow,true),Btn("ReloadHistory",L("Обновить","Refresh"),"refresh",()=>_=ScanAsync(),"soft",34,Light,13));
            var left=Panel(Marg(Rows("63 1 *",heading,Rule(),Scroll(list)),23,0,23,13));
            var help=V(Text(L("Восстановление","Recovery"),21,Snow,true),Marg(Text(L("Откатывайте изменения по одному, начиная с самого свежего. Для каждой копии нужны исходные папки игры и профиля.","Roll back one change at a time, newest first. Each backup requires the original game and profile folders."),14,Light,false,true),0,16,0,16),
                Message(L("Сейвы не заменяются без отдельного подтверждения.","Saves are not replaced without a separate confirmation."),"shield",Mint),Marg(Rule(),0,18,0,16),
                Text(L("Папка копий","Backup folder"),13,Muted,true),Marg(Text(Path.Combine(Current.stateDir,"backups"),13,Light,false,true),0,6),
                Marg(Btn("RecoveryPaths",L("Настроить пути","Change folders"),"folder",Settings,"soft",42),0,18));
            return Pair(left,Panel(Scroll(help),22));
        }
        private void BackupDetails(Backup b)
        {
            if(!UsableBackup(Current,b)){ Problem(L("Папка копии недоступна.","Backup folder unavailable."));return; }
            var blocked=Current.mods.FirstOrDefault(m=>m.id==b.modId && (m.LegacyWorkshop || (m.Conflict && catalog.Find(m.id).Native)));
            if (blocked!=null) { Problem(Blocked(blocked));return; }
            bool saves=false;
            var summary=V(Text(ModTitle(b.modId),17,Snow,true),Marg(Text(b.id,13,Muted,false,true),0,7,0,13),
                Text(L("Файлов в копии: ","Files backed up: ")+b.files,14,Light,true),
                Marg(Text(L("Прежде чем разрешить откат, установщик проверит исходные пути и контрольные суммы файлов.","Original paths and file checksums will be verified before rollback is allowed."),14,Light,false,true),0,10));
            if (b.includesSaves)
            {
                var label=L("Также заменить текущие сохранения","Also replace current saves");
                summary.Children.Add(Marg(Cols("* a",Text(label,14,Sun,true,true),Toggle("RestoreSaves",label,false,v=>saves=v)),0,17));
            }
            var path=Path.Combine(Current.stateDir,"backups",b.id);
            Modal(L("Параметры отката","Rollback options"),summary,ConfirmBar(Btn("PreviewUndo",L("Проверить","Verify"),"shield",()=>_=PreviewMaintenance("--rollback",path,saves),"main",44)),"history",570);
        }
    }
}
