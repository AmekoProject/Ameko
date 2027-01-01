// SPDX-License-Identifier: MPL-2.0

using System.Buffers.Text;
using System.Globalization;
using System.IO.Abstractions;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using Holo.IO;
using Holo.Models;
using Holo.Providers;
using Microsoft.Extensions.Logging;

namespace Holo.Media.Providers;

/// <summary>
/// Interop with the Mizuki source provider
/// </summary>
public unsafe class MizukiSourceProvider(
    IFileSystem fileSystem,
    ILogger<MizukiSourceProvider> logger
) : ISourceProvider
{
    private static readonly External.LogCallback LogDelegate = Log;

    private static readonly ILogger MizukiLogger = StaticLoggerFactory.GetLogger("Mizuki");
    private GlobalContext* _context = null;
    private PreviewContext* _previewContext = null;
    private GCHandle? _progressHandle;

    /// <summary>
    /// If this provider is initialized
    /// </summary>
    public bool IsInitialized { get; private set; }

    /// <inheritdoc />
    public int FrameCount { get; private set; }

    /// <inheritdoc />
    public bool ValidateDependencies()
    {
        string[] ffms2Candidates =
            OperatingSystem.IsWindows() ? ["ffms2.dll", "libffms2.dll"]
            : OperatingSystem.IsMacOS() ? ["libffms2.dylib", "ffms2.dylib"]
            : OperatingSystem.IsLinux() ? ["libffms2.so", "ffms2.so"]
            : [];

        string[] libassCandidates =
            OperatingSystem.IsWindows() ? ["libass.dll", "ass.dll", "ass-9.dll"]
            : OperatingSystem.IsMacOS() ? ["libass.dylib", "ass.dylib"]
            : OperatingSystem.IsLinux() ? ["libass.so", "ass.so"]
            : [];

        var ffms2Exists = false;
        var libassExists = false;

        foreach (var candidate in ffms2Candidates)
        {
            if (!NativeLibrary.TryLoad(candidate, out var handle))
                continue;
            NativeLibrary.Free(handle);
            ffms2Exists = true;
            break;
        }
        foreach (var candidate in libassCandidates)
        {
            if (!NativeLibrary.TryLoad(candidate, out var handle))
                continue;
            NativeLibrary.Free(handle);
            libassExists = true;
            break;
        }

        if (!ffms2Exists)
            logger.LogWarning("Dependency ffms2 not found!");
        if (!libassExists)
            logger.LogWarning("Dependency libass not found!");

        return ffms2Exists && libassExists;
    }

    /// <inheritdoc />
    public int Initialize()
    {
        if (IsInitialized)
            return 0;

        if (!ValidateDependencies())
        {
            logger.LogWarning("One or more dependencies was not found. Cancelling initialization!");
            return -1;
        }

        External.SetLogCallback(LogDelegate);
        var result = External.Initialize();

        if (result == 0) // OK
        {
            IsInitialized = true;
        }
        return result;
    }

    /// <inheritdoc />
    public int LoadVideo(string filename, ISourceProvider.ProgressCallback? progressCallback)
    {
        if (_context != null)
            CloseVideo();

        _context = External.CreateContext();

        External.IndexingProgressCallback? nativeCb = null;
        if (progressCallback != null)
        {
            nativeCb = (current, total, _) =>
            {
                progressCallback(current, total);
                return 0;
            };
            _progressHandle = GCHandle.Alloc(nativeCb);
        }

        var status = External.LoadVideo(
            _context,
            filename,
            GetCachePath(filename),
            "bgra",
            nativeCb
        );
        if (status == 0)
        {
            FrameCount = External.GetFrameCount(_context);
        }

        _progressHandle?.Free();
        _progressHandle = null;
        return status;
    }

    /// <inheritdoc />
    public int LoadAudio(string filename, int? trackNumber)
    {
        var status = External.LoadAudio(
            _context,
            filename,
            GetCachePath(filename),
            (int)trackNumber!
        );
        return status;
    }

    /// <inheritdoc />
    public int LoadKeyframes(string filename)
    {
        return External.LoadKeyframes(_context, filename);
    }

    /// <inheritdoc />
    public TrackInfo[] GetAudioTrackInfo(string filename)
    {
        var ptr = External.GetAudioTrackInfo(_context, filename);
        return ptr.ToTrackInfoArray();
    }

    /// <inheritdoc />
    public int CloseVideo()
    {
        var result = External.CloseVideo(_context);
        External.DestroyContext(_context);
        _context = null;
        return result;
    }

    /// <inheritdoc />
    public int CloseAudio()
    {
        return External.CloseAudio(_context);
    }

    /// <inheritdoc />
    public int SetSubtitles(string data, string? codePage)
    {
        var length = Encoding.UTF8.GetByteCount(data);
        return External.SetSubtitles(_context, data, length, codePage);
    }

    /// <inheritdoc />
    public int AllocateBuffers(int numBuffers, int maxCacheSize)
    {
        return External.InitVideoBuffers(_context, numBuffers, maxCacheSize);
    }

    /// <inheritdoc />
    public int AllocateAudioBuffer()
    {
        return External.InitAudioBuffer(_context);
    }

    /// <inheritdoc />
    public int FreeBuffers()
    {
        return External.FreeVideoBuffers(_context) == External.FreeAudioBuffer(_context) ? 0 : -1;
    }

    /// <inheritdoc />
    public FrameGroup* GetFrame(int frameNumber, long timestamp)
    {
        return External.GetFrame(_context, frameNumber, timestamp);
    }

    /// <inheritdoc />
    public AudioFrame* GetAudio(ISourceProvider.ProgressCallback? progressCallback = null)
    {
        External.IndexingProgressCallback? nativeCb = null;
        if (progressCallback != null)
        {
            nativeCb = (current, total, _) =>
            {
                progressCallback(current, total);
                return 0;
            };
            _progressHandle = GCHandle.Alloc(nativeCb);
        }

        var result = External.GetAudio(_context, nativeCb);
        _progressHandle?.Free();
        _progressHandle = null;
        return result;
    }

    /// <inheritdoc />
    public Bitmap* GetVisualizationFrameEventsView(
        int width,
        int height,
        double msPerPixel,
        double amplitudeScale,
        long startMs,
        long videoPlayheadMs,
        long audioPlayheadMs,
        long* eventBounds,
        int eventBoundsLength,
        int selectedEventIndex,
        AudioVisualizationStyle style,
        WaveformColorScheme waveformColorScheme,
        SpectrumColorScheme spectrumColorScheme
    )
    {
        var vizParams = new VisualizationEventsViewParams
        {
            MsPerPixel = msPerPixel,
            AmplitudeScale = amplitudeScale,
            StartMs = startMs,
            VideoPlayheadMs = videoPlayheadMs,
            AudioPlayheadMs = audioPlayheadMs,
            EventBounds = eventBounds,
            EventBoundsLength = eventBoundsLength,
            SelectedEventIndex = selectedEventIndex,
            ViewStyle = (int)style,
            WaveformColorScheme = (int)waveformColorScheme,
            SpectrumColorScheme = (int)spectrumColorScheme,
        };
        return External.GetVisualizationFrameEventsView(_context, width, height, in vizParams);
    }

    /// <inheritdoc />
    public Bitmap* GetVisualizationFrameSyllablesView(
        int width,
        int height,
        double msPerPixel,
        double amplitudeScale,
        long startMs,
        long videoPlayheadMs,
        long audioPlayheadMs,
        long eventStartMs,
        long eventEndMs,
        SyllableInfo* syllables,
        int syllablesLength,
        AudioVisualizationStyle style,
        WaveformColorScheme waveformColorScheme,
        SpectrumColorScheme spectrumColorScheme
    )
    {
        var vizParams = new VisualizationSyllablesViewParams
        {
            MsPerPixel = msPerPixel,
            AmplitudeScale = amplitudeScale,
            StartMs = startMs,
            VideoPlayheadMs = videoPlayheadMs,
            AudioPlayheadMs = audioPlayheadMs,
            EventStartMs = eventStartMs,
            EventEndMs = eventEndMs,
            Syllables = syllables,
            SyllablesLength = syllablesLength,
            ViewStyle = (int)style,
            WaveformColorScheme = (int)waveformColorScheme,
            SpectrumColorScheme = (int)spectrumColorScheme,
        };
        return External.GetVisualizationFrameSyllablesView(_context, width, height, in vizParams);
    }

    /// <inheritdoc />
    public int[] GetKeyframes()
    {
        var ptr = External.GetKeyframes(_context);
        return ptr.ToIntArray();
    }

    /// <inheritdoc />
    public long[] GetTimecodes()
    {
        var ptr = External.GetTimecodes(_context);
        return ptr.ToLongArray();
    }

    /// <inheritdoc />
    public long[] GetMidcodes()
    {
        var ptr = External.GetMidcodes(_context);
        return ptr.ToLongArray();
    }

    /// <inheritdoc />
    public long[] GetFrameIntervals()
    {
        var ptr = External.GetFrameIntervals(_context);
        return ptr.ToLongArray();
    }

    /// <inheritdoc />
    public int GetChannelCount()
    {
        return External.GetChannelCount(_context);
    }

    /// <inheritdoc />
    public int GetSampleRate()
    {
        return External.GetSampleRate(_context);
    }

    /// <inheritdoc />
    public long GetSampleCount()
    {
        return External.GetSampleCount(_context);
    }

    /// <inheritdoc />
    public int PreloadFontDirectory(string dirName)
    {
        return External.PreloadFontDirectory(_context, dirName);
    }

    /// <inheritdoc />
    public ProfilePoint[] ProfileSubtitles(
        int fromFrame,
        int toFrame,
        int width,
        int height,
        ISourceProvider.ProgressCallback? progressCallback = null
    )
    {
        External.IndexingProgressCallback? nativeCb = null;
        if (progressCallback != null)
        {
            nativeCb = (current, total, _) =>
            {
                progressCallback(current, total);
                return 0;
            };
            _progressHandle = GCHandle.Alloc(nativeCb);
        }

        var ptr = External.ProfileSubtitles(_context, fromFrame, toFrame, width, height, nativeCb);

        _progressHandle?.Free();
        _progressHandle = null;
        return ptr.ToProfilePointArray();
    }

    /// <inheritdoc />
    public void SetMaximumTextureSize(int size)
    {
        External.SetMaximumTextureSize(_context, size);
    }

    /// <inheritdoc />
    public void StartPreviewSession(int width, int height)
    {
        if (_previewContext != null)
            return;
        _previewContext = External.CreatePreviewContext(width, height);
    }

    /// <inheritdoc />
    public void EndPreviewSession()
    {
        if (_previewContext == null)
            return;
        External.DestroyPreviewContext(_previewContext);
        _previewContext = null;
    }

    /// <inheritdoc />
    public Bitmap* GetPreviewFrame(string data, string? codePage)
    {
        if (_previewContext == null)
            return null;
        var length = Encoding.UTF8.GetByteCount(data);
        return External.GetPreviewFrame(_previewContext, data, length, codePage);
    }

    /// <inheritdoc />
    public void CleanCache(uint days)
    {
        // Delete all indexes that haven't been accessed in 8 days
        logger.LogInformation("Cleaning index cache...");
        long sizeBytes = 0;
        foreach (
            var file in fileSystem
                .Directory.GetFiles(Directories.CacheHome)
                .Where(f => Path.GetExtension(f) == ".ffindex")
        )
        {
            try
            {
                if (
                    fileSystem.File.GetLastAccessTime(file)
                    >= DateTime.Now - TimeSpan.FromDays(days)
                )
                    continue;

                sizeBytes += fileSystem.FileInfo.New(file).Length;
                fileSystem.File.Delete(file);
            }
            catch (Exception e)
            {
                logger.LogError(e, "Error while cleaning index");
            }
        }
        logger.LogInformation("Cleaned {SizeKb}kb of cached indexes", sizeBytes / 1024);
    }

    /// <summary>
    /// Callback for handling logs emitted by Mizuki
    /// </summary>
    /// <param name="level">Log level</param>
    /// <param name="ptr">Pointer to the c-string</param>
    private static void Log(int level, nint ptr)
    {
        var msg = Marshal.PtrToStringUTF8(ptr);
        if (msg is null)
            return;
        switch (level)
        {
            case 0:
                MizukiLogger.LogTrace("{MizukiMessage}", msg);
                break;
            case 1:
                MizukiLogger.LogDebug("{MizukiMessage}", msg);
                break;
            case 2:
                MizukiLogger.LogInformation("{MizukiMessage}", msg);
                break;
            case 3:
                MizukiLogger.LogWarning("{MizukiMessage}", msg);
                break;
            case 4:
                MizukiLogger.LogError("{MizukiMessage}", msg);
                break;
        }
    }

    /// <summary>
    /// Construct the cache path
    /// </summary>
    /// <param name="filePath">File being loaded</param>
    /// <returns>Filepath</returns>
    private static string GetCachePath(string filePath)
    {
        // Try to get the last-modified time
        var modified = File.Exists(filePath)
            ? new FileInfo(filePath).LastWriteTimeUtc.ToString(CultureInfo.InvariantCulture)
            : string.Empty;

        var bytes = MD5.HashData(Encoding.UTF8.GetBytes($"{filePath}-{modified}"));
        var encoded = Base64Url.EncodeToString(bytes);

        return Path.Combine(Directories.CacheHome, $"{encoded}.ffindex");
    }
}

/// <summary>
/// External methods
/// </summary>
internal static unsafe partial class External
{
    [LibraryImport("mizuki", EntryPoint = "mizuki__initialize")]
    internal static partial int Initialize();

    [LibraryImport("mizuki", EntryPoint = "mizuki__create_context")]
    internal static unsafe partial GlobalContext* CreateContext();

    [LibraryImport("mizuki", EntryPoint = "mizuki__destroy_context")]
    internal static partial void DestroyContext(GlobalContext* context);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__load_video",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial int LoadVideo(
        GlobalContext* context,
        string fileName,
        string cacheFileName,
        string colorMatrix,
        IndexingProgressCallback? progressCallback
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__close_video")]
    internal static partial int CloseVideo(GlobalContext* context);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__load_audio",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial int LoadAudio(
        GlobalContext* context,
        string fileName,
        string cacheFileName,
        int trackNumber
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__close_audio")]
    internal static partial int CloseAudio(GlobalContext* context);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__get_audio_track_info",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial UnmanagedArray GetAudioTrackInfo(
        GlobalContext* context,
        string fileName
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__init_video_buffers")]
    internal static partial int InitVideoBuffers(
        GlobalContext* context,
        int numBuffers,
        int maxCacheSize
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__free_video_buffers")]
    internal static partial int FreeVideoBuffers(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__init_audio_buffer")]
    internal static partial int InitAudioBuffer(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__free_audio_buffer")]
    internal static partial int FreeAudioBuffer(GlobalContext* context);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__set_subtitles",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial int SetSubtitles(
        GlobalContext* context,
        string data,
        int dataLen,
        string? codePage
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_frame")]
    internal static unsafe partial FrameGroup* GetFrame(
        GlobalContext* context,
        int frameNumber,
        long timestamp
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_audio")]
    internal static unsafe partial AudioFrame* GetAudio(
        GlobalContext* context,
        IndexingProgressCallback? progressCallback
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_visualization_frame_events_view")]
    internal static unsafe partial Bitmap* GetVisualizationFrameEventsView(
        GlobalContext* context,
        int width,
        int height,
        in VisualizationEventsViewParams viewParams
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_visualization_frame_syllables_view")]
    internal static unsafe partial Bitmap* GetVisualizationFrameSyllablesView(
        GlobalContext* context,
        int width,
        int height,
        in VisualizationSyllablesViewParams viewParams
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__create_preview_context")]
    internal static unsafe partial PreviewContext* CreatePreviewContext(int width, int height);

    [LibraryImport("mizuki", EntryPoint = "mizuki__destroy_preview_context")]
    internal static unsafe partial void DestroyPreviewContext(PreviewContext* previewContext);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__get_preview_frame",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static unsafe partial Bitmap* GetPreviewFrame(
        PreviewContext* context,
        string data,
        int dataLen,
        string? codePage
    );

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_frame_count")]
    internal static partial int GetFrameCount(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_timecodes")]
    internal static partial UnmanagedArray GetTimecodes(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_midcodes")]
    internal static partial UnmanagedArray GetMidcodes(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_frame_intervals")]
    internal static partial UnmanagedArray GetFrameIntervals(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_keyframes")]
    internal static partial UnmanagedArray GetKeyframes(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_channel_count")]
    internal static partial int GetChannelCount(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_sample_rate")]
    internal static partial int GetSampleRate(GlobalContext* context);

    [LibraryImport("mizuki", EntryPoint = "mizuki__get_sample_count")]
    internal static partial long GetSampleCount(GlobalContext* context);

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__load_keyframes",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial int LoadKeyframes(GlobalContext* context, string fileName);

    [LibraryImport("mizuki", EntryPoint = "mizuki__profile_subtitles")]
    internal static partial UnmanagedArray ProfileSubtitles(
        GlobalContext* context,
        int fromFrame,
        int toFrame,
        int width,
        int height,
        IndexingProgressCallback? progressCallback
    );

    [LibraryImport(
        "mizuki",
        EntryPoint = "mizuki__preload_font_directory",
        StringMarshalling = StringMarshalling.Utf8
    )]
    internal static partial int PreloadFontDirectory(GlobalContext* context, string dirName);

    [LibraryImport("mizuki", EntryPoint = "mizuki__set_maximum_texture_size")]
    internal static partial void SetMaximumTextureSize(GlobalContext* context, int size);

    [LibraryImport("mizuki", EntryPoint = "mizuki__set_log_callback")]
    internal static partial void SetLogCallback(LogCallback callback);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    public delegate void LogCallback(int level, nint message);

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    public delegate int IndexingProgressCallback(long current, long total, void* unused);
}

/// <summary>
/// Used for contextualization
/// </summary>
internal struct GlobalContext;

/// <summary>
/// Context for subtitle preview purposes
/// </summary>
internal struct PreviewContext;

/// <summary>
/// An unmanaged array
/// </summary>
[StructLayout(LayoutKind.Sequential)]
internal struct UnmanagedArray
{
    public nint Pointer;
    public int Length;
}

internal static class UnmanagedArrayExtensions
{
    /// <param name="array">Unmanaged array</param>
    extension(UnmanagedArray array)
    {
        /// <summary>
        /// Copy an unmanaged <see cref="UnmanagedArray"/> to a managed <c>int[]</c>
        /// </summary>
        /// <returns>Managed array</returns>
        public int[] ToIntArray()
        {
            var managed = new int[array.Length];
            Marshal.Copy(array.Pointer, managed, 0, managed.Length);
            return managed;
        }

        /// <summary>
        /// Copy an unmanaged <see cref="UnmanagedArray"/> to a managed <c>long[]</c>
        /// </summary>
        /// <returns>Managed array</returns>
        public long[] ToLongArray()
        {
            var managed = new long[array.Length];
            Marshal.Copy(array.Pointer, managed, 0, managed.Length);
            return managed;
        }

        /// <summary>
        /// Copy an unmanaged <see cref="UnmanagedArray"/> to a managed <c>TrackInfo[]</c>
        /// </summary>
        /// <returns>Managed array</returns>
        public TrackInfo[] ToTrackInfoArray()
        {
            var managed = new TrackInfo[array.Length];
            var size = Marshal.SizeOf<TrackInfo>();

            for (var i = 0; i < array.Length; i++)
            {
                var ptr = array.Pointer + i * size;
                managed[i] = Marshal.PtrToStructure<TrackInfo>(ptr);
            }
            return managed;
        }

        /// <summary>
        /// Copy an unmanaged <see cref="UnmanagedArray"/> to a managed <c>ProfilePoint[]</c>
        /// </summary>
        /// <returns>Managed array</returns>
        public ProfilePoint[] ToProfilePointArray()
        {
            var managed = new ProfilePoint[array.Length];
            var size = Marshal.SizeOf<ProfilePoint>();

            for (var i = 0; i < array.Length; i++)
            {
                var ptr = array.Pointer + i * size;
                managed[i] = Marshal.PtrToStructure<ProfilePoint>(ptr);
            }
            return managed;
        }
    }
}
