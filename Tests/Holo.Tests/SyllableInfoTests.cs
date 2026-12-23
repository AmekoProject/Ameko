// SPDX-License-Identifier: MPL-2.0

using System.Text;
using AssCS.Overrides;
using AssCS.Overrides.Blocks;
using Holo.Models;

namespace Holo.Tests;

public class SyllableInfoTests
{
    [Test]
    public async Task From_TruncatesAtUtf8CodePointBoundaryAndNullTerminates()
    {
        var text = new string('a', 44) + "😀tail";
        var syllable = Syllable.FromTagName("k");
        syllable.Blocks.Add(new PlainBlock(text));

        var bytes = ReadTextBytes(SyllableInfo.From(syllable));
        var terminator = Array.IndexOf(bytes, (byte)0);

        await Assert.That(terminator).IsEqualTo(44);
        await Assert
            .That(Encoding.UTF8.GetString(bytes, 0, terminator))
            .IsEqualTo(new string('a', 44));
    }

    [Test]
    public async Task FromNullTerminatesWhenTextFillsTheAvailablePayload()
    {
        var text = new string('a', 43) + "😀";
        var syllable = Syllable.FromTagName("k");
        syllable.Blocks.Add(new PlainBlock(text));

        var bytes = ReadTextBytes(SyllableInfo.From(syllable));
        var terminator = Array.IndexOf(bytes, (byte)0);

        await Assert.That(terminator).IsEqualTo(47);
        await Assert.That(Encoding.UTF8.GetString(bytes, 0, terminator)).IsEqualTo(text);
    }

    private static unsafe byte[] ReadTextBytes(SyllableInfo info)
    {
        var bytes = new byte[48];
        byte* text = info.Text;
        new ReadOnlySpan<byte>(text, bytes.Length).CopyTo(bytes);
        return bytes;
    }
}
