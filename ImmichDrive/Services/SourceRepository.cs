namespace ImmichDrive.Services;

/// <summary>
/// The app's GitHub repository, defined once so the About page link and the update checker cannot
/// drift apart again (FIX-016, BRAND-5).
/// </summary>
/// <remarks>
/// Fork (Nathan-Wrpt/ImmichDrive): points at this fork, whose releases carry the signed sideload
/// MSIX packages. Upstream is Dynamic-Solutions-Canada/immich-drive.
/// </remarks>
public static class SourceRepository
{
    /// <summary>GitHub account that owns the repository.</summary>
    public const string Owner = "Nathan-Wrpt";

    /// <summary>Repository name under <see cref="Owner"/>.</summary>
    public const string Name = "ImmichDrive";

    /// <summary>The repository's web page, for "view source" links.</summary>
    public static Uri WebUri { get; } = new($"https://github.com/{Owner}/{Name}");

    /// <summary>
    /// The update check (kit). Its About page card opens the Store whenever the app is packaged, so
    /// only Store installs use that card; sideloaded packages ask GitHub directly (<c>AboutContent</c>).
    /// </summary>
    public static WinUIAppKit.Updates.UpdateService Updates { get; } = new(Owner, Name);

    /// <summary>
    /// True only when the Microsoft Store installed this copy (the package carries the Store's
    /// signature). Sideloaded MSIX builds from this fork's releases are packaged too, but the Store
    /// knows nothing about them.
    /// </summary>
    public static bool IsStoreInstalled { get; } = DetectStoreInstalled();

    private static bool DetectStoreInstalled()
    {
        if (!WinUIAppKit.AppEnvironment.IsPackaged)
        {
            return false;
        }

        try
        {
            return global::Windows.ApplicationModel.Package.Current.SignatureKind
                == global::Windows.ApplicationModel.PackageSignatureKind.Store;
        }
        catch
        {
            return false;
        }
    }
}
