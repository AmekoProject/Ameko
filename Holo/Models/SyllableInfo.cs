// SPDX-License-Identifier: MPL-2.0

using System.Runtime.InteropServices;
using System.Text;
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
        var buffer = new Span<byte>(info.Text, MaxTextSize);
        var written = 0;
        foreach (var rune in syl.InnerText.EnumerateRunes())
        {
            if (rune.Utf8SequenceLength > MaxTextSize - 1 - written)
                break;

            written += rune.EncodeToUtf8(buffer[written..]);
        }
        buffer[written] = 0;

        return info;
    }
}
