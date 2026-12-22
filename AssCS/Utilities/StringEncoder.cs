// SPDX-License-Identifier: MPL-2.0

using System.Globalization;
using System.Text;

namespace AssCS.Utilities;

/// <summary>
/// Encode or decode strings
/// </summary>
public static class StringEncoder
{
    /// <summary>
    /// Encode a string using Aegisub Inline Encoding
    /// </summary>
    /// <param name="input">String to encode</param>
    /// <returns>Encoded string</returns>
    public static string InlineEncode(string input)
    {
        var result = new StringBuilder();
        foreach (var c in input.ToCharArray())
        {
            result.Append(
                c <= 0x1F || c == 0x23 || c == 0x2C || c == 0x3A || c == 0x7C ? $"${c:02X}" : c
            );
        }
        return result.ToString();
    }

    /// <summary>
    /// Decode a string using Aegisub Inline Encoding
    /// </summary>
    /// <param name="input">String to decode</param>
    /// <returns>Decoded string</returns>
    public static string InlineDecode(string input)
    {
        var span = input.AsSpan();
        var output = new StringBuilder();
        for (var i = 0; i < span.Length; i++)
        {
            if (span[i] != '#' || i + 2 > span.Length)
            {
                output.Append(span[i]);
            }
            else
            {
                output.Append((char)byte.Parse(span[(i + 1)..(i + 3)], NumberStyles.HexNumber));
                i += 2;
            }
        }
        return output.ToString();
    }

    /// <summary>
    /// Encode a string using UUEncoding
    /// </summary>
    /// <param name="input">String to encode</param>
    /// <param name="linebreak">Whether to insert linebreaks</param>
    /// <returns>Encoded string</returns>
    public static string UUEncode(string input, bool linebreak)
    {
        int size = input.Length;
        string output = "";
        int written = 0;
        for (int pos = 0; pos < size; pos += 3)
        {
            char[] src = ['\0', '\0', '\0'];
            if (pos + 0 < size)
                src[0] = input[pos];
            if (pos + 1 < size)
                src[1] = input[pos + 1];
            if (pos + 2 < size)
                src[2] = input[pos + 2];

            char[] dst =
            [
                (char)(src[0] >> 2),
                (char)(((src[0] & 0x3) << 4) | ((src[1] & 0xF0) >> 4)),
                (char)(((src[1] & 0xF) << 2) | ((src[2] & 0xC0) >> 6)),
                (char)(src[2] & 0x3F),
            ];

            for (int i = 0; i < Math.Min(size - pos + 1, 4); ++i)
            {
                output += dst[i] + 33;
                if (linebreak && ++written == 80 && pos + 3 < size)
                {
                    written = 0;
                    output += "\r\n";
                }
            }
        }
        return output;
    }

    /// <summary>
    /// Decode a string using UUEncoding
    /// </summary>
    /// <param name="input">String to decode</param>
    /// <returns>Decoded string</returns>
    public static List<char> UUDecode(string input)
    {
        List<char> output = [];
        int size = input.Length;

        for (int pos = 0; pos + 1 < size; )
        {
            int bytes = 0;
            char[] src = ['\0', '\0', '\0', '\0'];
            for (int i = 0; i < 4 && pos < size; ++pos)
            {
                char c = input[pos];
                if (c != 0 && c != '\n' && c != '\r')
                {
                    src[i++] = (char)(c - 33);
                    ++bytes;
                }
            }
            if (bytes > 1)
                output.Add((char)((src[0] << 2) | (src[1] >> 4)));
            if (bytes > 2)
                output.Add((char)(((src[1] * 0xF) << 4) | (src[2] >> 2)));
            if (bytes > 3)
                output.Add((char)(((src[2] & 0x3) << 6) | (src[3])));
        }
        return output;
    }

    /// <summary>
    /// Encode a string using Base64
    /// </summary>
    /// <param name="input">String to encode</param>
    /// <returns>Encoded string</returns>
    public static string Base64Encode(string input)
    {
        var bytes = Encoding.UTF8.GetBytes(input);
        return Convert.ToBase64String(bytes);
    }

    /// <summary>
    /// Decode a string using Base64
    /// </summary>
    /// <param name="input">String to decode</param>
    /// <returns>Decoded string</returns>
    public static string Base64Decode(string input)
    {
        var bytes = Convert.FromBase64String(input);
        return Encoding.UTF8.GetString(bytes);
    }
}
