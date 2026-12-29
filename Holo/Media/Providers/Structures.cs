// SPDX-License-Identifier: MPL-2.0

using System.Runtime.InteropServices;
using Holo.Models;

#pragma warning disable CS1591 // Missing XML comment for publicly visible type or member

namespace Holo.Media.Providers;

[StructLayout(LayoutKind.Sequential)]
public unsafe struct FrameGroup
{
    public VideoFrame* VideoFrame;
    public SubtitleFrame* SubtitleFrame;
    public int Refcount;
}

[StructLayout(LayoutKind.Sequential)]
public struct VideoFrame
{
    public int FrameNumber;
    public long Timestamp;
    public int Width;
    public int Height;
    public int Pitch;
    public int Flipped;
    public unsafe byte* Data;
    public int Valid;
}

[StructLayout(LayoutKind.Sequential)]
public struct SubtitleFrame
{
    public uint Hash;
    public long Timestamp;
    public int Width;
    public int Height;
    public TextureAtlas Atlas;
}

[StructLayout(LayoutKind.Sequential)]
public struct AudioFrame
{
    public unsafe short* Data;
    public long Length;
    public int ChannelCount;
    public long SampleCount;
    public int SampleRate;
    public long DurationMillis;
    public int Valid;
}

[StructLayout(LayoutKind.Sequential)]
public struct TrackInfo
{
    public int Index;

    [MarshalAs(UnmanagedType.LPUTF8Str)]
    public string Codec;

    [MarshalAs(UnmanagedType.LPUTF8Str)]
    public string? Language;

    [MarshalAs(UnmanagedType.LPUTF8Str)]
    public string? Title;
}

[StructLayout(LayoutKind.Sequential)]
public struct Bitmap
{
    public int Width;
    public int Height;
    public int Pitch;
    public nuint Capacity;
    public unsafe byte* Data;
    public int Refcount;
}

[StructLayout(LayoutKind.Sequential)]
public struct TextureAtlas
{
    public int Width;
    public int Height;
    public int Pitch;
    public unsafe byte* Data;
    public unsafe TextureAtlasRegion* Regions;
    public int RegionCount;
    public int UsedWidth;
    public int UsedHeight;
}

[StructLayout(LayoutKind.Sequential)]
public struct TextureAtlasRegion
{
    public int DstX;
    public int DstY;
    public int AtlasX;
    public int AtlasY;
    public int Width;
    public int Height;
    public uint Color;
}

[StructLayout(LayoutKind.Sequential)]
public struct ProfilePoint
{
    public int Frame;
    public long Timestamp;
    public double RenderTimeMs;
    public int ImageSize;
    public int ImageCount;
}

[StructLayout(LayoutKind.Sequential)]
public struct VisualizationEventsViewParams
{
    public double MsPerPixel;
    public double AmplitudeScale;
    public long StartMs;
    public long VideoPlayheadMs;
    public long AudioPlayheadMs;
    public unsafe long* EventBounds;
    public int EventBoundsLength;
    public int SelectedEventIndex;
    public int ViewStyle;
    public int WaveformColorScheme;
    public int SpectrumColorScheme;
}

[StructLayout(LayoutKind.Sequential)]
public struct VisualizationSyllablesViewParams
{
    public double MsPerPixel;
    public double AmplitudeScale;
    public long StartMs;
    public long VideoPlayheadMs;
    public long AudioPlayheadMs;
    public long EventStartMs;
    public long EventEndMs;
    public unsafe SyllableInfo* Syllables;
    public int SyllablesLength;
    public int ViewStyle;
    public int WaveformColorScheme;
    public int SpectrumColorScheme;
}
