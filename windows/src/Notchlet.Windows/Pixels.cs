using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace Notchlet.Windows;

static class Pixels
{
    /// Pixels de l'image, ligne par ligne, 4 octets chacun : bleu, vert, rouge, alpha.
    public static (byte[] Bgra, int Width, int Height) Read(BitmapSource image)
    {
        var bgra = new FormatConvertedBitmap(image, PixelFormats.Bgra32, null, 0);
        var pixels = new byte[bgra.PixelWidth * bgra.PixelHeight * 4];
        bgra.CopyPixels(pixels, bgra.PixelWidth * 4, 0);
        return (pixels, bgra.PixelWidth, bgra.PixelHeight);
    }
}
