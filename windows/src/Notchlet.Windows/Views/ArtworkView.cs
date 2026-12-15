using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Notchlet.Windows.Views;

/// Pochette arrondie, ou un carré gris avec une note quand l'app n'en fournit pas.
sealed class ArtworkView : Border
{
    readonly TextBlock placeholder;

    public ArtworkView(double size, double cornerRadius)
    {
        Width = Height = size;
        CornerRadius = new CornerRadius(cornerRadius);
        placeholder = new TextBlock
        {
            Text = "",
            FontFamily = (FontFamily)Application.Current.FindResource("IconFont"),
            FontSize = size * 0.45,
            Foreground = new SolidColorBrush(Color.FromArgb(0x99, 0xFF, 0xFF, 0xFF)),
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center,
        };
        SetImage(null);
    }

    /// `isSiteIcon` : logo de site, affiché en petit au centre d'un carré clair, comme une icône d'app.
    public void SetImage(BitmapImage? image, bool isSiteIcon = false)
    {
        if (image is null)
        {
            Background = new SolidColorBrush(Color.FromRgb(0x2C, 0x2C, 0x2E));
            Child = placeholder;
        }
        else if (isSiteIcon)
        {
            Background = new SolidColorBrush(Color.FromRgb(0xF2, 0xF2, 0xF7));
            Child = new Image
            {
                Source = image,
                Width = Width * 0.6,
                Height = Height * 0.6,
                Stretch = Stretch.Uniform,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center,
            };
            RenderOptions.SetBitmapScalingMode(Child, BitmapScalingMode.HighQuality);
        }
        else
        {
            Background = new ImageBrush(image) { Stretch = Stretch.UniformToFill };
            Child = null;
        }
    }
}
