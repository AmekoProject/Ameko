// SPDX-License-Identifier: MPL-2.0

using System.Globalization;
using AssCS;
using AssCS.IO;
using Holo.Media.Providers;

namespace Holo.Media;

/// <summary>
/// Like the <see cref="MediaController"/> but for previewing
/// </summary>
public sealed class PreviewController : BindableBase, IDisposable
{
    // ReSharper disable once InconsistentNaming
    private static readonly AssWriter _assWriter = new(new ConsumerInfo("", "", ""));

    private readonly ISourceProvider _provider;
    private readonly Lock _requestLock = new();
    private bool _disposed;

    /// <summary>
    /// Width of the preview
    /// </summary>
    public int Width { get; private set; }

    /// <summary>
    /// Height of the preview
    /// </summary>
    public int Height { get; private set; }

    /// <summary>
    /// If media operations are to be enabled
    /// </summary>
    public bool IsEnabled { get; }

    /// <summary>
    /// Start a preview session
    /// </summary>
    /// <param name="width">Preview width</param>
    /// <param name="height">Preview height</param>
    public void StartSession(int width, int height)
    {
        if (!IsEnabled)
            return;
        _provider.StartPreviewSession(width, height);

        Width = width;
        Height = height;
    }

    /// <summary>
    /// Get the preview frame for a style
    /// </summary>
    /// <param name="style">Style to generate a preview for</param>
    /// <param name="text">Text to use in the preview</param>
    /// <param name="destination">Where to copy the image data to</param>
    /// <param name="destinationStride">Stride of the output bitmap</param>
    /// <returns><see langword="true"/> if successful</returns>
    public unsafe bool RenderPreview(
        Style style,
        string text,
        nint destination,
        int destinationStride
    )
    {
        if (!IsEnabled || _disposed)
            return false;

        var preview = style.Clone();
        preview.Name = "Preview";
        preview.Alignment = 5;

        var doc = new Document(initDefault: false);
        doc.ScriptInfoManager.Set("PlayResX", Width.ToString(CultureInfo.InvariantCulture));
        doc.ScriptInfoManager.Set("PlayResY", Height.ToString(CultureInfo.InvariantCulture));
        doc.ScriptInfoManager.Set("ScaledBorderAndShadow", "yes");
        doc.StyleManager.Add(preview);
        doc.EventManager.AddFirst(new Event(0) { Style = "Preview", Text = text });
        var subtitles = _assWriter.Write(doc);

        lock (_requestLock)
        {
            if (_disposed)
                return false;

            var frame = _provider.GetPreviewFrame(subtitles, null);
            if (frame is null)
                return false;

            var rowBytes = frame->Width * 4;
            for (var y = 0; y < frame->Height; y++)
            {
                Buffer.MemoryCopy(
                    frame->Data + y * frame->Pitch,
                    (byte*)destination + y * destinationStride,
                    rowBytes,
                    rowBytes
                );
            }
            return true;
        }
    }

    /// <summary>
    /// Controls subtitle previews
    /// </summary>
    /// <param name="provider">Source Provider to use</param>
    public PreviewController(ISourceProvider provider)
    {
        _provider = provider;

        IsEnabled = _provider.Initialize() == 0;
    }

    /// <inheritdoc />
    public void Dispose()
    {
        if (!IsEnabled || _disposed)
            return;

        lock (_requestLock)
        {
            _provider.EndPreviewSession();
            _disposed = true;
        }
    }
}
