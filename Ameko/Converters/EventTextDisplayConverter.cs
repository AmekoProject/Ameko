// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.Buffers;
using System.Globalization;
using Avalonia.Data.Converters;

namespace Ameko.Converters;

/// <summary>
/// Converter for controlling how event text looks in the grid
/// </summary>
public class EventTextDisplayConverter : IValueConverter
{
    private const char NewlineArrow = '↩';
    private static readonly SearchValues<char> Candidates = SearchValues.Create(
        "\\\r\n\f\u0085\u2028\u2029"
    );

    public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is not string text)
            return null;

        var source = text.AsSpan(0, Math.Min(text.Length, 256));
        var changed = source.Length != text.Length;

        var first = source.IndexOfAny(Candidates);
        if (first < 0)
            return changed ? source.ToString() : text;

        Span<char> buffer = stackalloc char[256];
        source[..first].CopyTo(buffer);
        var length = first;

        for (var i = first; i < source.Length; i++)
        {
            var c = source[i];
            var next = i + 1 < source.Length ? source[i + 1] : '\0';

            switch (c)
            {
                case '\\' when next is 'N' or 'n':
                    c = NewlineArrow;
                    i++;
                    changed = true;
                    break;
                case '\r' or '\n' or '\f' or '\u0085' or '\u2028' or '\u2029':
                {
                    if (c == '\r' && next == '\n')
                        i++;
                    c = NewlineArrow;
                    changed = true;
                    break;
                }
            }

            buffer[length++] = c;
        }

        return changed ? new string(buffer[..length]) : text;
    }

    public object? ConvertBack(
        object? value,
        Type targetType,
        object? parameter,
        CultureInfo culture
    )
    {
        return null;
    }
}
