// SPDX-License-Identifier: MPL-2.0

namespace Holo.Media;

/// <summary>
/// Color scheme to use for the spectrum audio visualization
/// </summary>
public enum SpectrumColorScheme
{
    /// <summary>
    /// Ameko's default spectrum colors, based on Icy Blue
    /// </summary>
    IcyPink = 0,

    /// <summary>
    /// Aegisub's default spectrum colors
    /// </summary>
    IcyBlue = 1,

    /// <summary>
    /// A green option based on Icy Blue for nature lovers
    /// </summary>
    IcyGreen = 2,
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
