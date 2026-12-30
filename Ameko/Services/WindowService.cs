// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.Linq;
using System.Threading.Tasks;
using Ameko.Utilities;
using Ameko.ViewModels.Windows;
using Ameko.Views.Windows;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Platform;
using Avalonia.Threading;
using Holo.Providers;

namespace Ameko.Services;

public class WindowService(IViewModelFactory vmFactory, MainWindow mainWindow) : IWindowService
{
    /// <inheritdoc />
    public void ShowWindow(
        object window,
        int? width = null,
        int? height = null,
        bool canResize = false
    )
    {
        if (window is not Window win)
            throw new ArgumentException("Alleged window is not a window!");

        win.Icon = new WindowIcon(
            AssetLoader.Open(new Uri("avares://Ameko/Assets/Ameko-Simplified-BG-64.ico"))
        );
        win.WindowStartupLocation = WindowStartupLocation.CenterScreen;
        win.CanResize = canResize;
        CalculateSize(win, width, height);

        Dispatcher.UIThread.InvokeAsync(() => win.ShowDialog(mainWindow));
    }

    /// <inheritdoc />
    public Task ShowDialogAsync(
        object window,
        int? width = null,
        int? height = null,
        bool canResize = false
    )
    {
        if (window is not Window win)
            throw new ArgumentException("Alleged window is not a window!");

        win.Icon = new WindowIcon(
            AssetLoader.Open(new Uri("avares://Ameko/Assets/Ameko-Simplified-BG-64.ico"))
        );
        win.WindowStartupLocation = WindowStartupLocation.CenterScreen;
        win.ShowInTaskbar = false;
        win.CanResize = canResize;
        CalculateSize(win, width, height);
        return Dispatcher.UIThread.InvokeAsync(() => win.ShowDialog(FindParentWindow()));
    }

    /// <inheritdoc />
    public Task<T?> ShowDialogAsync<T>(
        object window,
        int? width = null,
        int? height = null,
        bool canResize = false
    )
        where T : class
    {
        if (window is not Window win)
            throw new ArgumentException("Alleged window is not a window!");

        win.Icon = new WindowIcon(
            AssetLoader.Open(new Uri("avares://Ameko/Assets/Ameko-Simplified-BG-64.ico"))
        );
        win.WindowStartupLocation = WindowStartupLocation.CenterScreen;
        win.ShowInTaskbar = false;
        win.CanResize = canResize;
        CalculateSize(win, width, height);
        return Dispatcher.UIThread.InvokeAsync(() => win.ShowDialog<T?>(FindParentWindow()));
    }

    /// <inheritdoc />
    public void ShowHelpWindow(string qualifiedName)
    {
        var vm = vmFactory.Create<HelpWindowViewModel>(qualifiedName);
        var win = new HelpWindow { DataContext = vm };
        Dispatcher.UIThread.InvokeAsync(() => win.Show());
    }

    /// <summary>
    /// Calculate the size of the window
    /// </summary>
    private static void CalculateSize(Window window, int? width, int? height)
    {
        if (!width.HasValue && !height.HasValue)
            window.SizeToContent = SizeToContent.WidthAndHeight;
        else
        {
            if (width.HasValue)
                window.Width = width.Value;
            else
                window.SizeToContent = SizeToContent.Width;
            if (height.HasValue)
                window.Height = height.Value;
            else
                window.SizeToContent = SizeToContent.Height;
        }
    }

    /// <summary>
    /// Get the presumed parent window of the dialog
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
