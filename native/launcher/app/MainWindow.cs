using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using System.Windows.Threading;

namespace Dominion.Update
{
    /// The one window: what is new on the left, the state and the one big button below. The look is the game's own (scripts/ui_theme.gd).
    class MainWindow : Window
    {
        enum Mode { Looking, Install, Update, Working, Play, Playing, Nothing, Failed }

        readonly Home _home;
        readonly ISource _source;
        readonly string[] _args;
        readonly bool _renewed;
        List<Release> _releases = new List<Release>();
        Release _newest;
        Updater _updater;
        Plan _plan;
        CancellationTokenSource _stop;
        Mode _mode;
        bool _behind;                       // an update is out and not installed: the game is not started until it is
        DateTime _looked;                   // when the list of versions was last asked for
        static readonly TimeSpan Fresh = TimeSpan.FromMinutes(5);

        // ------------------------------------------------------------ the look
        static Color C(string hex) { return (Color)ColorConverter.ConvertFromString(hex); }
        static Brush B(string hex) { var b = new SolidColorBrush(C(hex)); b.Freeze(); return b; }
        static readonly Brush Gold = B("#DCB158"), Bright = B("#F6F4EC"), Text = B("#D9DBD5"), Muted = B("#9EA9A6"), Edge = B("#3B4645"), Ink = B("#0B0E0F"), Bad = B("#F0826A");
        static readonly FontFamily Head = new FontFamily(new Uri("pack://application:,,,/DOMINION-Launcher;component/"), "./fonts/#Barlow Condensed");
        static readonly FontFamily Body = new FontFamily(new Uri("pack://application:,,,/DOMINION-Launcher;component/"), "./fonts/#Fira Sans");

        readonly StackPanel _news = new StackPanel { Margin = new Thickness(0, 0, 18, 44) };
        readonly TextBlock _title = Line(17, Bright), _detail = Line(13, Muted), _right = Line(13, Muted);
        readonly Grid _bar = new Grid { Height = 4, Background = B("#2B3435"), Margin = new Thickness(0, 9, 0, 0), Visibility = Visibility.Hidden };
        readonly Rectangle _fill = new Rectangle { Fill = Gold, HorizontalAlignment = HorizontalAlignment.Left, Width = 0 };
        readonly Button _main = new Button(), _second = new Button();
        readonly TextBlock _mainText = new TextBlock { FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 27 };
        readonly Popup _settings;
        readonly Button _check;
        readonly Speed _speed = new Speed();

        static TextBlock Line(double size, Brush colour)
        {
            return new TextBlock { FontFamily = Body, FontSize = size, Foreground = colour, TextTrimming = TextTrimming.CharacterEllipsis };
        }

        public MainWindow(Home home, ISource source, string[] args, bool renewed)
        {
            _home = home; _source = source; _args = args; _renewed = renewed;
            Title = "DOMINION Launcher";
            Width = 1080; Height = 676;
            WindowStyle = WindowStyle.None;
            ResizeMode = ResizeMode.CanMinimize;
            WindowStartupLocation = WindowStartupLocation.CenterScreen;
            Background = Ink;
            UseLayoutRounding = true;
            TextOptions.SetTextFormattingMode(this, TextFormattingMode.Ideal);
            Icon = BitmapFrame.Create(new Uri("pack://application:,,,/DOMINION-Launcher;component/dominion.ico"));

            var root = new Grid();
            root.Children.Add(new Image { Source = new BitmapImage(new Uri("pack://application:,,,/DOMINION-Launcher;component/art.jpg")), Stretch = Stretch.UniformToFill });
            root.Children.Add(new Rectangle { Fill = new LinearGradientBrush(new GradientStopCollection { new GradientStop(C("#E60B0E0F"), 0), new GradientStop(C("#C00B0E0F"), 0.36), new GradientStop(C("#000B0E0F"), 0.62) }, new Point(0, 0), new Point(1, 0)), IsHitTestVisible = false });
            root.Children.Add(new Rectangle { Stroke = Edge, StrokeThickness = 1, IsHitTestVisible = false });

            // The strip above: drag the window by it.
            var strip = new Grid { Height = 40, VerticalAlignment = VerticalAlignment.Top, Background = new LinearGradientBrush(C("#D90B0E0F"), C("#990B0E0F"), 90) };
            strip.MouseLeftButtonDown += (s, e) => { if (e.ButtonState == MouseButtonState.Pressed) DragMove(); };
            var keys = new StackPanel { Orientation = Orientation.Horizontal, HorizontalAlignment = HorizontalAlignment.Right };
            var gear = Glyph("Settings", new TextBlock { Text = "SETTINGS", FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 15 }, 86);
            keys.Children.Add(gear);
            var low = Glyph("Minimise", new System.Windows.Shapes.Path { Data = Geometry.Parse("M0,5 H11"), StrokeThickness = 1.8 }, 44);
            low.Click += (s, e) => WindowState = WindowState.Minimized;
            var close = Glyph("Close", new System.Windows.Shapes.Path { Data = Geometry.Parse("M0,0 L11,11 M11,0 L0,11"), StrokeThickness = 1.8 }, 44);
            close.Click += (s, e) => Close();
            keys.Children.Add(low); keys.Children.Add(close);
            strip.Children.Add(keys);

            // The left: name and news.
            var left = new Grid { Width = 430, HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(40, 34, 0, 122) };
            left.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            left.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            left.RowDefinitions.Add(new RowDefinition());
            left.Children.Add(new TextBlock { Text = "DOMINION", FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 62, Foreground = Gold });
            var what = new TextBlock { Text = "WHAT IS NEW", FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 17, Foreground = Muted, Margin = new Thickness(0, 6, 0, 8) };
            Grid.SetRow(what, 1); left.Children.Add(what);
            var scroll = new ScrollViewer { Content = _news, VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Focusable = false };
            // The last line fades out rather than being cut through.
            scroll.OpacityMask = new LinearGradientBrush(new GradientStopCollection { new GradientStop(Colors.White, 0), new GradientStop(Colors.White, 0.9), new GradientStop(Colors.Transparent, 1) }, new Point(0, 0), new Point(0, 1));
            scroll.Resources[typeof(ScrollBar)] = SlimBar();
            Grid.SetRow(scroll, 2); left.Children.Add(scroll);

            // Below: the state, the bar, the button.
            var foot = new Grid { Height = 104, VerticalAlignment = VerticalAlignment.Bottom, Background = B("#F0141A1B") };
            foot.ColumnDefinitions.Add(new ColumnDefinition());
            foot.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            foot.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(278) });
            var edge = new Rectangle { Height = 1, Fill = Edge, VerticalAlignment = VerticalAlignment.Top };
            Grid.SetColumnSpan(edge, 3); foot.Children.Add(edge);
            var state = new StackPanel { VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(40, 0, 24, 0) };
            state.Children.Add(_title);
            var row = new DockPanel { Margin = new Thickness(0, 4, 0, 0) };
            DockPanel.SetDock(_right, Dock.Right); _right.Margin = new Thickness(16, 0, 0, 0);
            row.Children.Add(_right); row.Children.Add(_detail);
            state.Children.Add(row);
            _bar.Children.Add(_fill);
            state.Children.Add(_bar);
            foot.Children.Add(state);
            Plate(_second, false); _second.Height = 40; _second.MinWidth = 108; _second.VerticalAlignment = VerticalAlignment.Center;
            _second.Visibility = Visibility.Collapsed;
            _second.Click += (s, e) => { if (_mode == Mode.Working) { if (_stop != null) _stop.Cancel(); } else Play(); };
            Grid.SetColumn(_second, 1); foot.Children.Add(_second);
            Plate(_main, true); _main.Content = _mainText; _main.Margin = new Thickness(18, 20, 28, 20);
            _main.Click += (s, e) => Main();
            Grid.SetColumn(_main, 2); foot.Children.Add(_main);

            // Settings.
            var list = new StackPanel { Margin = new Thickness(18, 14, 18, 16), Width = 330 };
            list.Children.Add(new TextBlock { Text = "SETTINGS", FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 18, Foreground = Gold, Margin = new Thickness(0, 0, 0, 6) });
            list.Children.Add(Tick("Update by itself when the launcher opens", "", () => _home.Settings.updateByItself, v => _home.Settings.updateByItself = v));
            list.Children.Add(Tick("Keep the launcher open while playing", "", () => _home.Settings.stayOpen, v => _home.Settings.stayOpen = v));
            list.Children.Add(Tick("Get test versions", "Newer, and less tried. Saves may not go back.", () => _home.Settings.tests, v => { _home.Settings.tests = v; if (_mode != Mode.Working && _mode != Mode.Looking) Look(); }));
            _check = Wide("CHECK THE GAME FILES"); _check.Click += (s, e) => { _settings.IsOpen = false; Check(); };
            var where = Wide("OPEN THE GAME FOLDER"); where.Click += (s, e) => { _settings.IsOpen = false; if (Directory.Exists(_home.Folder)) Process.Start("explorer.exe", "\"" + _home.Folder + "\""); };
            list.Children.Add(_check); list.Children.Add(where);
            var about = Line(12, Muted); about.Text = "Launcher " + Home.Version; about.Margin = new Thickness(0, 12, 0, 0); list.Children.Add(about);
            _settings = new Popup { PlacementTarget = gear, Placement = PlacementMode.Bottom, StaysOpen = false, AllowsTransparency = true, HorizontalOffset = -200, Child = new Border { Background = B("#FA191F20"), BorderBrush = Edge, BorderThickness = new Thickness(1), Child = list } };
            gear.Click += (s, e) => { _check.IsEnabled = _mode != Mode.Working && _mode != Mode.Looking && _mode != Mode.Playing && _newest != null; _settings.IsOpen = true; };

            root.Children.Add(left); root.Children.Add(foot); root.Children.Add(strip); root.Children.Add(_settings);
            Content = root;
            Show(Mode.Looking, "Looking for updates", "");
            Loaded += (s, e) => { if (_source != null) Look(); };
        }

        // ------------------------------------------------------------ parts
        static ControlTemplate Flat(Brush over)
        {
            var t = new ControlTemplate(typeof(Button));
            var b = new FrameworkElementFactory(typeof(Border), "plate");
            b.SetValue(Border.BackgroundProperty, new TemplateBindingExtension(BackgroundProperty));
            b.SetValue(Border.BorderBrushProperty, new TemplateBindingExtension(BorderBrushProperty));
            b.SetValue(Border.BorderThicknessProperty, new TemplateBindingExtension(BorderThicknessProperty));
            var c = new FrameworkElementFactory(typeof(ContentPresenter));
            c.SetValue(HorizontalAlignmentProperty, HorizontalAlignment.Center);
            c.SetValue(VerticalAlignmentProperty, VerticalAlignment.Center);
            c.SetValue(MarginProperty, new TemplateBindingExtension(PaddingProperty));
            b.AppendChild(c);
            t.VisualTree = b;
            var on = new Trigger { Property = IsMouseOverProperty, Value = true }; on.Setters.Add(new Setter(Border.BackgroundProperty, over, "plate")); t.Triggers.Add(on);
            var key = new Trigger { Property = IsKeyboardFocusedProperty, Value = true }; key.Setters.Add(new Setter(Border.BorderBrushProperty, Bright, "plate")); t.Triggers.Add(key);
            var off = new Trigger { Property = IsEnabledProperty, Value = false }; off.Setters.Add(new Setter(OpacityProperty, 0.45)); t.Triggers.Add(off);
            return t;
        }

        static void Plate(Button b, bool main)
        {
            b.Template = Flat(main ? B("#EBC673") : B("#364142"));
            b.Background = main ? Gold : B("#2B3435");
            b.Foreground = main ? Ink : Text;
            b.BorderBrush = main ? Gold : Edge;
            b.BorderThickness = new Thickness(1);
            b.Cursor = Cursors.Hand;
            b.FocusVisualStyle = null;
            if (!main) { b.FontFamily = Head; b.FontWeight = FontWeights.SemiBold; b.FontSize = 17; b.Padding = new Thickness(14, 0, 14, 1); }
        }

        static Button Glyph(string name, FrameworkElement what, double width)
        {
            var b = new Button { Width = width, Height = 40, Content = what, ToolTip = name, Background = Brushes.Transparent, BorderThickness = new Thickness(1), BorderBrush = Brushes.Transparent, Template = Flat(B("#50FFFFFF")), FocusVisualStyle = null };
            System.Windows.Automation.AutomationProperties.SetName(b, name);
            if (what is Shape) ((Shape)what).Stroke = Bright; else ((TextBlock)what).Foreground = Bright;
            what.Effect = new DropShadowEffect { BlurRadius = 5, ShadowDepth = 0, Opacity = 0.9 };
            return b;
        }

        static Button Wide(string text)
        {
            var b = new Button { Content = text, Height = 34, Margin = new Thickness(0, 10, 0, 0) };
            Plate(b, false); b.FontSize = 15;
            return b;
        }

        FrameworkElement Tick(string text, string more, Func<bool> get, Action<bool> set)
        {
            var words = new StackPanel { Margin = new Thickness(6, 0, 0, 0) };
            var a = Line(14, Text); a.Text = text; words.Children.Add(a);
            if (more != "") { var m = Line(12, Muted); m.Text = more; words.Children.Add(m); }
            var c = new CheckBox { Content = words, IsChecked = get(), Margin = new Thickness(0, 5, 0, 5), Cursor = Cursors.Hand, Template = Box(), FocusVisualStyle = null };
            c.Click += (s, e) => { set(c.IsChecked == true); _home.Save(); };
            return c;
        }

        /// A dark box that fills with gold.
        static ControlTemplate Box()
        {
            var t = new ControlTemplate(typeof(CheckBox));
            var row = new FrameworkElementFactory(typeof(DockPanel)); row.SetValue(Panel.BackgroundProperty, Brushes.Transparent);
            var b = new FrameworkElementFactory(typeof(Border), "box");
            b.SetValue(DockPanel.DockProperty, Dock.Left); b.SetValue(WidthProperty, 16.0); b.SetValue(HeightProperty, 16.0);
            b.SetValue(VerticalAlignmentProperty, VerticalAlignment.Top); b.SetValue(MarginProperty, new Thickness(0, 1, 4, 0));
            b.SetValue(Border.BackgroundProperty, Ink); b.SetValue(Border.BorderBrushProperty, B("#56615F")); b.SetValue(Border.BorderThicknessProperty, new Thickness(1));
            var v = new FrameworkElementFactory(typeof(System.Windows.Shapes.Path), "mark");
            v.SetValue(System.Windows.Shapes.Path.DataProperty, Geometry.Parse("M3,7 L6,10 L11,4")); v.SetValue(Shape.StrokeProperty, Ink); v.SetValue(Shape.StrokeThicknessProperty, 2.0);
            v.SetValue(VisibilityProperty, Visibility.Hidden);
            b.AppendChild(v); row.AppendChild(b); row.AppendChild(new FrameworkElementFactory(typeof(ContentPresenter)));
            t.VisualTree = row;
            var on = new Trigger { Property = ToggleButton.IsCheckedProperty, Value = true };
            on.Setters.Add(new Setter(Border.BackgroundProperty, Gold, "box")); on.Setters.Add(new Setter(Border.BorderBrushProperty, Gold, "box")); on.Setters.Add(new Setter(VisibilityProperty, Visibility.Visible, "mark"));
            t.Triggers.Add(on);
            var key = new Trigger { Property = IsKeyboardFocusedProperty, Value = true }; key.Setters.Add(new Setter(Border.BorderBrushProperty, Bright, "box")); t.Triggers.Add(key);
            return t;
        }

        static Style SlimBar()
        {
            var thumb = new ControlTemplate(typeof(Thumb));
            var r = new FrameworkElementFactory(typeof(Rectangle)); r.SetValue(Shape.FillProperty, B("#56615F")); thumb.VisualTree = r;
            var t = new ControlTemplate(typeof(ScrollBar));
            var g = new FrameworkElementFactory(typeof(Grid)); g.SetValue(Panel.BackgroundProperty, B("#30FFFFFF"));
            var track = new FrameworkElementFactory(typeof(Track), "PART_Track");
            track.SetValue(Track.IsDirectionReversedProperty, true);
            g.AppendChild(track); t.VisualTree = g;
            var s = new Style(typeof(ScrollBar));
            s.Setters.Add(new Setter(WidthProperty, 4.0)); s.Setters.Add(new Setter(MinWidthProperty, 4.0));
            s.Setters.Add(new Setter(TemplateProperty, t));
            // (a Track takes its Thumb as a property, which a factory cannot give; it is set when the bar appears)
            s.Setters.Add(new EventSetter(LoadedEvent, new RoutedEventHandler((o, e) =>
            {
                var k = ((ScrollBar)o).Template.FindName("PART_Track", (ScrollBar)o) as Track;
                if (k != null && k.Thumb == null) k.Thumb = new Thumb { Template = thumb };
            })));
            return s;
        }

        void ShowNews()
        {
            _news.Children.Clear();
            foreach (var r in _releases.Where(x => !x.Test || _home.Settings.tests).OrderByDescending(x => x.Date).Take(6))
            {
                var h = new TextBlock { FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 24, Foreground = Bright, Margin = new Thickness(0, _news.Children.Count == 0 ? 0 : 20, 0, 4) };
                h.Inlines.Add(r.Version + (r.Test ? " TEST" : ""));
                h.Inlines.Add(new Run("   " + r.Date.ToLocalTime().ToString("d MMMM yyyy", System.Globalization.CultureInfo.InvariantCulture)) { FontFamily = Body, FontSize = 12, FontWeight = FontWeights.Normal, Foreground = Muted });
                _news.Children.Add(h);
                foreach (var raw in r.Notes.Replace("\r", "").Split('\n'))
                {
                    var l = raw.Trim();
                    if (l == "" || l.StartsWith("**Install") || l.StartsWith("<!--")) continue;
                    if (l.StartsWith("#"))
                    {
                        var t = l.TrimStart('#', ' ');
                        if (!t.Equals("What is new", StringComparison.OrdinalIgnoreCase)) _news.Children.Add(new TextBlock { Text = t.ToUpperInvariant(), FontFamily = Head, FontWeight = FontWeights.SemiBold, FontSize = 15, Foreground = Gold, Margin = new Thickness(0, 10, 0, 3) });
                        continue;
                    }
                    bool dot = l.StartsWith("- ") || l.StartsWith("* ");
                    var p = Line(13.5, Text); p.TextTrimming = TextTrimming.None; p.TextWrapping = TextWrapping.Wrap; p.LineHeight = 19;
                    Rich(p, dot ? l.Substring(2) : l);
                    if (!dot) { p.Margin = new Thickness(0, 2, 0, 4); _news.Children.Add(p); continue; }
                    var d = new DockPanel { Margin = new Thickness(0, 2, 0, 3) };
                    var mark = new Rectangle { Width = 5, Height = 5, Fill = Gold, VerticalAlignment = VerticalAlignment.Top, Margin = new Thickness(0, 7, 10, 0) };
                    DockPanel.SetDock(mark, Dock.Left);
                    d.Children.Add(mark); d.Children.Add(p); _news.Children.Add(d);
                }
            }
            if (_news.Children.Count == 0) { var n = Line(13.5, Muted); n.Text = "The news of each version appears here once there is a connection."; n.TextWrapping = TextWrapping.Wrap; _news.Children.Add(n); }
        }

        static void Rich(TextBlock p, string text)
        {
            text = Regex.Replace(text, @"\[([^\]]+)\]\([^)]*\)", "$1").Replace("`", "");
            var parts = Regex.Split(text, @"\*\*");
            for (int i = 0; i < parts.Length; i++) if (parts[i] != "") p.Inlines.Add(new Run(parts[i]) { FontWeight = i % 2 == 1 ? FontWeights.SemiBold : FontWeights.Normal, Foreground = i % 2 == 1 ? Bright : Text });
        }

        // ------------------------------------------------------------ what is shown
        void Show(Mode mode, string title, string detail, bool bad = false)
        {
            _mode = mode;
            bool game = _home.GameVersion() != null;
            _title.Text = title; _title.Foreground = bad ? Bad : Bright;
            _detail.Text = detail; _detail.ToolTip = detail == "" ? null : detail;
            _right.Text = game && mode != Mode.Working ? "Installed: " + _home.GameVersion() : "";
            _bar.Visibility = mode == Mode.Working ? Visibility.Visible : Visibility.Hidden;
            _fill.Width = 0;
            _mainText.Text = mode == Mode.Install ? "INSTALL" : mode == Mode.Update ? "UPDATE" : mode == Mode.Playing ? "PLAYING" : mode == Mode.Looking ? "PLAY" : mode == Mode.Working ? "PLAY" : mode == Mode.Play ? "PLAY" : "TRY AGAIN";
            _main.IsEnabled = mode != Mode.Working && mode != Mode.Playing && mode != Mode.Looking;
            // After something failed the game can still be played, but never past an update that is out.
            _second.Visibility = mode == Mode.Working || (game && !_behind && mode == Mode.Failed) ? Visibility.Visible : Visibility.Collapsed;
            _second.Content = mode == Mode.Working ? "CANCEL" : "PLAY " + _home.GameVersion();
            System.Windows.Automation.AutomationProperties.SetName(_main, _mainText.Text);      // (for screen readers, and check.ps1)
            System.Windows.Automation.AutomationProperties.SetName(_second, (string)_second.Content);
            _second.IsEnabled = _second.Visibility == Visibility.Visible;    // (a hidden button can still be pressed by accessibility tools)
        }

        void Say(Progress p)
        {
            double part = p.Total > 0 ? Math.Min(1, (double)p.Done / p.Total) : 0;
            _fill.Width = _bar.ActualWidth * part;
            _right.Text = "";
            switch (p.Stage)
            {
                case Stage.Comparing: _detail.Text = "Comparing with the files that are here"; break;
                case Stage.Copying: _detail.Text = "Taking over what has not changed"; break;
                case Stage.Checking: _detail.Text = "Checking every file"; break;
                case Stage.Finishing: _detail.Text = "Putting the new files in place"; _fill.Width = _bar.ActualWidth; _second.IsEnabled = false; break;
                case Stage.Downloading:
                    _detail.Text = Words.Size(p.Done) + " of " + Words.Size(p.Total);
                    double s = _speed.Of(p.Done);
                    if (s > 0) _right.Text = Words.Size((long)s) + "/s,  " + Words.Time((p.Total - p.Done) / s) + " left";
                    break;
            }
        }

        /// The speed over the last few seconds.
        class Speed
        {
            readonly Queue<KeyValuePair<double, long>> _q = new Queue<KeyValuePair<double, long>>();
            readonly Stopwatch _t = Stopwatch.StartNew();
            public void Clear() { _q.Clear(); }
            public double Of(long done)
            {
                double now = _t.Elapsed.TotalSeconds;
                _q.Enqueue(new KeyValuePair<double, long>(now, done));
                while (_q.Count > 2 && now - _q.Peek().Key > 6) _q.Dequeue();
                double span = now - _q.Peek().Key;
                return span < 1 ? 0 : Math.Max(0, (done - _q.Peek().Value) / span);
            }
        }

        // ------------------------------------------------------------ what happens
        /// `play`: the player pressed PLAY, and the game starts if there is nothing newer.
        async void Look(bool play = false)
        {
            _behind = false;
            Show(Mode.Looking, "Looking for updates", "");
            try
            {
                bool tests = _home.Settings.tests;
                _releases = await Task.Run(() => _source.Releases());
                ShowNews();
                _newest = SourceTools.Newest(_releases, tests);
                var git = _source as GitHubSource;
                if (git != null && git.FromCache) { Offline("GitHub did not answer. The launcher will look again next time.", play); return; }
                _looked = DateTime.UtcNow;
                if (_newest != null && !_renewed && await Renew()) return;
                string have = _home.GameVersion();
                if (_newest == null)
                {
                    if (have != null) Ready("No version with small updates has been published yet.", play);
                    else Show(Mode.Nothing, "There is no version to install yet", "Try again later.");
                    return;
                }
                _updater = new Updater(_home.Folder, _source);
                string tag = _updater.InstalledTag(Home.Game);
                int older = have == null ? -1 : Versions.Compare(have, _newest.Version);
                // Of the same version: the final one replaces a test. A game newer than the newest release is left alone.
                if (have != null && (older > 0 || (older == 0 && (tag == null || tag == _newest.Tag)))) { Ready("The game is up to date.", play); return; }
                _behind = have != null;


                if (have == null)
                {
                    var info = await Task.Run(() => Json.Read<UpdateInfo>(_source.Get(_newest, "update.json", CancellationToken.None)));
                    Show(Mode.Install, "DOMINION " + _newest.Version + " is ready to install", Words.Size(info.PackSize) + " to download, " + Words.Size(info.Size) + " on the disk. Later updates are small.");
                    return;
                }
                Show(Mode.Looking, "Version " + _newest.Version + " is out", "Comparing with the files that are here");
                _plan = await Task.Run(() => _updater.Prepare(_newest, false, _home.Older, CancellationToken.None));
                if (_home.Settings.updateByItself && _home.Running() == null) { Work(false); return; }
                Show(Mode.Update, "Update to " + _newest.Version + " to play", Words.Size(_plan.Download) + " to download. Your saves stay as they are.");
            }
            catch (Exception e)
            {
                _home.Log("LOOK " + e);
                bool line = e is WebException || e is IOException;
                if (_behind) Show(Mode.Failed, "The update to " + _newest.Version + " could not be downloaded", line ? "It is needed to play. Check the connection and try again." : e.Message, true);
                else if (line) Offline("There is no connection to the update server.", play); else Show(Mode.Failed, "The launcher could not look for updates", e.Message, true);
            }
        }

        /// Without a connection nobody can know of an update, so the game that is here can be played.
        void Offline(string why, bool play)
        {
            if (_releases.Count == 0) ShowNews();
            if (_home.GameVersion() != null) Ready(why, play); else Show(Mode.Failed, "There is no connection", "The game is downloaded once. Connect to the internet and try again.", true);
        }

        void Ready(string why, bool play = false)
        {
            var open = _home.Running();
            Show(open != null ? Mode.Playing : Mode.Play, open != null ? "DOMINION is running" : "Ready to play", why);
            if (open != null) Watch(open); else if (play) Play();
        }

        void Main()
        {
            switch (_mode)
            {
                case Mode.Install: case Mode.Update: Work(false); break;
                // A launcher that has stood open for a while looks again first: an update may have come out since.
                case Mode.Play: if (DateTime.UtcNow - _looked > Fresh) Look(true); else Play(); break;
                case Mode.Nothing: case Mode.Failed: _plan = null; Look(); break;
            }
        }

        void Check() { _plan = null; Work(true); }

        async void Work(bool check)
        {
            if (_newest == null) return;
            if (_updater == null) _updater = new Updater(_home.Folder, _source);
            bool first = _home.GameVersion() == null;
            Show(Mode.Working, check ? "Checking the game files" : (first ? "Installing DOMINION " : "Updating to ") + _newest.Version, "");
            _speed.Clear();
            Progress last = null;
            _updater.Report = p => Volatile.Write(ref last, p);
            // The engine reports far more often than anyone can see; the window looks ten times a second.
            var clock = new DispatcherTimer(TimeSpan.FromMilliseconds(100), DispatcherPriority.Normal, (s, e) => { var p = Volatile.Read(ref last); if (p != null && _mode == Mode.Working) Say(p); }, Dispatcher);
            _stop = new CancellationTokenSource();
            var stop = _stop.Token;
            try
            {
                var target = _newest;
                var plan = _plan;
                bool wrong = false;
                await Task.Run(() =>
                {
                    if (plan == null) plan = _updater.Prepare(target, check, _home.Older, stop);
                    wrong = plan.Files.Count > 0;
                    _updater.Install(target, plan, stop);
                    _home.TellWindows(target.Version);
                    _home.Log("INSTALLED " + target.Tag + ", downloaded " + Words.Size(plan.Download));
                });
                clock.Stop();
                _behind = false;
                Ready(check ? (wrong ? "The files that were wrong have been mended." : "Every file is as it should be.") : first ? "The game is installed." : "The game is up to date.");
            }
            catch (OperationCanceledException)
            {
                clock.Stop();
                if (check && !_behind && !first) Ready("The check was stopped.");
                else Show(first ? Mode.Install : Mode.Update, first ? "Stopped" : "Update to " + _newest.Version + " to play", "Stopped. What has arrived is kept; it goes on from there.");
            }
            catch (Exception e)
            {
                clock.Stop();
                _home.Log("WORK " + e);
                Show(Mode.Failed, e is GameOpenException ? "The game is open" : check ? "The check did not finish" : "The update did not finish", e is GameOpenException ? "Close DOMINION and try again. What has arrived is kept." : e.Message, true);
            }
            finally { _plan = null; _stop = null; }
        }

        void Play()
        {
            try
            {
                var p = _home.Play();
                if (!_home.Settings.stayOpen) { Close(); return; }
                Show(Mode.Playing, "DOMINION is running", "");
                WindowState = WindowState.Minimized;
                Watch(p);
            }
            catch (Exception e) { _home.Log("PLAY " + e); Show(Mode.Failed, "The game did not start", e.Message, true); }
        }

        async void Watch(Process p)
        {
            try { await Task.Run(() => p.WaitForExit()); } catch (Exception) { }
            if (_mode != Mode.Playing) return;
            if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
            Look();
        }

        /// A newer launcher takes the place of this one and starts. True = it did, and this one ends.
        async Task<bool> Renew()
        {
            string self = Home.Self, fresh = self + ".new", old = self + ".old";
            try
            {
                var info = await Task.Run(() => Json.Read<UpdateInfo>(_source.Get(_newest, "update.json", CancellationToken.None)));
                if (info.Launcher == null || Versions.Compare(info.Launcher.Version, Home.Version) <= 0 || !_newest.Files.ContainsKey("DOMINION-Launcher.exe")) return false;
                Show(Mode.Looking, "Updating the launcher", ""); _main.IsEnabled = false;
                await Task.Run(() =>
                {
                    File.WriteAllBytes(fresh, _source.Get(_newest, "DOMINION-Launcher.exe", CancellationToken.None));
                    if (Sha.OfFile(fresh) != info.Launcher.Sha256) throw new IOException("The new launcher arrived damaged.");
                    if (File.Exists(old)) File.Delete(old);
                    File.Move(self, old);
                    try { File.Move(fresh, self); } catch (Exception) { File.Move(old, self); throw; }
                });
                _home.Log("LAUNCHER " + info.Launcher.Version);
                Process.Start(self, string.Join(" ", _args.Select(a => "\"" + a + "\"").Concat(new[] { "--renewed" })));
                Close();
                return true;
            }
            catch (Exception e)
            {
                // The launcher that is here goes on working; it tries again next time.
                _home.Log("RENEW " + e);
                try { File.Delete(fresh); } catch (Exception) { }
                return false;
            }
        }

        protected override void OnClosing(CancelEventArgs e) { if (_stop != null) _stop.Cancel(); base.OnClosing(e); }

        // ------------------------------------------------------------ pictures for checking the look
        public static int Shot(Home home, string file, string state)
        {
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            Exception bad = null;
            app.DispatcherUnhandledException += (s, e) => { bad = e.Exception; e.Handled = true; app.Shutdown(); };
            var w = new MainWindow(home, null, new string[0], true) { ShowInTaskbar = false, Left = 0, Top = 0, WindowStartupLocation = WindowStartupLocation.Manual };
            w._releases = GitHubSource.Read(File.ReadAllBytes(System.IO.Path.Combine(home.Data, "releases.json")));
            w.ShowNews();
            switch (state)
            {
                case "install": w.Show(Mode.Install, "DOMINION 1.5.0 is ready to install", "840 MB to download, 1.13 GB on the disk. Later updates are small."); break;
                case "update": w.Show(Mode.Update, "Update to 1.5.0 to play", "46.0 MB to download. Your saves stay as they are."); break;
                case "work": w.Show(Mode.Working, "Updating to 1.5.0", ""); break;
                case "failed": w.Show(Mode.Failed, "The update did not finish", "The download stopped: The connection was cut. What has arrived is kept.", true); break;
                default: w.Show(Mode.Play, "Ready to play", "The game is up to date."); break;
            }
            if (state != "install") w._right.Text = "Installed: 1.4.0";
            w.Loaded += (s, e) => w.Dispatcher.BeginInvoke(DispatcherPriority.ApplicationIdle, new Action(() =>
            {
                if (state == "work") { w.Say(new Progress { Stage = Stage.Downloading, Done = 28400000, Total = 46000000 }); w._right.Text = "7.2 MB/s,  2 s left"; w.UpdateLayout(); }
                var target = (FrameworkElement)w.Content;
                if (state == "settings") { w._settings.IsOpen = true; w.UpdateLayout(); target = (FrameworkElement)w._settings.Child; }
                var map = new RenderTargetBitmap((int)(target.ActualWidth * 2), (int)(target.ActualHeight * 2), 192, 192, PixelFormats.Pbgra32);
                map.Render(target);
                var png = new PngBitmapEncoder(); png.Frames.Add(BitmapFrame.Create(map));
                using (var f = File.Create(file)) png.Save(f);
                app.Shutdown();
            }));
            w.Show();
            app.Run();
            if (bad != null) { home.Log("SHOT " + bad); Console.Error.WriteLine(bad); return 1; }
            return 0;
        }
    }
}
