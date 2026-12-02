using System.Windows;
using System.Windows.Media;

namespace Velinshot.Core;

/// <summary>Bold arrow and text proportions, mirroring Sources/VelinshotCore/MarkupStyle.swift.
/// Every measure derives from the annotation's width (arrow) or font size (text). The arrow
/// polygon golden is asserted on both platforms: ParityTests on macOS and the
/// "markup: arrow polygon matches the macOS golden" check here.</summary>
public static class MarkupStyle
{
    /// <summary>Default fill for new annotations. The colour well changes the fill only.</summary>
    public static readonly Rgba DefaultColor = Rgba.FromHex("FF3B30");
    /// <summary>The outline is always white, whatever the fill.</summary>
    public static readonly Rgba OutlineColor = Rgba.FromHex("FFFFFF");
    public const double ShadowAlpha = 0.4;
    public static readonly FontWeight TextWeight = FontWeights.Heavy;

    /// <summary>Visible white outline thickness around an arrow of this width.</summary>
    public static double ArrowOutline(double width) => Math.Max(2, width * 0.3);
    /// <summary>Visible white outline thickness around text of this size.</summary>
    public static double TextOutline(double fontSize) => Math.Max(1.5, fontSize * 0.08);
    /// <summary>Drop shadow measured from an arrow width; text uses a sixth of its font size.
    /// Blur matches Quartz's shadow blur, so its Gaussian sigma is half of it.</summary>
    public static (double Offset, double Blur) Shadow(double extent) => (Math.Max(1, extent * 0.35), Math.Max(2, extent * 1.2));
    public static double TextShadowExtent(double fontSize) => fontSize / 6;
    public static double TextSize(double fontSize) => Math.Min(512, Math.Max(6, fontSize));

    /// <summary>Arrow widths for the Small, Medium and Large Size steps: the shaft at its widest, just behind the head.</summary>
    public static readonly IReadOnlyList<double> ArrowWidths = new double[] { 12, 18, 26 };
    /// <summary>Text font sizes for the Small, Medium and Large Size steps.</summary>
    public static readonly IReadOnlyList<double> TextSizes = new double[] { 36, 48, 72 };

    /// <summary>Head length and half base, and the tail half width, as multiples of the arrow width.
    /// The head base is three shaft widths; the shaft tapers to half its width at the tail.</summary>
    private const double HeadLength = 4.0, HeadHalfWidth = 1.5, TailHalfWidth = 0.25;

    /// <summary>One closed polygon: a rounded tail, a shaft widening towards the head and a solid
    /// triangular head ending at <paramref name="to"/>. Short arrows shrink the head so it never
    /// exceeds 60% of the length. Empty when the arrow has no length.</summary>
    public static IReadOnlyList<Point> ArrowPolygon(Point from, Point to, double width)
    {
        var w = Math.Min(512, Math.Max(0.5, width));
        double dx = to.X - from.X, dy = to.Y - from.Y;
        var length = Math.Sqrt(dx * dx + dy * dy);
        if (length < 0.5) return Array.Empty<Point>();
        double ux = dx / length, uy = dy / length, nx = -uy, ny = ux;
        var k = Math.Min(1, length * 0.6 / (w * HeadLength));
        double head = w * HeadLength * k, headHalf = w * HeadHalfWidth * k, neckHalf = w * 0.5 * k, tailHalf = Math.Min(w * TailHalfWidth, neckHalf);
        double bx = to.X - ux * head, by = to.Y - uy * head;
        var points = new List<Point>(14)
        {
            new(from.X + nx * tailHalf, from.Y + ny * tailHalf), new(bx + nx * neckHalf, by + ny * neckHalf),
            new(bx + nx * headHalf, by + ny * headHalf), new(to.X, to.Y),
            new(bx - nx * headHalf, by - ny * headHalf), new(bx - nx * neckHalf, by - ny * neckHalf),
            new(from.X - nx * tailHalf, from.Y - ny * tailHalf)
        };
        // Round the tail with a half circle behind the start, from the right side to the left.
        var theta = Math.Atan2(uy, ux);
        for (var i = 1; i < 8; i++)
        {
            var angle = theta - Math.PI / 2 - Math.PI * i / 8;
            points.Add(new Point(from.X + Math.Cos(angle) * tailHalf, from.Y + Math.Sin(angle) * tailHalf));
        }
        return points;
    }
}
