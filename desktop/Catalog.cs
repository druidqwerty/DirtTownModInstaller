using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;

namespace DirtTown.Installer
{
    internal sealed partial class Dashboard
    {
        private readonly Dictionary<string,CheckBox> picks = new Dictionary<string,CheckBox>();
        private Border actionArea;
        private Button allButton;
        private string ModTitle(string id) => id switch {
            "mod_economy"=>"Mod Economy", "dirt_radio"=>"Dirt Town Radio", "character_skins"=>"Character Skins",
            "fast_load"=>"Fast Load", "g350d_pack"=>"G 350 d Expedition Pack", "all_dlls"=>L("Очистка загрузчиков","Loader cleanup"),
            _=>catalog.Find(id)?.name_en??id
        };
        private string Subtitle(string id) => id switch {
            "mod_economy"=>L("279 цен на технику и план закупок","279 vehicle prices and a purchase plan"),
            "dirt_radio"=>L("Радио в кабине · синхронизация в коопе","In-cab radio with co-op sync"),
            "character_skins"=>L("48 образов · примерка по F8","48 outfits · press F8 to try them on"),
            "fast_load"=>L("Ускоряет запуск и кэширует превью","Faster startup with cached previews"),
            "g350d_pack"=>L("Внедорожники и прицеп для экспедиций","Off-road vehicles and expedition trailer"),
            _=>Lang=="ru"?catalog.Find(id)?.description_ru:catalog.Find(id)?.description_en
        };
        private string SourceLabel => Current.source=="bundle" ? L("Локальный архив","Local bundle") : "GitHub Releases";
        private string LegacyHint(ModState m)
        {
            var spec=catalog.Find(m.id);
            var local=(Current.profileDir??"…").TrimEnd('\\')+@"\mods\"+spec.native_mod_folder;
            var old=string.Join("\n",(m.legacyPaths??Array.Empty<string>()).Where(p=>!string.IsNullOrWhiteSpace(p)));
            if (old=="") old=(Current.workshopDir??@"…\workshop\content\5275590").TrimEnd('\\')+@"\"+spec.workshop_id;
            return (m.duplicate?L("Локальная копия: ","Local copy: ")+local+"\n":"")+
                L("Старая установка Workshop:\n","Legacy Workshop installation:\n")+old+"\n"+
                L("Steam больше не обновляет мод. Установщик не удалит и не заменит эти файлы.\n1. Скопируйте свою папку мода в безопасное место вне mods и Workshop.\n2. Отмените старую подписку и удалите её копию через Steam. Если в workshop-mods остался кэш этого мода, перенесите его за пределы профиля.\n3. В каталоге нажмите F5 и установите или обновите мод через GitHub. Оставьте только одну копию.",
                  "Steam no longer updates this mod. The installer will not delete or replace these files.\n1. Back up your mod folder outside mods and Workshop.\n2. Unsubscribe and remove the old copy through Steam. If this mod’s cache remains in workshop-mods, move it outside the profile.\n3. Press F5 in the catalog and install or update via GitHub. Keep only one copy.");
        }
        private string Blocked(ModState m)
        {
            if (m.Conflict && catalog.Find(m.id).Native)
            {
                var path=(Current.profileDir??"…").TrimEnd('\\')+@"\mods\"+catalog.Find(m.id).native_mod_folder;
                return L("Локальный мод отличается от исходного набора из 53 файлов. Сохраните свою папку вне mods и самостоятельно освободите путь: ",
                    "The local mod differs from the original set of 53 files. Back up your folder outside mods and clear this path yourself: ")+path+"\n"+
                    (m.LegacyWorkshop?LegacyHint(m):L("Установщик не заменит эту папку. После переноса нажмите F5.","The installer will not replace this folder. Press F5 after moving it."));
            }
            if (m.LegacyWorkshop) return LegacyHint(m);
            if (m.Conflict) return L("Обнаружен сторонний файл. Установщик не будет его заменять.","A foreign file was detected. It will not be overwritten.");
            if (Current.source=="bundle" && !m.inBundle) return L("Нет в этом архиве. Выберите GitHub.","Not in this bundle. Choose GitHub.");
            return null;
        }
        private string Warnings(ModState m) => string.Join("\n",new[]{Blocked(m)??(m.broken?Badge(m).label:null)}.Concat(m.warnings).Where(s=>!string.IsNullOrWhiteSpace(s)));
        private void SelectionWarnings(IEnumerable<ModState> items)
        {
            var notes=items.Select(m=>(mod:m,text:Warnings(m))).Where(n=>n.text.Length>0)
                .Select(n=>ModTitle(n.mod.id)+(Blocked(n.mod)==null?": ":L(" · пропущен: "," · skipped: "))+n.text).ToArray();
            if (notes.Length>0) Modal(L("Проверьте выбор","Review selection"),Text(string.Join("\n\n",notes),14,Light,false,true),
                Btn("Understood",L("Понятно","Close"),null,Dismiss,"soft",42),"alert",630);
        }
        private string Readiness(IEnumerable<ModState> mods)
        {
            if (Running) return L("Сначала закройте игру и радио: ","Close the game and radio first: ")+string.Join(", ",Current.running);
            if (Current.source=="bundle" && Current.bundleConflict) return L("Контрольные суммы архива не совпадают. Проверьте источник.","Bundle checksums conflict. Check the source.");
            if (IsGithub && options.Offline) return L("Сеть отключена. Выберите распакованный архив.","Network disabled. Choose an extracted bundle.");
            foreach (var m in mods)
            {
                var reason=Blocked(m);
                if (reason!=null) return ModTitle(m.id)+": "+reason;
                if (catalog.Find(m.id).Native)
                {
                    if (!Current.profileValid) return L("Укажите папку профиля Dirt Town для нативного мода.","Select the Dirt Town profile for the native mod.");
                }
                else
                {
                    if (!GameReady) return L("Укажите папку игры с dirttown.exe и data.pack.","Choose the game folder with dirttown.exe and data.pack.");
                    if (!HasBranch) return BranchHint();
                }
            }
            return null;
        }
        private string BranchHint() => !Current.gameMatchesManifest ? L("Выберите папку игры, указанную в манифесте Steam. Копия рядом с ней не считается установленной веткой.","Select the game folder named by the Steam manifest. A neighbouring copy cannot confirm the branch.") :
            Current.pendingSwitch ? L("Дождитесь, пока Steam завершит смену ветки.","Wait for Steam to finish switching branches.") :
            L("В Steam откройте «Свойства» → «Бета-версии» и установите staging5. Затем обновите статус.","In Steam, open Properties → Betas and install staging5. Then refresh.");
        private (string label,string color) Badge(ModState m)
        {
            if (m.duplicate) return (L("Дубликат","Duplicate"),Sun);
            if (m.LegacyWorkshop) return (L("Старая копия","Legacy copy"),Sun);
            if (m.Conflict) return (L("Конфликт","Conflict"),Red);
            if (m.broken) return (L("Нужна замена","Needs repair"),Red);
            if (m.Update) return (L("Обновление","Update"),Sun);
            if (m.installed) return (L("Установлен","Installed"),Mint);
            if (Current.source=="bundle" && !m.inBundle) return (L("Нет в архиве","Not in bundle"),Sun);
            return (L("Не установлен","Not installed"),Muted);
        }
        private static string VersionText(string value)
        {
            // Older install records may contain a status (e.g. "Installed") instead of a version.
            if (string.IsNullOrWhiteSpace(value) || !value.Any(char.IsDigit)) return "";
            foreach (var prefix in new[]{"Pack ","GH ","Local "}) if (value.StartsWith(prefix,StringComparison.OrdinalIgnoreCase)) return value.Substring(prefix.Length);
            return value;
        }
        private string RowVersion(ModState m)
        {
            if (m.LegacyWorkshop) return m.duplicate?"mods + Workshop":"Workshop";
            string current=VersionText(m.current),available=VersionText(m.available);
            if (!m.installed || (m.Update && available!="")) return available;
            if (current=="") return L("Версия неизвестна","Unknown version");
            return m.Update?L("Сейчас ","Current ")+current:current;
        }
        private string Reference(Entry spec) => spec.ReferenceVersion==""?"":L("Проверено с ","Tested with ")+spec.ReferenceVersion;
        private Grid CatalogView()
        {
            picks.Clear();
            allButton=Btn("SelectAll",L("Выбрать все","Select all"),null,ChooseAll,"plain",34,Light,13);
            allButton.MinWidth=103;
            var sets=Btn("Sets",L("Наборы","Loadouts"),"layers",Loadouts,"soft",33,Light,13);
            var count=Capsule(Text(Current.mods.Length.ToString(),12,Light,true),"#1DDBE7FE",23,Clear,8);
            var top=Marg(Cols("a a * a a",Text(L("Каталог модов","Mod library"),21,Snow,true),Marg(count,10,2),null,Marg(allButton,0,0,9),sets),23,0,21);
            var list=new Grid { Margin=new Thickness(10,6,10,9) };
            foreach(var m in Current.mods)
            {
                int i=list.RowDefinitions.Count;
                list.RowDefinitions.Add(new RowDefinition { Height=new GridLength(1,GridUnitType.Star) });
                var row=RowFor(m);
                Grid.SetRow(row,i); list.Children.Add(row);
                if (i>0)
                {
                    var divider=Marg(Rule(),48,0,16); divider.VerticalAlignment=VerticalAlignment.Top;
                    Grid.SetRow(divider,i); list.Children.Add(divider);
                }
            }
            // Future catalog growth and short screens scroll instead of clipping a row.
            list.MinHeight=Current.mods.Length*(Compact?68:75);
            var scroll=Scroll(list);scroll.VerticalContentAlignment=VerticalAlignment.Stretch;
            var right=InstallPanel();
            var body=Pair(Panel(Rows(Compact?"56 1 *":"67 1 *",top,Marg(Rule(),21,0,21),scroll)),right);
            SyncSelection();
            return body;
        }
        private Grid RowFor(ModState m)
        {
            var spec=catalog.Find(m.id);
            var mark=CheckMark(selected.Contains(m.id));
            var photo=Cover(m.id,Compact?50:58);
            var title=Text(ModTitle(m.id),16.5,Snow,true);
            var preview=spec.allow_prerelease ? Marg(Capsule(Text("PREVIEW",10,Sun,true),"#1AFFBA62",19,"#3DFFBA62",6),8,2) : null;
            var labels=Center(V(Cols("a a *",title,preview),Marg(Text(Subtitle(m.id),13,Muted),0,4)));
            var state=Badge(m);
            var version=RowVersion(m);
            var status=Center(V(H(Marg(Dot(state.color,6),0,1,7),Text(state.label,13,state.color,true))));
            status.HorizontalAlignment=HorizontalAlignment.Right;
            if (version!="" && version.Length<36)
            {
                var versionLine=Marg(Text(version,12,Muted),0,2); versionLine.MaxWidth=135;versionLine.HorizontalAlignment=HorizontalAlignment.Right;
                status.Children.Add(versionLine);
            }
            var main=Cols("a a * a",Marg(mark,3,0,15),Marg(photo,0,0,15),labels,Marg(status,12,0,2));
            var check=Prepare(new CheckBox(),"Pick_"+m.id,ModTitle(m.id)+", "+state.label,main,null,"plain",0);
            check.HorizontalContentAlignment=HorizontalAlignment.Stretch; check.Padding=new Thickness(9,0,6,0);
            check.IsChecked=selected.Contains(m.id);
            var block=Blocked(m);
            check.ToolTip=block??string.Join("\n",new[]{Subtitle(m.id),Reference(spec),
                m.Update && VersionText(m.available)==""?L("Обновление по результатам проверки файлов. Уточните версию на GitHub.","Local files need an update. Check GitHub for the release version."):null}.Where(s=>!string.IsNullOrEmpty(s)));
            if (block!=null)
            {
                check.IsEnabled=false;check.Opacity=.85;
                mark.Child=Icon("close",15,state.color,2);mark.Background=B(Clear);mark.BorderBrush=B("#5EAABAC7");
                ToolTipService.SetShowOnDisabled(check,true);
            }
            check.Checked+=(_,__)=>{ if (selected.Add(m.id)) { SyncSelection();SelectionWarnings(new[]{m}); } };
            check.Unchecked+=(_,__)=>{ if (selected.Remove(m.id)) SyncSelection(); };
            check.Tag=mark;
            picks.Add(m.id,check);
            bool alert=m.warnings.Length>0 || m.LegacyWorkshop;
            var detail=Tool("About_"+m.id,L("Подробнее: ","Details: ")+ModTitle(m.id),alert?"alert":"chev",()=>Details(m),34,17,alert?Sun:Muted);
            return Marg(Cols("* a",check,Marg(detail,0,0,1)),0,3,0,3);
        }
        private void ChooseAll()
        {
            var targets=Current.mods.Where(x=>Blocked(x)==null).Select(x=>x.id).ToArray();
            bool clear=targets.Length>0 && selected.Count==targets.Length;
            if (clear) selected.Clear(); else selected.UnionWith(targets);
            SyncSelection();
            if (!clear) SelectionWarnings(Current.mods);
        }
        private void SyncSelection()
        {
            if (Current==null || tab!=0 || actionArea==null) return;
            foreach (var kv in picks)
            {
                var b=kv.Value;
                if (b.ReadLocalValue(UIElement.IsEnabledProperty) is bool enabled && !enabled) continue;
                bool on=selected.Contains(kv.Key);
                b.IsChecked=on;
                b.Background=B(on?"#19FFB552":Clear);b.BorderBrush=B(on?"#5DFFB553":Clear);
                var mark=(Border)b.Tag;
                mark.Background=B(on?Sun:"#3012202B");mark.BorderBrush=B(on?Sun:"#7993A4B7");mark.Child=on?Icon("check",16,Ink,3.2):null;
            }
            int count=Current.mods.Count(m=>Blocked(m)==null);
            var caption=count!=0&&selected.Count==count ? L("Снять выбор","Clear selection") : L("Выбрать все","Select all");
            allButton.Content=Text(caption,13,Light,true);Named(allButton,"SelectAll",caption);allButton.IsEnabled=count>0 || Current.mods.Any(m=>m.LegacyWorkshop);
            actionArea.Child=CreateActions();
        }
        private FrameworkElement InstallPanel()
        {
            var verify=Btn("VerificationInfo","SHA-256","shield",()=>Modal(L("Проверка файлов","File verification"),
                V(Text(L("Перед установкой ядро сверяет контрольные суммы архива или файлов пакета. После копирования оно проверяет каждый записанный файл.","The engine compares checksums for the archive or bundle before installation, then checks each file after copying."),14,Light,false,true),
                Marg(Message(L("Контрольная сумма выявляет повреждение, но не подтверждает автора. Открывайте только доверенные архивы.","A checksum detects corruption, not authorship. Only use trusted sources."),"info",Sun),0,15)),null,"shield"),"plain",31,Light,12);
            verify.ToolTip=L("Как проверяются файлы","How files are verified"); verify.Padding=new Thickness(6,0,6,0);
            var title=Cols("* a",Text(L("Установка","Installation"),21,Snow,true),verify);
            var source=Field("Source",L("Источник","Source"),SourceLabel,IsGithub?"cloud":"pack",Sources);
            string folder=string.IsNullOrWhiteSpace(Current.gameDir)?L("Указать папку","Select folder"):Current.gameDir;
            var target=Field("GamePath",L("Папка игры","Game folder"),folder,"folder",Settings,true);
            var backupCaption=L("Копировать сохранения","Back up saves");
            var saveToggle=Toggle("BackupSaves",backupCaption,Current.profileValid&&SaveEnabled,v=>{options.Saves=v;SyncSelection();});
            if (!Current.profileValid) saveToggle.IsEnabled=false;
            var save=Cols("a * a",Marg(Icon("shield",19,Current.profileValid?Mint:Sun),0,0,9),Text(Current.profileValid?backupCaption:L("Профиль не найден","No profile found"),13.5,Light,true),saveToggle);
            actionArea=new Border { VerticalAlignment=VerticalAlignment.Bottom };
            var form=V(Marg(source,0,Compact?1:5),Marg(target,0,Compact?12:16),Marg(save,1,Compact?12:16));
            var panel=Rows(Compact?"56 a a *":"67 a a *",title,form,Marg(Rule(),0,Compact?11:15),actionArea);
            return Panel(Marg(panel,22,0,22,Compact?17:22));
        }
        private StackPanel Field(string id,string label,string value,string icon,Action onClick,bool path=false)
        {
            var show=Text(value,path?13.2:14,Light,!path);
            if (path && value.Length>36) show.Text=value.Substring(0,3)+"…"+value.Substring(value.Length-30);
            show.ToolTip=value;
            var field=Prepare(new Button(),id,label+": "+value,Cols("a * a",Marg(Icon(icon,18,Light),0,0,10),show,Marg(Icon(path?"edit":"down",15,Muted),8)),onClick,"soft",Compact?42:46);
            field.HorizontalContentAlignment=HorizontalAlignment.Stretch;field.Background=B("#45050E18");field.Padding=new Thickness(13,0,13,0);field.ToolTip=value;
            return V(Marg(Text(label,13,Muted,true),1,0,0,7),field);
        }
        private UIElement CreateActions()
        {
            var chosen=Chosen();
            var caption=Text(L("Выбрано модов","Selected mods"),14,Light,true);
            var counter=Named(Text(selected.Count+" / "+Current.mods.Length,15,selected.Count>0?Sun:Light,true),"Count");
            var meter = new UniformGrid { Rows=1, Columns=Current.mods.Length, Height=4, IsHitTestVisible=false };
            for (int i=0;i<Current.mods.Length;i++)
                meter.Children.Add(new Border { Margin=new Thickness(i==0?0:2.5,0,i==Current.mods.Length-1?0:2.5,0), CornerRadius=new CornerRadius(2),
                    Background=B(i<selected.Count?Sun:"#2AE9F2FF") });
            var summary=V(Cols("* a",caption,counter),Marg(meter,0,Compact?6:10));
            var problem=Readiness(chosen);
            string label,icon,tip;
            Action click;
            if (selected.Count>0)
            {
                label=L("План установки","Review installation"); icon="next";
                tip=problem ?? L("Проверка до записи файлов","Review before writing files");
                click=()=>_=ReviewInstall();
            }
            else if (Running || (Current.source=="bundle" && Current.bundleConflict))
            {
                label=L("Диагностика","Diagnostics");icon="pulse";tip=problem;click=()=>Switch(1);
            }
            else if (!GameReady)
            {
                label=L("Указать папку игры","Choose game folder");icon="folder";tip=label;click=Settings;
            }
            else if (CanContact)
            {
                label=L("Проверить обновления","Check for updates");icon="refresh";tip=L("Запросить версии на GitHub без скачивания модов","Check versions on GitHub without downloading mods");click=()=>_=ScanAsync(true);
            }
            else if (Current.source=="bundle")
            {
                label=L("Проверить архив","Verify bundle");icon="shield";tip=L("Проверить доступные моды без установки","Check available mods without installing");click=()=>_=CheckBundle();
            }
            else { label=L("Сменить источник","Change source"); icon="switch";tip=label;click=Sources; }
            var primary=Btn("Primary",label,icon,click,"main",Compact?46:50,null,15,true);primary.ToolTip=tip;
            var hint=Running?L("Закройте игру и радио","Close the game and radio"):
                Current.bundleConflict && Current.source=="bundle"?L("Конфликт контрольных сумм","Checksum conflict"):
                !HasBranch?L("Для DLL нужна ветка staging5","DLL mods require staging5"):
                selected.Count>0?L("Запись только после подтверждения","Changes only after confirmation"):
                Current.source=="bundle"?L("Архив ","Bundle ")+Current.packVersion+L("  ·  без сети","  ·  offline"):
                options.Offline?L("Сеть отключена","Network disabled"):L("Выберите моды в каталоге","Pick mods from the library");
            var hintText=Text(hint,12.5,Running||!HasBranch||problem!=null?Sun:Muted);hintText.HorizontalAlignment=HorizontalAlignment.Center;
            return V(summary,Marg(primary,0,Compact?10:14),Marg(hintText,0,Compact?7:10));
        }
        private ModState[] Chosen() => Current.mods.Where(x=>selected.Contains(x.id)).ToArray();
        private void Details(ModState m)
        {
            var spec=catalog.Find(m.id);var state=Badge(m);
            var destination=spec.Native?@"mods\"+spec.native_mod_folder:string.Join("  ·  ", spec.files.Concat(spec.directories.Select(x=>x+"/")));
            var info=V(Cols("a *",Marg(Cover(m.id,88),0,0,16),Center(V(Text(state.label,15,state.color,true),
                    Marg(Text(Lang=="ru"?spec.description_ru:spec.description_en,14,Light,false,true),0,6)))),
                Marg(Text(destination,13,Ice,true,true),0,18), Marg(Text(Lang=="ru"?spec.notes_ru:spec.notes_en,14,Light,false,true),0,11));
            string current=VersionText(m.current),available=VersionText(m.available);
            if (spec.ReferenceVersion!="") info.Children.Add(Marg(Text(Reference(spec),13,Muted,false,true),0,12));
            if (current!="") info.Children.Add(Marg(Text(L("В игре: ","In game: ")+current,13,Light,false,true),0,7));
            if (available!="") info.Children.Add(Marg(Text(SourceLabel+": "+available,13,Light,false,true),0,7));
            else if (m.Update && IsGithub) info.Children.Add(Marg(Text(L("Локальные файлы требуют обновления. Чтобы узнать версию, проверьте обновления на GitHub.","Local files need updating. Check GitHub for the release version."),13,Sun,false,true),0,7));
            var reason=Blocked(m);
            if (reason!=null) info.Children.Add(Marg(Message(reason,"info",Sun),0,13));
            if (spec.allow_prerelease) info.Children.Add(Marg(Message(L("Предварительная версия. Возможны ошибки при воспроизведении и в кооперативе.","Preview build. Playback and co-op may have issues."),"info",Sun),0,13));
            foreach(var warning in m.warnings) info.Children.Add(Marg(Text(warning,13,Sun,false,true),0,10));
            var remove=m.installed&&!m.LegacyWorkshop&&!m.Conflict?Btn("Remove",L("Удалить мод","Uninstall"),"trash",()=>_=PreviewMaintenance("--uninstall",m.id),"danger",43):null;
            var action=reason==null?Btn("ToggleDetail",selected.Contains(m.id)?L("Снять выбор","Deselect"):L("Выбрать мод","Select mod"),"check",()=>{
                if(!selected.Add(m.id)) selected.Remove(m.id);Dismiss();SyncSelection(); },"main",43):Btn("Back",L("Закрыть","Close"),null,Dismiss,"soft",43);
            Modal(ModTitle(m.id),info,Cols("* 14 *",remove,null,action),"pack",608);
        }
    }
}
