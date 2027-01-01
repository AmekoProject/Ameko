// SPDX-License-Identifier: MPL-2.0

using System.Runtime.InteropServices;
using Holo.Models;

namespace Holo.Media.Providers;

/// <summary>
/// A media source provider
/// </summary>
public interface ISourceProvider
{
    /// <summary>
    /// Whether this provider is initialized
    /// </summary>
    bool IsInitialized { get; }

    /// <summary>
    /// The number of frames in the loaded video
    /// </summary>
    int FrameCount { get; }

    /// <summary>
    /// Validate that native dependencies are available for use
    /// </summary>
    /// <returns><see langword="true"/> if dependencies are available</returns>
    bool ValidateDependencies();

    /// <summary>
    /// Initialize the provider
    /// </summary>
    /// <returns>0 on success</returns>
    int Initialize();

    /// <summary>
    /// Load a video
    /// </summary>
    /// <param name="filename">Path to the video file to load</param>
    /// <param name="progressCallback">Indexing progress callback</param>
    /// <returns>0 on success</returns>
    int LoadVideo(string filename, ProgressCallback? progressCallback = null);

    /// <summary>
    /// Load a video
    /// </summary>
    /// <param name="filename">Path to the audio file to load</param>
    /// <param name="trackNumber">Track number to load</param>
    /// <returns>0 on success</returns>
    int LoadAudio(string filename, int? trackNumber);

    /// <summary>
    /// Load a keyframes file
    /// </summary>
    /// <param name="filename">Path to the keyframes file to load</param>
    /// <returns>0 on success</returns>
    int LoadKeyframes(string filename);

    /// <summary>
    /// Get information about the audio tracks in a file
    /// </summary>
    /// <param name="filename">Path to the audio file to load</param>
    /// <returns>Array of track information</returns>
    TrackInfo[] GetAudioTrackInfo(string filename);

    /// <summary>
    /// Close the open video (includes audio)
    /// </summary>
    /// <returns>0 on success</returns>
    int CloseVideo();

    /// <summary>
    /// Close the open audio
    /// </summary>
    /// <returns>0 on success</returns>
    int CloseAudio();

    /// <summary>
    /// Set the subtitles to be parsed
    /// </summary>
    /// <param name="data">Subtitle data</param>
    /// <param name="codePage">Codepage to use</param>
    /// <returns>0 on success</returns>
    int SetSubtitles(string data, string? codePage);

    /// <summary>
    /// Allocate frame buffers
    /// </summary>
    /// <param name="numBuffers">Number of buffers to pre-allocate</param>
    /// <param name="maxCacheSize">Maximum cache size in megabytes</param>
    /// <returns>0 on success</returns>
    int AllocateBuffers(int numBuffers, int maxCacheSize);

    /// <summary>
    /// Allocate audio buffer
    /// </summary>
    /// <returns>0 on success</returns>
    int AllocateAudioBuffer();

    /// <summary>
    /// Free frame buffers
    /// </summary>
    /// <returns>0 on success</returns>
    int FreeBuffers();

    /// <summary>
    /// Get a frame
    /// </summary>
    /// <param name="frameNumber">Frame number to get</param>
    /// <param name="timestamp">Timestamp to get</param>
    /// <returns>Output frame</returns>
    unsafe FrameGroup* GetFrame(int frameNumber, long timestamp);

    /// <summary>
    /// Get the audio frame buffer
    /// </summary>
    /// <param name="progressCallback">Indexing progress callback</param>
    /// <returns>Audio frame</returns>
    unsafe AudioFrame* GetAudio(ProgressCallback? progressCallback = null);

    /// <summary>
    /// Get a visualization bitmap for the specified time that displays event bounds
    /// </summary>
    /// <param name="width">Width of the generated bitmap</param>
    /// <param name="height">Height of the generated bitmap</param>
    /// <param name="msPerPixel">Pixels per millisecond - Horizontal scale</param>
    /// <param name="amplitudeScale">Amplitude scale factor - Vertical scale</param>
    /// <param name="startMs">Time to start at</param>
    /// <param name="videoPlayheadMs">Timestamp of the current video frame</param>
    /// <param name="audioPlayheadMs">Timestamp of the current audio frame</param>
    /// <param name="eventBounds">Array of bounds of events to display, in milliseconds</param>
    /// <param name="eventBoundsLength">Length of the <paramref name="eventBounds"> array</paramref></param>
    /// <param name="selectedEventIndex">Index of the currently-selected event</param>
    /// <param name="style">Audio visualization style</param>
    /// <param name="waveformColorScheme">Color scheme to use for the waveform visualization</param>
    /// <param name="spectrumColorScheme">Color scheme to use for the spectrum visualization</param>
    /// <returns>Output bitmap</returns>
    unsafe Bitmap* GetVisualizationFrameEventsView(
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
    );

    /// <summary>
    /// Get a visualization bitmap for the specified time that displays syllables
    /// </summary>
    /// <param name="width">Width of the generated bitmap</param>
    /// <param name="height">Height of the generated bitmap</param>
    /// <param name="msPerPixel">Milliseconds per pixel - Horizontal scale</param>
    /// <param name="amplitudeScale">Amplitude scale factor - Vertical scale</param>
    /// <param name="startMs">Time to start at</param>
    /// <param name="videoPlayheadMs">Timestamp of the current video frame</param>
    /// <param name="audioPlayheadMs">Timestamp of the current audio frame</param>
    /// <param name="eventStartMs">Start time of the active event</param>
    /// <param name="eventEndMs">End time of the active event</param>
    /// <param name="syllables">Array of syllables</param>
    /// <param name="syllablesLength">Length of the <paramref name="syllables"> array</paramref></param>
    /// <param name="style">Audio visualization style</param>
    /// <param name="waveformColorScheme">Color scheme to use for the waveform visualization</param>
    /// <param name="spectrumColorScheme">Color scheme to use for the spectrum visualization</param>
    /// <returns>Output bitmap</returns>
    unsafe Bitmap* GetVisualizationFrameSyllablesView(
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
    );

    /// <summary>
    /// List of keyframes
    /// </summary>
    /// <returns></returns>
    int[] GetKeyframes();

    /// <summary>
    /// Timecode of each frame
    /// </summary>
    /// <returns></returns>
    long[] GetTimecodes();

    /// <summary>
    /// Time of the middle of each frame
    /// </summary>
    /// <returns></returns>
    long[] GetMidcodes();

    /// <summary>
    /// How long each frame is displayed for
    /// </summary>
    /// <returns></returns>
    long[] GetFrameIntervals();

    /// <summary>
    /// How many channels are in the audio
    /// </summary>
    /// <returns></returns>
    int GetChannelCount();

    /// <summary>
    /// Sample rate of the audio
    /// </summary>
    /// <returns></returns>
    int GetSampleRate();

    /// <summary>
    /// How many samples are in the audio
    /// </summary>
    /// <returns></returns>
    long GetSampleCount();

    /// <summary>
    /// Preload the fonts in a directory
    /// </summary>
    /// <param name="dirName">Path to the directory to load</param>
    /// <returns>0 on success</returns>
    int PreloadFontDirectory(string dirName);

    /// <summary>
    /// Profile the subtitles
    /// </summary>
    /// <param name="fromFrame">Frame to start profiling at</param>
    /// <param name="toFrame">Frame to end profiling at</param>
    /// <param name="width">Width of the rendering frame</param>
    /// <param name="height">Height of the rendering frame</param>
    /// <param name="progressCallback">Profiling progress callback</param>
    /// <returns>Array of profile points</returns>
    ProfilePoint[] ProfileSubtitles(
        int fromFrame,
        int toFrame,
        int width,
        int height,
        ProgressCallback? progressCallback = null
    );

    /// <summary>
    /// Set the maximum allowed texture size
    /// </summary>
    /// <param name="size">Texture size in pixels</param>
    void SetMaximumTextureSize(int size);

    /// <summary>
    /// Start a preview session. Does nothing if a session is already started.
    /// </summary>
    /// <param name="width">Width of the preview display</param>
    /// <param name="height">Height of the preview display</param>
    void StartPreviewSession(int width, int height);

    /// <summary>
    /// End the preview session. Does nothing if no session is in progress.
    /// </summary>
    void EndPreviewSession();

    /// <summary>
    /// Render a preview frame
    /// </summary>
    /// <param name="data">Subtitle data</param>
    /// <param name="codePage">Subtitle code page</param>
    /// <returns>Output bitmap, or <see langword="null"/> if session was not in progress</returns>
    unsafe Bitmap* GetPreviewFrame(string data, string? codePage);

    /// <summary>
    /// Clear the cache
    /// </summary>
    /// <param name="days">Expiration time</param>
    void CleanCache(uint days);

    /// <summary>
    /// Generic progress callback
    /// </summary>
    /// <param name="current">Current progress</param>
    /// <param name="total">Goal progress</param>
    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate void ProgressCallback(long current, long total);
}
