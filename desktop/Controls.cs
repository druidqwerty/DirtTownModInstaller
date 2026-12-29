using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Shell;
using System.Windows.Threading;
using Flow = System.Windows.Controls.Orientation;

namespace DirtTown.Installer
{
    // One continuous image under all surfaces. The frosted plate is the same
    // landscape blurred offline; cropping it in window coordinates avoids an
    // expensive screen grab or GPU blur each time the user moves the window.
    internal sealed class Landscape : FrameworkElement
    {
        internal readonly BitmapSource Sharp = Dashboard.Picture("quarry.jpg");
        internal readonly BitmapSource Soft = Dashboard.Picture("frost.jpg");
        internal double Horizon;
        internal Rect Framing()
        {
            double scale = Math.Min(ActualWidth / 1764, (Horizon-50) / 318);
            var w = 1764 * scale;
            var top = Math.Min(0, Horizon - 594 * scale);
            // Anchor the truck at the right. The left extension contains only
            // a dark treeline; never mirror the truck on short or wide displays.
            return new Rect(ActualWidth-w, top, w, Math.Max(1, 2100 * scale));
        }
        protected override void OnRender(DrawingContext dc)
        {
            if (Horizon <= 0 || ActualWidth <= 0) return;
            var rect = Framing();
            dc.DrawRectangle(Dashboard.B("#0B1722"), null, new Rect(RenderSize));
            // Only extend the unoccupied margins, never repeat the image at
            // ultra-wide ratios. The soft layer supplies the subdued fill.
            dc.DrawRectangle(new ImageBrush(Soft) { Stretch=Stretch.Fill },null,new Rect(RenderSize));
            if (rect.X>1)
            {
                var edgeSlice=new ImageBrush(Sharp) { Viewbox=new Rect(0,0,.09,1), ViewboxUnits=BrushMappingMode.RelativeToBoundingBox, Stretch=Stretch.Fill };
                dc.DrawRectangle(edgeSlice,null,new Rect(0,rect.Y,rect.X+1,rect.Height));
            }
            dc.DrawImage(Sharp,rect);
            var shade = new LinearGradientBrush { StartPoint = new Point(0,0), EndPoint = new Point(0,1) };
            shade.GradientStops.Add(new GradientStop(Color.FromArgb(210,6,13,21),0));
            shade.GradientStops.Add(new GradientStop(Color.FromArgb(66,7,17,28),.55));
            shade.GradientStops.Add(new GradientStop(Color.FromArgb(0,7,17,28),1));
            dc.DrawRectangle(shade,null,new Rect(0,0,ActualWidth,125));
            var edge = new LinearGradientBrush(Color.FromArgb(0,10,19,29),Color.FromArgb(152,6,14,21),90);
            dc.DrawRectangle(edge,null,new Rect(0,Math.Max(0,Horizon-44),ActualWidth,Math.Max(1,ActualHeight-Horizon+44)));
        }
    }

    internal sealed class GlassPanel : Border
    {
        readonly Landscape scene;
        public GlassPanel(Landscape stage) { scene = stage; }
        protected override void OnRender(DrawingContext dc)
        {
            if (scene.Horizon > 0 && scene.ActualWidth > 0 && ActualWidth > 0 && ActualHeight > 0)
            {
                var origin = TranslatePoint(new Point(), scene);
                var view = scene.Framing();
                view.Offset(-origin.X, -origin.Y);
                var plate = new ImageBrush(scene.Soft) { Stretch = Stretch.Fill, ViewportUnits = BrushMappingMode.Absolute,
                    Viewport = view, TileMode = TileMode.FlipXY };
                dc.DrawRoundedRectangle(plate, null, new Rect(RenderSize), CornerRadius.TopLeft, CornerRadius.TopLeft);
            }
            base.OnRender(dc);
        }
    }

    internal sealed partial class Dashboard
    {
        internal const string Snow = "#F6F8FC", Light = "#D4DFE8", Muted = "#A9BAC9", Sun = "#FFBA62", Ice = "#99D3FF",
            Mint = "#71E4BC", Red = "#FF9489", Ink = "#1F180F", Line = "#21E8F3FF", Tint = "#0FFFFFFF", Clear = "#00FFFFFF";
        static readonly Dictionary<string, SolidColorBrush> Brushes = new Dictionary<string, SolidColorBrush>();
        static readonly Dictionary<string, BitmapSource> Images = new Dictionary<string, BitmapSource>();
        static readonly Dictionary<string,string> Icons = new Dictionary<string,string>
        {
            ["grid"]="M3,3 H10 V10 H3 Z M14,3 H21 V10 H14 Z M3,14 H10 V21 H3 Z M14,14 H21 V21 H14 Z",
            ["pulse"]="M2,12 H7 L10,4 L14,20 L17,12 H22",
            ["history"]="M3,5 V10 H8 M3,10 A9,9 0 1 1 5,18 M12,7 V12 L16,14",
            ["gear"]="M10,2 H14 L15,5 L17,6 L20,5 L22,9 L20,11 V13 L22,15 L20,19 L17,18 L15,19 L14,22 H10 L9,19 L7,18 L4,19 L2,15 L4,13 V11 L2,9 L4,5 L7,6 L9,5 Z M15.5,12 A3.5,3.5 0 1 1 8.5,12 A3.5,3.5 0 1 1 15.5,12 Z",
            ["globe"]="M22,12 A10,10 0 1 1 2,12 A10,10 0 1 1 22,12 M2,12 H22 M12,2 C6,7 6,17 12,22 C18,17 18,7 12,2",
            ["close"]="M5,5 L19,19 M19,5 L5,19", ["min"]="M4,12 H20", ["max"]="M4,4 H20 V20 H4 Z",
            ["restore"]="M8,8 H20 V20 H8 Z M4,16 V4 H16", ["chev"]="M9,5 L16,12 L9,19", ["down"]="M5,9 L12,16 L19,9",
            ["check"]="M4,12 L9,17 L20,6", ["next"]="M3,12 H21 M14,5 L21,12 L14,19",
            ["refresh"]="M20,4 V10 H14 M20,10 A8.5,8.5 0 0 0 4.5,7 M4,20 V14 H10 M4,14 A8.5,8.5 0 0 0 19.5,17",
            ["chip"]="M5,5 H19 V19 H5 Z M9,9 H15 V15 H9 Z M9,2 V5 M15,2 V5 M9,19 V22 M15,19 V22 M2,9 H5 M2,15 H5 M19,9 H22 M19,15 H22",
            ["folder"]="M2,7 V5 Q2,4 4,4 H10 L13,7 H20 Q22,7 22,9 V18 Q22,20 20,20 H4 Q2,20 2,18 Z M2,10 H22",
            ["pack"]="M3,7 L12,2 L21,7 V17 L12,22 L3,17 Z M3,7 L12,12 L21,7 M12,12 V22 M7.5,4.5 L16.5,9.5",
            ["cloud"]="M7,18 H6 A5,5 0 0 1 5,8 A7,7 0 0 1 18.5,10 A4,4 0 0 1 18,18 H17 M12,11 V21 M8,17 L12,21 L16,17",
            ["download"]="M12,3 V15 M7,10 L12,15 L17,10 M3,15 V19 Q3,21 5,21 H19 Q21,21 21,19 V15",
            ["upload"]="M12,16 V3 M7,8 L12,3 L17,8 M3,15 V19 Q3,21 5,21 H19 Q21,21 21,19 V15",
            ["shield"]="M12,2 Q16,5 21,5 V11 Q21,18 12,22 Q3,18 3,11 V5 Q8,5 12,2 Z M8,12 L11,15 L16,9",
            ["info"]="M22,12 A10,10 0 1 1 2,12 A10,10 0 1 1 22,12 M12,11 V17 M12,7.2 V7.6",
            ["alert"]="M10.4,4 Q12,1 13.6,4 L22,19 Q23,21 20,21 H4 Q1,21 2,19 Z M12,9 V14 M12,17 V17.2",
            ["branch"]="M5,7 A2.5,2.5 0 1 1 5.1,7 M5,7 V17 M5,22 A2.5,2.5 0 1 1 5.1,22 M19,7 A2.5,2.5 0 1 1 19.1,7 M19,7 Q19,13 13,13 Q6,13 5,17",
            ["copy"]="M8,8 H21 V21 H8 Z M4,16 H3 V3 H16 V4", ["list"]="M5,4 H19 V20 H5 Z M9,8 H15 M9,12 H15 M9,16 H13",
            ["power"]="M12,2 V12 M7,5 A9,9 0 1 0 17,5", ["trash"]="M3,6 H21 M6,6 L7,21 H17 L18,6 M9,6 V3 H15 V6 M10,10 V17 M14,10 V17",
            ["switch"]="M3,7 H20 L16,3 M21,17 H4 L8,21", ["play"]="M6,3 L21,12 L6,21 Z",
            ["backup"]="M4,4 H17 L21,8 V20 H3 V4 Z M8,4 V10 H16 V4 M8,20 V14 H16 V20",
            ["filter"]="M3,5 H21 M6,12 H18 M9,19 H15", ["ellipsis"]="M4,12 h.3 M12,12 h.3 M20,12 h.3",
            ["terminal"]="M3,5 L10,12 L3,19 M12,19 H21", ["edit"]="M4,16 L17,3 L21,7 L8,20 L3,21 Z M14,6 L18,10",
            ["layers"]="M2,7 L12,2 L22,7 L12,12 Z M2,12 L12,17 L22,12 M2,17 L12,22 L22,17",
            ["time"]="M22,12 A10,10 0 1 1 2,12 A10,10 0 1 1 22,12 M12,6 V12 L16,14"
        };
        internal static BitmapSource Picture(string key)
        {
            if (!Images.TryGetValue(key, out var bitmap))
            {
                using (var file = Assets.Open("Art." + key))
                {
                    var decoder=BitmapDecoder.Create(file,BitmapCreateOptions.PreservePixelFormat,BitmapCacheOption.OnLoad);
                    bitmap=decoder.Frames.OrderByDescending(frame=>frame.PixelWidth).First();
                    bitmap.Freeze(); Images[key]=bitmap;
                }
            }
            return bitmap;
        }
        internal static SolidColorBrush B(string color)
        {
            if (!Brushes.TryGetValue(color, out var b))
            {
                b = new SolidColorBrush((Color)ColorConverter.ConvertFromString(color));
                b.Freeze(); Brushes.Add(color,b);
            }
            return b;
        }
        private Brush Paint(string name) => (Brush)Root.Resources[name];
        private string L(string russian, string english) => options.Language == "ru" ? russian : english;
        private static T Named<T>(T e, string id, string name = null) where T : FrameworkElement
        {
            AutomationProperties.SetAutomationId(e, id);
            if (!string.IsNullOrEmpty(name)) AutomationProperties.SetName(e, name);
            return e;
        }
        private static T Marg<T>(T e, double left=0, double top=0, double right=0, double bottom=0) where T : FrameworkElement
        {
            e.Margin = new Thickness(left,top,right,bottom); return e;
        }
        private static T Center<T>(T e) where T : FrameworkElement { e.VerticalAlignment = VerticalAlignment.Center; return e; }
        private static TextBlock Text(string text, double size=14, string color=Snow, bool bold=false, bool wrap=false)
        {
            var label = new TextBlock { Text=text??"", FontSize=size, Foreground=B(color),
                FontWeight=bold ? FontWeights.SemiBold : FontWeights.Normal,
                TextTrimming=wrap ? TextTrimming.None : TextTrimming.CharacterEllipsis,
                TextWrapping=wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, VerticalAlignment=VerticalAlignment.Center };
            if (!wrap && text != null && text.Length > 23) label.ToolTip = text;
            return label;
        }
        private static FrameworkElement Icon(string name, double size=18, string color=Light, double stroke=1.8)
        {
            var art = new Canvas { Width=24, Height=24 };
            art.Children.Add(new Path { Stroke=B(color), StrokeThickness=stroke, Data=Geometry.Parse(Icons[name]),
                StrokeLineJoin=PenLineJoin.Round, StrokeStartLineCap=PenLineCap.Round, StrokeEndLineCap=PenLineCap.Round });
            return new Viewbox { Width=size, Height=size, Child=art, VerticalAlignment=VerticalAlignment.Center, HorizontalAlignment=HorizontalAlignment.Center, IsHitTestVisible=false };
        }
        private static Border Cover(string id, double size)
        {
            string image = System.Reflection.Assembly.GetExecutingAssembly().GetManifestResourceInfo("Art."+id+".jpg") == null ? "garage.ico" : id+".jpg";
            var fill = new ImageBrush(Picture(image)) { Stretch=Stretch.UniformToFill };
            return Center(new Border { Width=size, Height=size, CornerRadius=new CornerRadius(size*.20), BorderBrush=B("#34FFFFFF"),
                BorderThickness=new Thickness(1), Background=fill, HorizontalAlignment=HorizontalAlignment.Center });
        }
        private static GridLength Part(string spec)
        {
            if (spec=="a") return GridLength.Auto;
            var star=spec.EndsWith("*",StringComparison.Ordinal);
            return new GridLength(spec=="*"?1:double.Parse(spec.TrimEnd('*'),CultureInfo.InvariantCulture),star?GridUnitType.Star:GridUnitType.Pixel);
        }
        private static Grid Layout(bool columns, string spans, params UIElement[] children)
        {
            var g = new Grid();
            var pieces = spans.Split(' ');
            for (int i=0;i<pieces.Length;i++)
            {
                if (columns) g.ColumnDefinitions.Add(new ColumnDefinition{ Width=Part(pieces[i]) });
                else g.RowDefinitions.Add(new RowDefinition{ Height=Part(pieces[i]) });
                if (i>=children.Length || children[i]==null) continue;
                if (columns) Grid.SetColumn(children[i],i); else Grid.SetRow(children[i],i);
                g.Children.Add(children[i]);
            }
            return g;
        }
        private static Grid Cols(string spans, params UIElement[] children) => Layout(true,spans,children);
        private static Grid Rows(string spans, params UIElement[] children) => Layout(false,spans,children);
        private static StackPanel Stack(Flow flow, params UIElement[] children)
        {
            var group = new StackPanel { Orientation=flow };
            foreach (var c in children) if (c!=null) group.Children.Add(c);
            return group;
        }
        private static StackPanel H(params UIElement[] kids) => Center(Stack(Flow.Horizontal,kids));
        private static StackPanel V(params UIElement[] kids) => Stack(Flow.Vertical,kids);
        private static Border Rule() => new Border { Background=B(Line), Height=1 };
        private static ScrollViewer Scroll(UIElement child) => new ScrollViewer { Content=child, VerticalScrollBarVisibility=ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility=ScrollBarVisibility.Disabled, PanningMode=PanningMode.VerticalOnly, Focusable=false, CanContentScroll=false };
        private static Border Capsule(UIElement content, string background=Tint, double h=27, string line=Line, double pad=9) =>
            Center(new Border { Child=content, Height=h, Padding=new Thickness(pad,0,pad,0), BorderBrush=B(line), BorderThickness=new Thickness(1),
                CornerRadius=new CornerRadius(h/2), Background=B(background), HorizontalAlignment=HorizontalAlignment.Left });
        private static Ellipse Dot(string color, double size=7) => Center(new Ellipse { Width=size,Height=size,Fill=B(color) });
        private GlassPanel Panel(UIElement child, double pad=0)
        {
            var panel = new GlassPanel(scene) { Child=child, CornerRadius=new CornerRadius(21), BorderThickness=new Thickness(1),
                BorderBrush=Paint("GlassLine"), Background=Paint("GlassSurface"), Padding=new Thickness(pad) };
            return panel;
        }
        private T Prepare<T>(T control, string id, string label, UIElement content, Action pressed, string style="plain", double height=36) where T: ButtonBase
        {
            control.Style=(Style)Root.Resources["Press"];
            control.Content=content; control.Padding=new Thickness(10,0,10,0);
            Named(control,id,label);
            if (height>0) control.Height=height;
            if (style=="main") { control.Background=Paint("Amber"); control.BorderBrush=B("#66FFF2C5"); }
            if (style=="soft") { control.Background=B(Tint); control.BorderBrush=B(Line); }
            if (style=="danger") { control.Background=B("#29FF776B"); control.BorderBrush=B("#66FF897D"); }
            if (style=="active") { control.Background=B("#24FFFFFF"); control.BorderBrush=B("#2DFFFFFF"); }
            if (pressed!=null) control.Click+=(_,__)=>pressed();
            return control;
        }
        private Button Btn(string id, string label, string icon, Action pressed, string style="plain", double height=36,
            string color=null, double font=14, bool trailing=false)
        {
            var fg=color??(style=="main"?Ink:style=="danger"?Red:Snow);
            var caption=Text(label,font,fg,true);
            var figure=icon==null?null:Icon(icon,font+3,fg,style=="main"?2.2:1.8);
            var content=figure==null?(UIElement)caption:trailing?H(caption,Marg(figure,10)):H(Marg(figure,0,0,8),caption);
            return Prepare(new Button(),id,label,content,pressed,style,height);
        }
        private Button Tool(string id, string label, string icon, Action pressed, double size=36, double glyph=18, string color=Light)
        {
            var b=Prepare(new Button(),id,label,Icon(icon,glyph,color),pressed,"plain",size);
            b.Width=size; b.ToolTip=label; b.Padding=new Thickness(0);
            return b;
        }
        private static Border CheckMark(bool yes)
        {
            return Center(new Border { Width=21,Height=21,BorderThickness=new Thickness(1.3),BorderBrush=B(yes?Sun:"#7993A4B7"),
                CornerRadius=new CornerRadius(6),Background=B(yes?Sun:"#3012202B"),Child=yes?Icon("check",16,Ink,3.2):null });
        }
        private CheckBox Toggle(string id, string label, bool initial, Action<bool> changed)
        {
            var track = new Border { Height=23, Width=41, CornerRadius=new CornerRadius(12),Padding=new Thickness(3) };
            void ShowState(bool on)
            {
                track.Background=B(on?Sun:"#526577");
                track.Child=new Ellipse { Fill=B(on?"#251D13":Snow), Width=17,Height=17,HorizontalAlignment=on?HorizontalAlignment.Right:HorizontalAlignment.Left };
            }
            var toggle = Prepare(new CheckBox { IsChecked=initial },id,label,track,null,"plain",32);
            toggle.Width=48;toggle.Padding=new Thickness(0);toggle.ToolTip=label;
            ShowState(initial);
            toggle.Checked+=(_,__)=>{ ShowState(true); changed(true); };
            toggle.Unchecked+=(_,__)=>{ ShowState(false); changed(false); };
            return toggle;
        }
        private static Border Message(string text, string icon="info", string color=Light) =>
            new Border { Padding=new Thickness(14,12,14,12), BorderThickness=new Thickness(1), BorderBrush=B(Line), Background=B(Tint),
                CornerRadius=new CornerRadius(12), Child=Cols("a *",Marg(Icon(icon,18,color),0,0,11),Text(text,13.5,color,false,true)) };
    }
}
