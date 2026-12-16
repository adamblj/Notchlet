using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using Notchlet.Core;

namespace Notchlet.Windows.Views;

/// Pochette arrondie, ou un carré gris avec une note quand l'app n'en fournit pas.
/// En pause, comme sur iPhone, elle se ternit un peu et rapetisse.
sealed class ArtworkView : Grid
{
    const double PausedScale = 0.85;
    // La copie grise ne recouvre qu'en partie : la pochette pâlit mais garde des couleurs.
    const double PausedGrayness = 0.7;

    readonly Border color = new();
    readonly Border gray = new() { Opacity = 0 };
    readonly ScaleTransform scale = new(1, 1);
    readonly TextBlock placeholder;
    bool isPaused;
    bool isMonochrome;

    public ArtworkView(double size, double cornerRadius)
    {
        Width = Height = size;
        color.CornerRadius = gray.CornerRadius = new CornerRadius(cornerRadius);
        Children.Add(color);
        Children.Add(gray);
        RenderTransformOrigin = new Point(0.5, 0.5);
        RenderTransform = scale;
        placeholder = new TextBlock
        {
            Text = "",
            FontFamily = (FontFamily)Application.Current.FindResource("IconFont"),
            FontSize = size * 0.45,
            Foreground = new SolidColorBrush(Color.FromRgb(0x99, 0x99, 0x99)),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center,
        };
        SetImage(null);
    }

    /// `isSiteIcon` : logo de site, affiché en petit au centre d'un carré clair, comme une icône d'app.
    /// Un logo qui est déjà un carré plein remplit la pochette ; sinon le vide autour est coupé
    /// pour qu'il soit bien centré.
    public void SetImage(BitmapImage? image, bool isSiteIcon = false)
    {
        BitmapSource? shown = image;
        if (image is not null && isSiteIcon) (shown, isSiteIcon) = PrepareSiteIcon(image);
        Fill(color, shown, isSiteIcon);
        Fill(gray, shown is null ? null : Grayscale(shown), isSiteIcon);
        if (shown is null) color.Child = placeholder;
    }

    static (BitmapSource Image, bool OnLightTile) PrepareSiteIcon(BitmapSource image)
    {
        try
        {
            var (pixels, width, height) = Pixels.Read(image);
            if (SiteIcon.IsOpaqueTile(pixels, width, height)) return (image, false);
            if (SiteIcon.VisibleBounds(pixels, width, height) is not { } b) return (image, true);
            var cropped = new CroppedBitmap(image, new Int32Rect(b.X, b.Y, b.Width, b.Height));
            cropped.Freeze();
            return (cropped, true);
        }
        catch (Exception)
        {
            return (image, true);
        }
    }

    /// Style « Monochrome » : la pochette reste en noir et blanc, en pause comme en lecture.
    public void SetMonochrome(bool monochrome)
    {
        if (monochrome == isMonochrome) return;
        isMonochrome = monochrome;
        gray.BeginAnimation(OpacityProperty, new DoubleAnimation(GrayTarget,
            TimeSpan.FromSeconds(SystemParameters.ClientAreaAnimation ? 0.3 : 0)));
    }

    double GrayTarget => isMonochrome ? 1 : isPaused ? PausedGrayness : 0;

    /// Passe en gris et rapetisse en pause ; reprend couleurs et taille à la lecture.
    public void SetPaused(bool paused)
    {
        if (paused == isPaused) return;
        isPaused = paused;
        var animate = SystemParameters.ClientAreaAnimation;        // À la reprise, la pochette regrandit avec un petit rebond, comme dans Musique sur iPhone.
        IEasingFunction ease = !paused && animate
            ? new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.4 }
            : new CubicEase { EasingMode = EasingMode.EaseOut };
        DoubleAnimation To(double value, double seconds) => new(value, TimeSpan.FromSeconds(seconds)) { EasingFunction = ease };
        gray.BeginAnimation(OpacityProperty, To(GrayTarget, 0.3));
        // Animations réduites dans Windows : la pochette se ternit sans changer de taille.
        var size = paused && animate ? PausedScale : 1;
        scale.BeginAnimation(ScaleTransform.ScaleXProperty, To(size, paused ? 0.3 : 0.45));
        scale.BeginAnimation(ScaleTransform.ScaleYProperty, To(size, paused ? 0.3 : 0.45));
    }

    void Fill(Border layer, BitmapSource? image, bool isSiteIcon)
    {
        if (image is null)
        {
            layer.Background = layer == color ? new SolidColorBrush(Color.FromRgb(0x2C, 0x2C, 0x2E)) : null;
            layer.Child = null;
        }
        else if (isSiteIcon)
        {
            layer.Background = new SolidColorBrush(Color.FromRgb(0xF2, 0xF2, 0xF7));
            layer.Child = new Image
            {
                Source = image,
                Width = Width * 0.6,
                Height = Height * 0.6,
                Stretch = Stretch.Uniform,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
            };
            RenderOptions.SetBitmapScalingMode(layer.Child, BitmapScalingMode.HighQuality);
        }
        else
        {
            layer.Background = new ImageBrush(image) { Stretch = Stretch.UniformToFill };
            layer.Child = null;
        }
    }

    /// Copie en niveaux de gris, transparence gardée (les logos de site en ont).
    static BitmapSource? Grayscale(BitmapSource image)
    {
        try
        {
            var (pixels, width, height) = Pixels.Read(image);
            for (var i = 0; i < pixels.Length; i += 4)
            {
                // Luminance perçue (Rec. 601) : B, V, R.
                var y = (byte)(0.114 * pixels[i] + 0.587 * pixels[i + 1] + 0.299 * pixels[i + 2]);
                pixels[i] = pixels[i + 1] = pixels[i + 2] = y;
            }
            var result = BitmapSource.Create(width, height, image.DpiX, image.DpiY,
                PixelFormats.Bgra32, null, pixels, width * 4);
            result.Freeze();
            return result;
        }
        catch (Exception)
        {
            return null;
        }
    }
}
