using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;

namespace DirtTown.Installer
{
    internal static class Glass
    {
        [System.Runtime.CompilerServices.MethodImpl(System.Runtime.CompilerServices.MethodImplOptions.NoInlining)]
        internal static int Run(string[] args)
        {
            var options = Options.Parse(args);
            if (options.Software) RenderOptions.ProcessRenderMode = RenderMode.SoftwareOnly;
            var app = new Application();
            var area = SystemParameters.WorkArea;
            var window = new Window {
                Title = "Dirt Town Mod Installer — Glass", WindowStyle = WindowStyle.None,
                ResizeMode = ResizeMode.CanResize, WindowStartupLocation=WindowStartupLocation.CenterScreen,
                Width=Math.Min(1200,area.Width*.96), Height=Math.Min(824,area.Height*.95),
                MinWidth=Math.Min(850,area.Width*.93), MinHeight=Math.Min(560,area.Height*.91),
                Background=Dashboard.B("#0D1620"), ShowActivated=!options.Background, Icon=Dashboard.Picture("garage.ico")
            };
            WindowChrome.SetWindowChrome(window,new WindowChrome {
                CaptionHeight=49, GlassFrameThickness=new Thickness(0), ResizeBorderThickness=new Thickness(6),
                CornerRadius=new CornerRadius(0), UseAeroCaptionButtons=false
            });
            var screen = new Dashboard(options,window);
            window.Content = screen.Root;
            window.StateChanged += (_,__)=> {
                bool max = window.WindowState==WindowState.Maximized;
                screen.Root.Margin=max?SystemParameters.WindowResizeBorderThickness:new Thickness(0);
                screen.RefreshChrome();
            };
            window.Loaded += async (_,__) => await screen.ScanAsync();
            window.Closing += (_,eventArgs)=>eventArgs.Cancel=!screen.AllowClose();
            return app.Run(window);
        }
    }

    internal sealed partial class Dashboard
    {
        internal readonly Grid Root = new Grid { ClipToBounds=true, UseLayoutRounding=true, SnapsToDevicePixels=true };
        readonly Grid stage = new Grid();
        readonly Landscape scene = new Landscape { IsHitTestVisible=false };
        readonly Border header = new Border(), hero = new Border(), page = new Border(), footer = new Border();
        readonly Border curtain = new Border { Background=B("#BA05101B"), Visibility=Visibility.Collapsed };
        readonly Grid layout;
        readonly Window owner;
        readonly Catalog catalog = Catalog.Load();
        readonly HashSet<string> selected = new HashSet<string>(StringComparer.Ordinal);
        Options options;
        internal Snapshot Current { get; private set; }
        internal bool Busy { get; private set; }
        internal bool DialogOpen => curtain.Visibility==Visibility.Visible;
        bool writing, onlineChecked;
        string lastError, lastLog, lastTitle, lastTime;
        CancellationTokenSource inspection;
        IInputElement focusBefore;
        int tab;
        double effectiveHeight = 824;
        bool Compact => effectiveHeight < 773;
        bool GameReady => Current != null && Current.gameValid && Current.hasDataPack;
        bool HasBranch => GameReady && Current.branchOk && !Current.pendingSwitch;
        bool Running => Current != null && Current.running.Length>0;
        bool SaveEnabled => options.Saves ?? Current?.backupSaves ?? true;
        bool IsGithub => Current?.source=="github";
        bool CanContact => IsGithub && !options.Offline;
        string Lang => options.Language;

        public Dashboard(Options configuration, Window parent=null)
        {
            owner=parent; options=configuration;
            using (var theme=Assets.Open("Theme.xaml")) Root.Resources=(ResourceDictionary)XamlReader.Load(theme);
            TextElementSettings();
            layout=Rows("64 218 * 43",header,hero,page,footer);
            hero.MaxWidth=1504; page.MaxWidth=1450; footer.MaxWidth=1440;
            Marg(page,27,0,27,0); Marg(footer,32,0,32,0);
            stage.Children.Add(scene);stage.Children.Add(layout);stage.Children.Add(curtain);
            Root.Children.Add(stage);
            WindowChrome.SetIsHitTestVisibleInChrome(curtain,true);
            KeyboardNavigation.SetTabNavigation(curtain,KeyboardNavigationMode.Cycle);
            KeyboardNavigation.SetControlTabNavigation(curtain,KeyboardNavigationMode.Cycle);
            KeyboardNavigation.SetDirectionalNavigation(curtain,KeyboardNavigationMode.Contained);
            Root.SizeChanged+=(_,e)=>Resize(e.NewSize);
            if (owner!=null) owner.PreviewKeyDown+=Keys; else Root.PreviewKeyDown+=Keys;
            Draw();
        }

        private void TextElementSettings()
        {
            Root.SetValue(System.Windows.Documents.TextElement.FontFamilyProperty,new FontFamily("Segoe UI"));
            Root.SetValue(System.Windows.Documents.TextElement.FontSizeProperty,14d);
            Root.SetValue(System.Windows.Documents.TextElement.ForegroundProperty,B(Snow));
            TextOptions.SetTextFormattingMode(Root,TextFormattingMode.Display);
            RenderOptions.SetBitmapScalingMode(Root,BitmapScalingMode.HighQuality);
        }
        internal void Resize(Size size)
        {
            if (size.Width<1 || size.Height<1) return;
            var wasCompact=Compact;
            // Keep all commands reachable on a small laptop or at high Windows DPI.
            var scale=Math.Min(Math.Max(1, Math.Min(size.Width/1420,size.Height/940)),Math.Min(size.Width/1048,size.Height/690));
            if (Math.Abs(stage.LayoutTransform.Value.M11-scale)>.0001) stage.LayoutTransform=new ScaleTransform(scale,scale);
            effectiveHeight=size.Height/scale;
            double banner=Math.Round(Math.Max(186, Math.Min(Math.Min(size.Width/scale*.29,386), effectiveHeight - (Compact?499:540))));
            scene.Horizon=banner;
            layout.RowDefinitions[1].Height=new GridLength(banner-64);
            scene.InvalidateVisual();
            if (page.Child is Panel panels) foreach (UIElement item in panels.Children) item.InvalidateVisual();
            if (wasCompact!=Compact) Draw();
        }
        private void Draw()
        {
            RefreshChrome();
            hero.Child=Hero();
            page.Child=Current==null ? Empty() : tab==0 ? CatalogView() : tab==1 ? Diagnostics() : Backups();
            footer.Child=Footer();
        }
        internal void RefreshChrome() => header.Child=TitleBar();
        private void Switch(int index)
        {
            if (Busy || DialogOpen) return;
            tab=index; Draw();
        }
        private void Keys(object sender, KeyEventArgs e)
        {
            if (e.Key==Key.Escape && DialogOpen)
            {
                if (Busy) inspection?.Cancel(); else Dismiss();
                e.Handled=true; return;
            }
            if (Busy || DialogOpen || e.IsRepeat) return;
            if (e.Key==Key.F5) { _=ScanAsync(); e.Handled=true; return; }
            if (Keyboard.Modifiers!=ModifierKeys.Control) return;
            switch (e.Key)
            {
                case Key.D1: Switch(0); break;
                case Key.D2: Switch(1); break;
                case Key.D3: Switch(2); break;
                case Key.O: if(Current!=null) ImportSet(); break;
                case Key.S: if(Current!=null && selected.Count>0) ExportSet(); break;
                case Key.OemComma: Settings(); break;
                default: return;
            }
            e.Handled=true;
        }
        internal bool AllowClose()
        {
            if (writing)
            {
                if (busyNote!=null) busyNote.Text=L("Дождитесь завершения записи и проверки файлов.","Please wait until file writes and verification finish.");
                return false;
            }
            inspection?.Cancel();
            return true;
        }
        private Grid TitleBar()
        {
            var brand = H(new Image { Width=32,Height=32,Source=Picture("garage.ico") }, Marg(Text("Mod Installer",16,Snow,true),10),
                Marg(Capsule(Text("v"+BuildInfo.Version,10.5,Light,true),"#1A131D29",21,"#40CDDDED",7),10,2));
            var tabs=H();
            var names=new[]{L("Моды","Mods"),L("Диагностика","Diagnostics"),L("Копии","Backups")};
            var icons=new[]{"grid","pulse","history"};
            for(int i=0;i<names.Length;i++)
            {
                int ix=i; bool active=tab==i;
                var b=Prepare(new Button(),"Tab"+i,names[i],H(Marg(Icon(icons[i],17,active?Sun:Light),0,0,8),Text(names[i],14,active?Snow:Light,true)),()=>Switch(ix),active?"active":"plain",37);
                b.Padding=new Thickness(15,0,15,0); b.ToolTip=names[i]+"   Ctrl+"+(i+1);
                tabs.Children.Add(Marg(b,2,0,2));
            }
            var nav=new Border { Child=tabs,HorizontalAlignment=HorizontalAlignment.Center,VerticalAlignment=VerticalAlignment.Center,
                Padding=new Thickness(2,3,2,3),CornerRadius=new CornerRadius(14),Background=B("#5A0C151F"),BorderBrush=B("#20FFFFFF"),BorderThickness=new Thickness(1) };
            var language=Btn("Language",Lang.ToUpperInvariant(),"globe",()=> {options.Language=Lang=="ru"?"en":"ru"; _=ScanAsync();},font:13);
            language.ToolTip=L("Переключить на English","Переключить на русский");
            var max=owner?.WindowState==WindowState.Maximized;
            var actions=H(language,Tool("Settings",L("Настройки","Settings"),"gear",Settings,36,18,Snow),
                Marg(new Border{Width=1,Height=18,Background=B("#44FFFFFF")},10,0,9),
                Tool("Minimize",L("Свернуть","Minimize"),"min",()=>{ if (owner!=null) owner.WindowState=WindowState.Minimized; },36,16,Snow),
                Tool("Maximize",max?L("Восстановить","Restore"):L("Развернуть","Maximize"),max?"restore":"max",()=>{if(owner!=null)owner.WindowState=max?WindowState.Normal:WindowState.Maximized;},36,15,Snow),
                Tool("Close",L("Закрыть","Close"),"close",()=>owner?.Close(),36,17,Snow));
            actions.HorizontalAlignment=HorizontalAlignment.Right;
            WindowChrome.SetIsHitTestVisibleInChrome(actions,true); WindowChrome.SetIsHitTestVisibleInChrome(nav,true);
            return Marg(Cols("* a *",brand,nav,actions),30,1,19);
        }
        private FrameworkElement Wordmark()
        {
            var group = new Canvas { Width=464,Height=66, IsHitTestVisible=false };
            var letters=new Path { Fill=B("#FFFCF3"), Data=Geometry.Parse(
                "F0 M0,0 H35 L45,10 V54 L35,64 H0 Z M15,13 V51 H26 L30,47 V17 L26,13 Z "+
                "M51,0 H67 V64 H51 Z M73,0 H109 L118,9 V33 L110,41 L120,64 H103 L94,43 H88 V64 H73 Z M88,13 H100 L103,16 V27 L100,30 H88 Z "+
                "M122,0 H166 V14 H152 V64 H136 V14 H122 Z M186,0 H230 V14 H216 V64 H200 V14 H186 Z "+
                "M244,0 H270 L280,10 V54 L270,64 H244 L234,54 V10 Z M253,13 L249,17 V47 L253,51 H261 L265,47 V17 L261,13 Z "+
                "M284,0 H299 L304,41 L311,0 H324 L331,41 L336,0 H351 L341,64 H324 L317.5,30 L311,64 H294 Z "+
                "M355,0 H370 L388,34 V0 H403 V64 H388 L370,30 V64 H355 Z"), RenderTransform=new MatrixTransform(1,0,-.17,1,12,1) };
            group.Children.Add(letters);
            group.Children.Add(new Path { Fill=Paint("Amber"), Data=Geometry.Parse("M431,1 H440 L429,65 H420 Z M445,1 H452 L441,65 H434 Z M457,1 H462 L451,65 H446 Z") });
            var logo=Named(new Viewbox { Child=group, Stretch=Stretch.Uniform,HorizontalAlignment=HorizontalAlignment.Left,
                MaxHeight=Compact?55:66,MaxWidth=Compact?345:414 },"GameWordmark","Dirt Town");
            return logo;
        }
        private UIElement Hero()
        {
            var state=Current;
            var line=H();
            if (state==null)
                line.Children.Add(Text(lastError==null?L("Поиск игры…","Looking for Dirt Town…"):L("Не удалось прочитать данные","Unable to read local data"),14,Light,true));
            else
            {
                string status=GameReady?L("Игра найдена","Game found"):state.gameValid?L("Нет data.pack","Missing data.pack"):L("Игра не найдена","Game not found");
                var game=Prepare(new Button(),"GameStatus",status,H(Marg(Dot(GameReady?Mint:Sun,8),0,0,9),Text(status,14,Snow,true)),Settings,"plain",33);
                game.ToolTip=GameReady?state.gameDir:L("Указать папку игры","Select game folder"); game.Padding=new Thickness(5,0,5,0);
                line.Children.Add(game);
                if (state.gameValid)
                {
                    var branch=state.branch=="unknown"?L("Ветка неизвестна","Unknown branch"):state.branch;
                    if (!state.gameMatchesManifest) branch=L("Ветка не подтверждена","Unconfirmed branch");
                    else if (state.pendingSwitch) branch+=L(" • переход"," • switching");
                    var branchText=Text(branch,14,HasBranch?Light:Sun,true);branchText.MaxWidth=165;
                    line.Children.Add(Marg(new Border{Width=1,Height=15, Background=B("#5FFFFFFF")},11,0,15));
                    line.Children.Add(Marg(Icon("branch",16,HasBranch?Light:Sun),0,0,6)); line.Children.Add(branchText);
                    if (!string.IsNullOrWhiteSpace(state.buildId))
                    {
                        var version=Text(L("Сборка ","Build ")+state.buildId,13.5,Light);version.MaxWidth=158;
                        line.Children.Add(Marg(Dot("#A0BDCBD5",3),13,1,13)); line.Children.Add(version);
                    }
                }
            }
            var group=V(Wordmark(),Marg(line,-4,Compact?8:13));
            group.HorizontalAlignment=HorizontalAlignment.Left;
            return Marg(Center(group),42,0,0,Compact?1:7);
        }
        private UIElement Empty()
        {
            var stack = Center(V(Marg(Icon(lastError==null?"refresh":"alert",32,lastError==null?Light:Sun),0,0,0,10),
                Text(lastError==null?L("Проверяю локальные файлы…","Inspecting local files…"):L("Проверка не завершена","Inspection incomplete"),19,Snow,true)));
            stack.HorizontalAlignment=HorizontalAlignment.Center;
            if (lastError!=null)
            {
                stack.MaxWidth=720;
                stack.Children.Add(Marg(Text(lastError,14,Light,false,true),0,13,0,16));
                stack.Children.Add(H(Btn("FixPaths",L("Настройки","Settings"),"gear",Settings,"soft"),
                    Marg(Btn("Retry",L("Повторить","Retry"),"refresh",()=>_=ScanAsync(),"main"),10)));
            }
            return Panel(Scroll(stack),30);
        }
        private Grid Footer()
        {
            var status=lastTime==null?L("Без сетевых запросов","No network requests"): (onlineChecked?L("Версии GitHub","GitHub versions"):L("Локальная проверка","Local scan"))+"  ·  "+lastTime;
            var rescan=Btn("Rescan",status,"refresh",()=>_=ScanAsync(),"plain",33,Muted,12.5);
            rescan.ToolTip=L("F5 · Проверить папки и старые копии без сети","F5 · Rescan folders and legacy copies offline");
            var tools=H(rescan);
            var right=H();
            if (lastLog!=null) right.Children.Add(Btn("LastLog",L("Последний отчёт","Last report"),"list",()=>Report(lastTitle,lastLog),"plain",32,Light,12.5));
            right.Children.Add(Marg(Text("druidqwerty   /   v"+BuildInfo.Version,12,Muted),15));
            return Cols("a * a",tools,null,right);
        }
        private Grid Pair(UIElement main,UIElement side) => Cols("1.93* 18 *",main,null,side);
        private void Modal(string title, UIElement content, FrameworkElement actions=null, string icon="info", double width=560, bool dismissible=true, string startFocus=null)
        {
            if (!DialogOpen) focusBefore=Keyboard.FocusedElement;
            layout.IsEnabled=false;
            if (!options.Software && SystemParameters.ClientAreaAnimation && !SystemParameters.HighContrast && owner!=null)
                layout.Effect=new System.Windows.Media.Effects.BlurEffect { Radius=5, RenderingBias=System.Windows.Media.Effects.RenderingBias.Performance };
            var close=dismissible?Tool("Dismiss",L("Закрыть","Close"),"close",Dismiss):null;
            var titleRow=Cols("a * a",Marg(Icon(icon,22,Sun),0,0,12),Named(Text(title,21,Snow,true),"DialogTitle"),close);
            var card=new Border { Width=width, MaxHeight=effectiveHeight-72,VerticalAlignment=VerticalAlignment.Center,HorizontalAlignment=HorizontalAlignment.Center,
                BorderBrush=Paint("GlassLine"),Background=Paint("PanelShade"), BorderThickness=new Thickness(1),CornerRadius=new CornerRadius(22),Padding=new Thickness(25,21,25,24),
                Child=Rows("a * a",Marg(titleRow,0,0,0,17), Scroll(content), actions==null?null:Marg(actions,0,21)) };
            Named(card,"Dialog",title);
            curtain.Child=card;
            curtain.Visibility=Visibility.Visible;
            curtain.Focusable=true;
            if (owner!=null && owner.IsActive)
                Root.Dispatcher.BeginInvoke(DispatcherPriority.Loaded,(Action)(()=> {
                    if (curtain.Child!=card) return;
                    var target=startFocus==null?null:Find(card,startFocus);
                    if (target!=null) target.Focus(); else if (close!=null) close.Focus(); else curtain.Focus();
                }));
        }
        internal static FrameworkElement Find(DependencyObject start,string id)
        {
            if(start is FrameworkElement item && AutomationProperties.GetAutomationId(item)==id)return item;
            for(int i=0;i<VisualTreeHelper.GetChildrenCount(start);i++)
            {
                var e=Find(VisualTreeHelper.GetChild(start,i),id);
                if(e!=null)return e;
            }
            return null;
        }
        private void Dismiss()
        {
            if (Busy) return;
            curtain.Visibility=Visibility.Collapsed;curtain.Child=null; layout.Effect=null;layout.IsEnabled=true;
            if (owner?.IsActive==true && focusBefore is UIElement e && e.IsVisible && e.IsEnabled) e.Focus();
            focusBefore=null;
        }
        private void Problem(string message) => Modal(L("Нужно проверить","Check required"),Text(message,14,Light,false,true),
            Btn("Understood",L("Понятно","Close"),null,Dismiss,"soft",42),"alert");
    }
}
