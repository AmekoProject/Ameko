// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.Linq;
using System.Threading.Tasks;
using Ameko.Views.Sdk;
using Ameko.Views.Windows;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Threading;
using Holo.Models;
using Holo.Providers;
using Holo.Scripting.Models;
using Material.Icons;

namespace Ameko.Services;

/// <summary>
/// Service for displaying message boxes
/// </summary>
/// <param name="mainWindow">Application main window</param>
public class MessageBoxService(MainWindow mainWindow) : IMessageBoxService
{
    /// <inheritdoc />
    public Task<MsgBoxButton?> ShowAsync(
        string title,
        string text,
        MaterialIconKind iconKind = MaterialIconKind.Info
    )
    {
        return Dispatcher.UIThread.InvokeAsync(() =>
        {
            var box = new MessageBox(title, text, iconKind: iconKind);
            return box.ShowDialog<MsgBoxButton?>(FindParentWindow());
        });
    }

    /// <inheritdoc />
    public Task<MsgBoxButton?> ShowAsync(
        string title,
        string text,
        MsgBoxButtonSet buttonSet,
        MsgBoxButton primary,
        MaterialIconKind iconKind = MaterialIconKind.Info
    )
    {
        return Dispatcher.UIThread.InvokeAsync(() =>
        {
            var box = new MessageBox(title, text, buttonSet, primary, iconKind);
            return box.ShowDialog<MsgBoxButton?>(FindParentWindow());
        });
    }

    /// <inheritdoc />
    public Task<(MsgBoxButton, string)?> ShowInputAsync(
        string title,
        string text,
        string initialText,
        MsgBoxButtonSet buttonSet,
        MsgBoxButton primary,
        MaterialIconKind iconKind = MaterialIconKind.Information
    )
    {
        return Dispatcher.UIThread.InvokeAsync<(MsgBoxButton, string)?>(async () =>
        {
            var box = new InputBox(title, text, initialText, buttonSet, primary, iconKind);
            var result = await box.ShowDialog<MsgBoxButton?>(mainWindow);
            return result is null ? null : (result.Value, box.InputText);
        });
    }

    /// <inheritdoc />
    public Task<MsgBoxButton?> ShowAsync(InstallationResult result)
    {
        return Dispatcher.UIThread.InvokeAsync(() =>
        {
            var box = new MessageBox(
                I18N.PkgMan.PkgManWindow_Title,
                result switch
                {
                    InstallationResult.Success => I18N.PkgMan.PkgMan_Result_Success,
                    InstallationResult.Failure => I18N.PkgMan.PkgMan_Result_Failure,
                    InstallationResult.DependencyNotFound => I18N.PkgMan.PkgMan_Result_DepNotFound,
                    InstallationResult.AlreadyInstalled =>
                        I18N.PkgMan.PkgMan_Result_AlreadyInstalled,
                    InstallationResult.FilesystemFailure => I18N.PkgMan.PkgMan_Result_FS_Failure,
                    InstallationResult.NotInstalled => I18N.PkgMan.PkgMan_Result_NotInstalled,
                    InstallationResult.InvalidName => I18N.PkgMan.PkgMan_Result_InvalidName,
                    InstallationResult.IsRequiredDependency =>
                        I18N.PkgMan.PkgMan_Result_IsRequiredDep,
                    _ => throw new ArgumentOutOfRangeException(nameof(result)),
                },
                MsgBoxButtonSet.Ok,
                MsgBoxButton.Ok,
                result switch
                {
                    InstallationResult.Success => MaterialIconKind.CheckBold,
                    _ => MaterialIconKind.ExclamationThick,
                }
            );
            return box.ShowDialog<MsgBoxButton?>(FindParentWindow());
        });
    }

    /// <summary>
    /// Get the presumed parent window of the message box
    /// </summary>
    /// <returns>Window object to use</returns>
    private Window FindParentWindow()
    {
        if (
            Application.Current?.ApplicationLifetime
            is not IClassicDesktopStyleApplicationLifetime desktop
        )
            return mainWindow;

        // Use the window the user is currently interacting with
        var active = desktop.Windows.LastOrDefault(w => w is { IsActive: true, IsVisible: true });
        if (active is not null)
            return active;

        // App isn't focused, follow chain of owned windows down from the main window
        Window parent = mainWindow;
        while (parent.OwnedWindows.LastOrDefault(w => w.IsVisible) is { } child)
            parent = child;
        return parent;
    }
}
