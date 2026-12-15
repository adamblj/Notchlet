using System.IO;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Notchlet.Core;
using Windows.Media.Control;
using PlaybackStatus = Windows.Media.Control.GlobalSystemMediaTransportControlsSessionPlaybackStatus;

namespace Notchlet.Windows.Media;

/// Morceau en cours. `Artwork` vaut null si l'app ne fournit pas de pochette ;
/// `ArtworkIsSiteIcon` indique que c'est le logo du site, et pas une pochette.
/// `Accent` : couleur la plus présente de l'image affichée (égaliseur, dégradé de l'île).
sealed record TrackInfo(string Title, string Artist, BitmapImage? Artwork, string SourceAppId,
    bool ArtworkIsSiteIcon = false, (byte R, byte G, byte B)? Accent = null);

/// Suit le média en cours de Windows : toute app qui publie ses médias (Spotify,
/// navigateurs, lecteurs…) apparaît ici, comme dans le panneau de volume de Windows.
sealed class MediaService
{
    readonly Dispatcher dispatcher;
    readonly LatestRequest latestRefresh = new();
    readonly SiteIconService siteIcons = new();
    GlobalSystemMediaTransportControlsSessionManager? manager;
    GlobalSystemMediaTransportControlsSession? session;
    string? trackKey;
    bool hasLoadedOnce;

    // Entre deux vidéos, le navigateur n'a plus de titre un instant : on garde le morceau
    // affiché 3 secondes avant de conclure qu'il n'y a plus de musique.
    static readonly TimeSpan TrackGrace = TimeSpan.FromSeconds(3);
    readonly DispatcherTimer graceTimer = new() { Interval = TrackGrace };
    DateTime? missingSince;

    public MediaService(Dispatcher dispatcher)
    {
        this.dispatcher = dispatcher;
        graceTimer.Tick += (_, _) => { graceTimer.Stop(); _ = RefreshTrackAsync(); };
    }

    public TrackInfo? Track { get; private set; }
    public PlaybackProgress? Progress { get; private set; }
    public bool IsPlaying => Progress?.IsPlaying ?? false;

    /// L'app accepte « suivant » / « précédent » (une vidéo seule dans un navigateur, non).
    public bool CanSkipNext { get; private set; }
    public bool CanSkipPrevious { get; private set; }

    /// Tout changement : morceau, lecture ou position.
    public event Action? Changed;

    /// Le morceau a changé (pas au démarrage de l'app).
    public event Action? TrackChanged;

    public async Task StartAsync()
    {
        try
        {
            manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
        }
        catch (Exception)
        {
            // Service média indisponible : l'île reste sans musique.
            return;
        }
        manager.CurrentSessionChanged += (_, _) => dispatcher.InvokeAsync(AttachCurrentSession);
        AttachCurrentSession();
    }

    void AttachCurrentSession()
    {
        if (session is not null)
        {
            session.MediaPropertiesChanged -= OnMediaPropertiesChanged;
            session.PlaybackInfoChanged -= OnPlaybackChanged;
            session.TimelinePropertiesChanged -= OnPlaybackChanged;
        }
        session = manager?.GetCurrentSession();
        if (session is not null)
        {
            session.MediaPropertiesChanged += OnMediaPropertiesChanged;
            session.PlaybackInfoChanged += OnPlaybackChanged;
            session.TimelinePropertiesChanged += OnPlaybackChanged;
        }
        _ = RefreshTrackAsync();
    }

    // Windows lève ces évènements sur d'autres threads : on revient sur celui de l'interface.
    void OnMediaPropertiesChanged(GlobalSystemMediaTransportControlsSession s, MediaPropertiesChangedEventArgs e) =>
        dispatcher.InvokeAsync(() => RefreshTrackAsync());

    void OnPlaybackChanged(GlobalSystemMediaTransportControlsSession s, object e) =>
        dispatcher.InvokeAsync(RefreshPlayback);

    async Task RefreshTrackAsync()
    {
        var current = session;
        var ticket = latestRefresh.Begin();
        TrackInfo? track = null;
        try
        {
            if (current is not null)
            {
                var props = await current.TryGetMediaPropertiesAsync();
                if (!string.IsNullOrWhiteSpace(props.Title))
                {
                    var artwork = await LoadArtworkAsync(props.Thumbnail);
                    track = new TrackInfo(props.Title, props.Artist ?? "", artwork, current.SourceAppUserModelId);
                    track = await ReplaceBrowserLogoAsync(track);
                    if (SiteIcon.IsBrowser(track.SourceAppId) && SiteIcon.LooksLikeDomain(track.Artist))
                        track = track with { Artist = SiteIcon.SiteName(track.Title, track.Artist) };
                    track = track with { Accent = track.Artwork is null ? null : AccentOf(track.Artwork) };
                }
            }
        }
        catch (Exception)
        {
            // L'app vient de se fermer : on considère qu'il n'y a plus de morceau.
            track = null;
        }
        // Un chargement plus récent a été lancé (nouveau morceau, autre session) : celui-ci est périmé.
        if (!latestRefresh.IsCurrent(ticket)) return;

        if (track is null && Track is not null)
        {
            missingSince ??= DateTime.Now;
            if (DateTime.Now - missingSince < TrackGrace) { graceTimer.Start(); return; }
        }
        missingSince = null;
        graceTimer.Stop();

        var key = track is null ? null : $"{track.SourceAppId}\n{track.Title}\n{track.Artist}";
        var isNewTrack = key is not null && key != trackKey;
        trackKey = key;
        Track = track;
        RefreshPlayback();
        if (isNewTrack && hasLoadedOnce) TrackChanged?.Invoke();
        hasLoadedOnce = true;
    }

    void RefreshPlayback()
    {
        try
        {
            if (session is null || Track is null)
            {
                Progress = null;
                CanSkipNext = CanSkipPrevious = false;
            }
            else
            {
                var playback = session.GetPlaybackInfo();
                CanSkipNext = playback.Controls.IsNextEnabled;
                CanSkipPrevious = playback.Controls.IsPreviousEnabled;
                var timeline = session.GetTimelineProperties();
                var isPlaying = playback.PlaybackStatus == PlaybackStatus.Playing;
                Progress = new PlaybackProgress(
                    timeline.Position,
                    timeline.EndTime - timeline.StartTime,
                    isPlaying,
                    // Certaines apps ne datent pas la position : on la prend comme actuelle.
                    timeline.LastUpdatedTime.Year < 2000 ? DateTime.Now : timeline.LastUpdatedTime.LocalDateTime);
            }
        }
        catch (Exception)
        {
            Progress = null;
            CanSkipNext = CanSkipPrevious = false;
        }
        Changed?.Invoke();
    }

    static (byte R, byte G, byte B)? AccentOf(BitmapSource image)
    {
        try
        {
            // Une vignette de 32 × 32 suffit pour trouver la couleur la plus présente.
            var small = new TransformedBitmap(image, new System.Windows.Media.ScaleTransform(32.0 / image.PixelWidth, 32.0 / image.PixelHeight));
            var bgra = new FormatConvertedBitmap(small, System.Windows.Media.PixelFormats.Bgra32, null, 0);
            var pixels = new byte[bgra.PixelWidth * bgra.PixelHeight * 4];
            bgra.CopyPixels(pixels, bgra.PixelWidth * 4, 0);
            return ArtworkAccent.FromPixels(pixels);
        }
        catch (Exception)
        {
            return null;
        }
    }

    /// Un site sans image envoie le logo du navigateur : on met celui du site à la place,
    /// et son domaine sous le titre s'il n'y a pas d'artiste. Une vraie image (miniature
    /// d'une vidéo, pochette) est gardée.
    async Task<TrackInfo> ReplaceBrowserLogoAsync(TrackInfo track)
    {
        if (!SiteIcon.IsBrowser(track.SourceAppId)) return track;
        if (track.Artwork is not null && !SiteIconService.LooksLikeAppLogo(track.Artwork)) return track;

        var (domain, icon) = await siteIcons.FindAsync(track.Title);
        if (domain is null) return track with { Artwork = null };
        return track with
        {
            Artwork = icon,
            ArtworkIsSiteIcon = icon is not null,
            Artist = string.IsNullOrWhiteSpace(track.Artist) ? domain : track.Artist,
        };
    }

    static async Task<BitmapImage?> LoadArtworkAsync(global::Windows.Storage.Streams.IRandomAccessStreamReference? thumbnail)
    {
        if (thumbnail is null) return null;
        try
        {
            using var winStream = await thumbnail.OpenReadAsync();
            using var source = winStream.AsStreamForRead();
            var memory = new MemoryStream();
            await source.CopyToAsync(memory);
            memory.Position = 0;

            var image = new BitmapImage();
            image.BeginInit();
            image.CacheOption = BitmapCacheOption.OnLoad;
            image.DecodePixelWidth = 128;
            image.StreamSource = memory;
            image.EndInit();
            image.Freeze();
            return image;
        }
        catch (Exception)
        {
            // Pochette illisible : la vue affiche un carré avec une note.
            return null;
        }
    }

    public Task PlayPauseAsync() => Run(s => s.TryTogglePlayPauseAsync().AsTask());
    public Task NextAsync() => Run(s => s.TrySkipNextAsync().AsTask());
    public Task PreviousAsync() => Run(s => s.TrySkipPreviousAsync().AsTask());
    public Task SeekAsync(TimeSpan position)
    {
        // La nouvelle position s'affiche tout de suite : sans ça, la barre revient un instant en
        // arrière en attendant que l'app la confirme.
        if (Progress is { } progress)
        {
            Progress = progress with { Position = position, UpdatedAt = DateTime.Now };
            Changed?.Invoke();
        }
        return Run(s => s.TryChangePlaybackPositionAsync(position.Ticks).AsTask());
    }

    async Task Run(Func<GlobalSystemMediaTransportControlsSession, Task<bool>> command)
    {
        if (session is null) return;
        try
        {
            await command(session);
        }
        catch (Exception)
        {
            // L'app a refusé ou s'est fermée : rien à faire.
        }
    }
}
