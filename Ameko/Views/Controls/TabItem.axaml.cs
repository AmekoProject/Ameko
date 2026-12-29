// SPDX-License-Identifier: GPL-3.0-only

using System;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Ameko.Messages;
using Ameko.ViewModels;
using Ameko.ViewModels.Controls;
using Ameko.ViewModels.Dialogs;
using Ameko.Views.Dialogs;
using AssCS;
using AssCS.History;
using Avalonia.Controls;
using Avalonia.Input.Platform;
using Avalonia.Media.Imaging;
using Avalonia.Platform.Storage;
using Avalonia.Threading;
using Holo.Configuration.Keybinds;
using Holo.Models;
using Holo.Providers;
using ReactiveUI;
using ReactiveUI.Avalonia;
using ReactiveUI.Primitives;
using ReactiveUI.Primitives.Disposables;

namespace Ameko.Views.Controls;

public partial class TabItem : ReactiveUserControl<TabItemViewModel>
{
    /// <summary>
    /// Show an async dialog window
    /// </summary>
    /// <param name="interaction">Interaction</param>
    /// <typeparam name="TDialog">Dialog type</typeparam>
    /// <typeparam name="TViewModel">ViewModel type</typeparam>
    private async Task DoShowDialogAsync<TDialog, TViewModel>(
        IInteractionContext<TViewModel, RxVoid> interaction
    )
        where TDialog : Window, new()
        where TViewModel : ViewModelBase
    {
        var window = TopLevel.GetTopLevel(this);
        if (window is null)
        {
            interaction.SetOutput(RxVoid.Default);
            return;
        }
        var dialog = new TDialog { DataContext = interaction.Input };
        await dialog.ShowDialog((Window)window);
        interaction.SetOutput(RxVoid.Default);
    }

    private async Task DoCopyEventsAsync(IInteractionContext<TabItemViewModel, string?> interaction)
    {
        var window = TopLevel.GetTopLevel(this);
        var selection = interaction.Input.Workspace.SelectionManager.SelectedEventCollection;
        if (window is null || selection.Count == 0)
        {
            interaction.SetOutput(string.Empty);
            return;
        }

        var output = string.Join(
            Environment.NewLine,
            selection.Select(e => e.AsAss(interaction.Input.Workspace.Document.Version))
        );
        await window.Clipboard!.SetTextAsync(output);
        interaction.SetOutput(output);
    }

    private async Task DoCopyPlaintextEventsAsync(
        IInteractionContext<TabItemViewModel, string?> interaction
    )
    {
        var window = TopLevel.GetTopLevel(this);
        var selection = interaction.Input.Workspace.SelectionManager.SelectedEventCollection;
        if (window is null || selection.Count == 0)
        {
            interaction.SetOutput(string.Empty);
            return;
        }

        var output = string.Join(Environment.NewLine, selection.Select(e => e.GetStrippedText()));
        await window.Clipboard!.SetTextAsync(output);
        interaction.SetOutput(output);
    }

    private async Task DoCutEventsAsync(IInteractionContext<TabItemViewModel, string?> interaction)
    {
        await DoCopyEventsAsync(interaction);

        // Do the cutting part
        var workspace = interaction.Input.Workspace;
        var eventManager = workspace.Document.EventManager;
        var selectionManager = workspace.SelectionManager;

        if (selectionManager.SelectedEventCollection.Count > 1)
        {
            // Remove all but the primary selection
            eventManager.Remove(
                selectionManager
                    .SelectedEventCollection.Where(e => e.Id != selectionManager.ActiveEvent.Id)
                    .Select(e => e.Id)
                    .ToList()
            );
        }
        // Get or create the next event to select
        var nextEvent =
            eventManager.GetBefore(selectionManager.ActiveEvent.Id)
            ?? eventManager.GetOrCreateAfter(selectionManager.ActiveEvent.Id);

        eventManager.Remove(selectionManager.ActiveEvent.Id);
        workspace.Commit(nextEvent, ChangeType.RemoveEvent);
        selectionManager.Select(nextEvent);
    }

    private async Task DoPasteEventsAsync(
        IInteractionContext<TabItemViewModel, string[]?> interaction
    )
    {
        var window = TopLevel.GetTopLevel(this);
        if (window is null)
        {
            interaction.SetOutput([]);
            return;
        }

        var output = await window.Clipboard!.TryGetTextAsync();
        if (output is null)
        {
            interaction.SetOutput([]);
            return;
        }

        if (string.IsNullOrWhiteSpace(output))
        {
            interaction.SetOutput([]);
            return;
        }

        interaction.SetOutput(output.Split(Environment.NewLine));
    }

    private async Task DoShowPasteOverDialogAsync(
        IInteractionContext<PasteOverDialogViewModel, PasteOverDialogClosedMessage> interaction
    )
    {
        var window = TopLevel.GetTopLevel(this);
        if (window is null)
        {
            interaction.SetOutput(new PasteOverDialogClosedMessage(EventField.None));
            return;
        }

        var dialog = new PasteOverDialog { DataContext = interaction.Input };
        var result = await dialog.ShowDialog<PasteOverDialogClosedMessage>((Window)window);
        interaction.SetOutput(result);
    }

    private async Task DoShowFileModifiedDialogAsync(
        IInteractionContext<
            FileModifiedDialogViewModel,
            FileModifiedDialogClosedMessage
        > interaction
    )
    {
        await Dispatcher.UIThread.InvokeAsync(async () =>
        {
            var window = TopLevel.GetTopLevel(this);
            if (window is null)
            {
                interaction.SetOutput(
                    new FileModifiedDialogClosedMessage(FileModifiedDialogClosedResult.Ignore)
                );
                return;
            }

            var dialog = new FileModifiedDialog { DataContext = interaction.Input };
            var result = await dialog.ShowDialog<FileModifiedDialogClosedMessage>((Window)window);
            interaction.SetOutput(result);
        });
    }

    private async Task DoShowSaveFrameAsDialogAsync(IInteractionContext<RxVoid, Uri?> interaction)
    {
        var window = TopLevel.GetTopLevel(this);
        if (window is null)
        {
            interaction.SetOutput(null);
            return;
        }

        var file = await window.StorageProvider.SaveFilePickerAsync(
            new FilePickerSaveOptions
            {
                Title = I18N.Other.FileDialog_SaveFrame_Title,
                FileTypeChoices =
                [
                    new FilePickerFileType(I18N.Other.FileDialog_FileType_Png)
                    {
                        Patterns = ["*.png"],
                    },
                ],
                SuggestedFileName = string.Empty,
            }
        );

        if (file is not null)
        {
            var path = file.Path;
            if (!Path.HasExtension(path.LocalPath))
                path = new Uri(Path.ChangeExtension(path.LocalPath, ".png"));

            interaction.SetOutput(path);
            return;
        }
        interaction.SetOutput(null);
    }

    private async Task DoCopyFrameAsync(IInteractionContext<byte[], RxVoid> interaction)
    {
        interaction.SetOutput(RxVoid.Default);

        var window = TopLevel.GetTopLevel(this);
        if (window is null)
            return;

        using var stream = new MemoryStream(interaction.Input);
        var bitmap = new Bitmap(stream);
        await window.Clipboard!.SetBitmapAsync(bitmap);
    }

    private async Task DoShowStyleEditor(
        IInteractionContext<StyleEditorDialogViewModel, StyleEditorDialogClosedMessage?> interaction
    )
    {
        var window = TopLevel.GetTopLevel(this);
        if (window is null)
        {
            interaction.SetOutput(null);
            return;
        }

        var editor = new StyleEditorDialog { DataContext = interaction.Input };
        var result = await editor.ShowDialog<StyleEditorDialogClosedMessage?>((Window)window);
        interaction.SetOutput(result);
    }

    public TabItem()
    {
        InitializeComponent();

        this.WhenActivated(disposables =>
        {
            if (ViewModel is not { } vm)
                return;
            // Alert that the working space has changed
            MessageBus.Current.SendMessage(new WorkingSpaceChangedMessage());
            // Listen for scroll messages (?)

            ApplyLayout(vm, vm.LayoutProvider.Current);
            AttachKeybinds(vm);
            TabItemEditorArea.EditBox.Focus();

            Dispatcher.UIThread.Post(
                () =>
                {
                    vm.Workspace.SelectionManager.EndSelectionChange();
                    vm.ProjectProvider.Current.EndSelectionChange();
                },
                DispatcherPriority.Background
            );
            // csharpier-ignore-start
            vm.CopyEvents.RegisterHandler(DoCopyEventsAsync).DisposeWith(disposables);
            vm.CopyPlaintextEvents.RegisterHandler(DoCopyPlaintextEventsAsync).DisposeWith(disposables);
            vm.CutEvents.RegisterHandler(DoCutEventsAsync).DisposeWith(disposables);
            vm.PasteEvents.RegisterHandler(DoPasteEventsAsync).DisposeWith(disposables);
            vm.ShowPasteOverDialog.RegisterHandler(DoShowPasteOverDialogAsync).DisposeWith(disposables);
            vm.ShowFileModifiedDialog.RegisterHandler(DoShowFileModifiedDialogAsync).DisposeWith(disposables);
            vm.ShowSpellcheckDialog.RegisterHandler(DoShowDialogAsync<SpellcheckDialog, SpellcheckDialogViewModel>).DisposeWith(disposables);
            vm.ShowStyleEditorWindow.RegisterHandler(DoShowStyleEditor).DisposeWith(disposables);
            vm.SaveFrameAs.RegisterHandler(DoShowSaveFrameAsDialogAsync).DisposeWith(disposables);
            vm.CopyFrame.RegisterHandler(DoCopyFrameAsync).DisposeWith(disposables);
            // csharpier-ignore-end

            vm.KeybindService.KeybindRegistrar.KeybindsChanged += OnKeybindsChanged;
            vm.LayoutProvider.LayoutChanged += OnLayoutChanged;

            Scope
                .Create(() =>
                {
                    vm.KeybindService.KeybindRegistrar.KeybindsChanged -= OnKeybindsChanged;
                    vm.LayoutProvider.LayoutChanged -= OnLayoutChanged;
                })
                .DisposeWith(disposables);
        });
    }

    private void OnKeybindsChanged(object? o, EventArgs eventArgs)
    {
        AttachKeybinds(ViewModel);
    }

    private void OnLayoutChanged(object? _, ILayoutProvider.LayoutChangedEventArgs args)
    {
        ApplyLayout(ViewModel, args.Layout);
    }

    private void ApplyLayout(TabItemViewModel? vm, Layout? layout)
    {
        if (vm is null || layout is null)
            return;

        vm.LayoutStateManager.ActivateLayout(layout);

        TabItemGrid.Children.RemoveAll(TabItemGrid.Children.OfType<GridSplitter>());

        TabItemGrid.ColumnDefinitions = new ColumnDefinitions(layout.ColumnDefinitions);
        TabItemGrid.RowDefinitions = new RowDefinitions(layout.RowDefinitions);

        vm.LayoutStateManager.GetRatios(out var columnRatios, out var rowRatios);
        ApplyColumnRatios(TabItemGrid.ColumnDefinitions, columnRatios);
        ApplyRowRatios(TabItemGrid.RowDefinitions, rowRatios);

        var video = layout.Video;
        TabItemVideoArea.IsVisible = video.IsVisible;
        TabItemVideoArea.SetValue(Grid.ColumnProperty, video.Column);
        TabItemVideoArea.SetValue(Grid.RowProperty, video.Row);
        TabItemVideoArea.SetValue(Grid.ColumnSpanProperty, video.ColumnSpan);
        TabItemVideoArea.SetValue(Grid.RowSpanProperty, video.RowSpan);

        var audio = layout.Audio;
        TabItemAudioArea.IsVisible = audio.IsVisible;
        TabItemAudioArea.SetValue(Grid.ColumnProperty, audio.Column);
        TabItemAudioArea.SetValue(Grid.RowProperty, audio.Row);
        TabItemAudioArea.SetValue(Grid.ColumnSpanProperty, audio.ColumnSpan);
        TabItemAudioArea.SetValue(Grid.RowSpanProperty, audio.RowSpan);

        var editor = layout.Editor;
        TabItemEditorArea.IsVisible = editor.IsVisible;
        TabItemEditorArea.SetValue(Grid.ColumnProperty, editor.Column);
        TabItemEditorArea.SetValue(Grid.RowProperty, editor.Row);
        TabItemEditorArea.SetValue(Grid.ColumnSpanProperty, editor.ColumnSpan);
        TabItemEditorArea.SetValue(Grid.RowSpanProperty, editor.RowSpan);

        var events = layout.Events;
        TabItemEventsArea.IsVisible = events.IsVisible;
        TabItemEventsArea.SetValue(Grid.ColumnProperty, events.Column);
        TabItemEventsArea.SetValue(Grid.RowProperty, events.Row);
        TabItemEventsArea.SetValue(Grid.ColumnSpanProperty, events.ColumnSpan);
        TabItemEventsArea.SetValue(Grid.RowSpanProperty, events.RowSpan);

        foreach (var split in layout.Splitters)
        {
            var splitter = new GridSplitter
            {
                ResizeDirection = split.IsVertical
                    ? GridResizeDirection.Columns
                    : GridResizeDirection.Rows,
                // Background = Brushes.Black,
            };
            splitter.SetValue(Grid.ColumnProperty, split.Column);
            splitter.SetValue(Grid.RowProperty, split.Row);
            splitter.SetValue(Grid.ColumnSpanProperty, split.ColumnSpan);
            splitter.SetValue(Grid.RowSpanProperty, split.RowSpan);
            splitter.DragCompleted += (_, _) =>
                Dispatcher.UIThread.Post(
                    () => CaptureLayoutSizeState(vm, layout),
                    DispatcherPriority.Background
                );
            TabItemGrid.Children.Add(splitter);
        }
    }

    private void CaptureLayoutSizeState(TabItemViewModel vm, Layout layout)
    {
        var columnSizes = TabItemGrid
            .ColumnDefinitions.Where(definition => definition.Width.IsStar)
            .Select(definition => definition.ActualWidth)
            .ToArray();
        var rowSizes = TabItemGrid
            .RowDefinitions.Where(definition => definition.Height.IsStar)
            .Select(definition => definition.ActualHeight)
            .ToArray();

        vm.LayoutStateManager.Update(
            layout,
            GetLayoutRatios(columnSizes),
            GetLayoutRatios(rowSizes)
        );
    }

    private static double[] GetLayoutRatios(double[] sizes)
    {
        var total = sizes.Sum();
        if (
            !double.IsFinite(total)
            || total <= 0
            || sizes.Any(size => !double.IsFinite(size) || size < 0)
        )
            return [];

        return sizes.Select(size => size / total).ToArray();
    }

    private static void ApplyColumnRatios(ColumnDefinitions definitions, double[]? ratios)
    {
        var starDefinitions = definitions.Where(definition => definition.Width.IsStar).ToArray();
        if (ratios is null || ratios.Length != starDefinitions.Length)
            return;

        var totalWeight = starDefinitions.Sum(definition => definition.Width.Value);
        for (var index = 0; index < starDefinitions.Length; index++)
        {
            starDefinitions[index].Width = new GridLength(
                ratios[index] * totalWeight,
                GridUnitType.Star
            );
        }
    }

    private static void ApplyRowRatios(RowDefinitions definitions, double[]? ratios)
    {
        var starDefinitions = definitions.Where(definition => definition.Height.IsStar).ToArray();
        if (ratios is null || ratios.Length != starDefinitions.Length)
            return;

        var totalWeight = starDefinitions.Sum(definition => definition.Height.Value);
        for (var index = 0; index < starDefinitions.Length; index++)
        {
            starDefinitions[index].Height = new GridLength(
                ratios[index] * totalWeight,
                GridUnitType.Star
            );
        }
    }

    private void AttachKeybinds(TabItemViewModel? vm)
    {
        if (vm is null)
            return;

        vm.CommandService.RegisterCommands(vm.Workspace.Id, vm);
        vm.KeybindService.RegisterCommands(vm.Workspace.Id);

        vm.KeybindService.AttachKeybinds(
            KeybindContext.Grid,
            TabItemEventsArea.EventsGrid,
            vm.Workspace.Id
        );
        vm.KeybindService.AttachKeybinds(KeybindContext.Editor, TabItemEditorArea, vm.Workspace.Id);
        vm.KeybindService.AttachKeybinds(KeybindContext.Video, TabItemVideoArea, vm.Workspace.Id);
        vm.KeybindService.AttachKeybinds(KeybindContext.Audio, TabItemAudioArea, vm.Workspace.Id);

        vm.KeybindService.AttachScriptKeybinds(
            vm.ExecuteScriptCommand,
            KeybindContext.Grid,
            TabItemEventsArea
        );
        vm.KeybindService.AttachScriptKeybinds(
            vm.ExecuteScriptCommand,
            KeybindContext.Editor,
            TabItemEditorArea
        );
        vm.KeybindService.AttachScriptKeybinds(
            vm.ExecuteScriptCommand,
            KeybindContext.Video,
            TabItemVideoArea
        );
        vm.KeybindService.AttachScriptKeybinds(
            vm.ExecuteScriptCommand,
            KeybindContext.Audio,
            TabItemAudioArea
        );

        // Inform the Main Window that tab item commands are ready
        MessageBus.Current.SendMessage(new TabItemCommandsRegisteredMessage());
    }
}
