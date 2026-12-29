// SPDX-License-Identifier: MPL-2.0

namespace Holo.Media;

/// <summary>
/// Color scheme to use for the spectrum audio visualization
/// </summary>
public enum SpectrumColorScheme
{
    /// <summary>
    /// Ameko's default spectrum colors
    /// </summary>
    Rose = 0,

    /// <summary>
    /// Aegisub's default spectrum colors, based on Icy Blue
    /// </summary>
    Glacier = 1,

    /// <summary>
    /// A green option for nature lovers
    /// </summary>
    Aurora = 2,
}

/// <summary>
/// Color scheme to use for the waveform audio visualization
/// </summary>
public enum WaveformColorScheme
{
    /// <summary>
    /// Ameko's default waveform color
    /// </summary>
    Melon = 0,

    /// <summary>
    /// A pink waveform option
    /// </summary>
    Sakura = 1,

    /// <summary>
    /// A yellow-gold waveform option
    /// </summary>
    Yuzu = 2,
}
