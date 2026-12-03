namespace Velinshot.Core;

/// <summary>The App icon preset, mirroring AppIconChoice in Sources/Velinshot/AppSettings.swift.
/// Dark is the default and the icon built into Velinshot.exe; the images are the shared
/// Resources/Icons/AppIcon-*.png rendered by scripts/render-app-icons.swift.</summary>
public enum AppIconChoice { Dark, Light, Tinted }

public static class AppIcons
{
    public const AppIconChoice Default = AppIconChoice.Dark;

    /// <summary>Reads a stored choice; missing or unknown values fall back to Dark.</summary>
    public static AppIconChoice Parse(string? stored) => stored?.ToLowerInvariant() switch
    {
        "light" => AppIconChoice.Light,
        "tinted" => AppIconChoice.Tinted,
        _ => Default
    };

    /// <summary>The stored form: null for the default, so settings files stay minimal.</summary>
    public static string? Store(AppIconChoice choice) => choice == Default ? null : choice.ToString().ToLowerInvariant();

    public static string Title(this AppIconChoice choice) => choice.ToString();

    public static string ResourceName(this AppIconChoice choice) => $"AppIcon-{choice}.png";
}
