// SPDX-License-Identifier: MPL-2.0

using System.Windows.Input;
using Holo.Configuration.Keybinds;
using Holo.Models;
using Holo.Providers;
using NSubstitute;

namespace Holo.Tests;

public class CommandRegistrarTests
{
    [Test]
    public async Task RegisterCommand_ReplacesCommandForExistingName()
    {
        var registrar = new CommandRegistrar();
        registrar.CreateContext(1);

        var originalCommand = Substitute.For<ICommand>();
        var replacementCommand = Substitute.For<ICommand>();

        registrar.RegisterCommand(
            1,
            new CommandMetadata
            {
                Command = originalCommand,
                QualifiedName = "test.command",
                DefaultKey = "Ctrl+C",
                DefaultContext = KeybindContext.Grid,
                PaletteEnabled = true,
            }
        );
        var result = registrar.RegisterCommand(
            1,
            new CommandMetadata
            {
                Command = replacementCommand,
                QualifiedName = "test.command",
                DefaultKey = "Ctrl+C",
                DefaultContext = KeybindContext.Grid,
                PaletteEnabled = true,
            }
        );

        await Assert.That(result).IsTrue();
        await Assert
            .That(
                ReferenceEquals(
                    registrar.GetCommandsForContext(1)["test.command"],
                    replacementCommand
                )
            )
            .IsTrue();

        var metadata = registrar.GetMetadataForContext(1);
        await Assert.That(metadata.Count).IsEqualTo(1);
        await Assert.That(ReferenceEquals(metadata.Single().Command, replacementCommand)).IsTrue();
    }

    [Test]
    public async Task CommandsRemainScopedWhenSwitchingContexts()
    {
        var registrar = new CommandRegistrar();
        registrar.CreateContext(1);
        registrar.CreateContext(2);

        var firstTabCommand = Substitute.For<ICommand>();
        var secondTabCommand = Substitute.For<ICommand>();
        registrar.RegisterCommand(
            1,
            new CommandMetadata
            {
                Command = firstTabCommand,
                QualifiedName = "test.command",
                DefaultKey = "Ctrl+C",
                DefaultContext = KeybindContext.Grid,
                PaletteEnabled = true,
            }
        );
        registrar.RegisterCommand(
            2,
            new CommandMetadata
            {
                Command = secondTabCommand,
                QualifiedName = "test.command",
                DefaultKey = "Ctrl+C",
                DefaultContext = KeybindContext.Grid,
                PaletteEnabled = true,
            }
        );

        var commands = registrar.GetCommandsForContext(1);
        await Assert.That(ReferenceEquals(commands["test.command"], firstTabCommand)).IsTrue();

        commands = registrar.GetCommandsForContext(2);
        await Assert.That(ReferenceEquals(commands["test.command"], secondTabCommand)).IsTrue();

        commands = registrar.GetCommandsForContext(1);
        await Assert.That(ReferenceEquals(commands["test.command"], firstTabCommand)).IsTrue();
    }
}
