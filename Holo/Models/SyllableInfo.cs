// SPDX-License-Identifier: MPL-2.0

using System.Runtime.InteropServices;
using System.Text;
using System.Text.Unicode;
using AssCS.Overrides;

namespace Holo.Models;

/// <summary>
/// Information about a syllable
/// </summary>
[StructLayout(LayoutKind.Sequential)]
public unsafe struct SyllableInfo
{
    /// <summary>
    /// Duration in milliseconds
    /// </summary>
    public long Duration;

    /// <summary>
    /// Inner text content (Excluding tags)
    /// </summary>
    public fixed byte Text[MaxTextSize];

    private const int MaxTextSize = 48; // Includes null terminator

    /// <summary>
    /// Build a SyllableInfo
    /// </summary>
    /// <param name="syl">Syllable object</param>
    /// <returns>Thin SyllableInfo</returns>
    public static SyllableInfo From(Syllable syl)
    {
        var info = new SyllableInfo { Duration = syl.Duration * 10 };
        Utf8.FromUtf16(syl.InnerText, new Span<byte>(info.Text, MaxTextSize - 1), out _, out _);
        return info;
    }
}
