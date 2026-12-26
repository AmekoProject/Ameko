// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.Globalization;
using AssCS;
using Avalonia.Data;
using Avalonia.Data.Converters;

namespace Ameko.Converters;

/// <summary>
/// Converts formatted time strings to a <see cref="AssCS.Time"/> object
/// </summary>
public class AssTimeConverter : IValueConverter
{
    public static readonly AssTimeConverter Instance = new();

    public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        return value is Time t ? t.AsAss() : null;
    }

    public object? ConvertBack(
        object? value,
        Type targetType,
        object? parameter,
        CultureInfo culture
    )
    {
        try
        {
            return Time.FromAss(value as string ?? "");
        }
        catch (Exception ex) when (ex is ArgumentException or FormatException or OverflowException)
        {
            return new BindingNotification(ex, BindingErrorType.DataValidationError);
        }
    }
}
