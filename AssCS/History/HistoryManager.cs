// SPDX-License-Identifier: MPL-2.0

using System.Diagnostics.CodeAnalysis;

namespace AssCS.History;

/// <summary>
/// Manage history operations for a document
/// </summary>
public class HistoryManager(
    EventManager eventManager,
    StyleManager styleManager,
    ExtradataManager extradataManager
) : BindableBase
{
    private const int MaxHistoryDepth = 64;

    private readonly Lock _lock = new();
    private readonly LinkedList<Commit> _history = [];
    private readonly Stack<Commit> _future = [];

    /// <summary>
    /// Next commit ID
    /// </summary>
    private int NextId => field++;

    /// <summary>
    /// If there is history to undo
    /// </summary>
    public bool CanUndo
    {
        get
        {
            lock (_lock)
                return _history.Count >= 2;
        }
    }

    /// <summary>
    /// If there is future to redo
    /// </summary>
    public bool CanRedo
    {
        get
        {
            lock (_lock)
                return _future.Count > 0;
        }
    }

    /// <summary>
    /// The type of the most recent commit, used for coalescing
    /// </summary>
    public ChangeType LastCommitType { get; private set; }

    /// <summary>
    /// Time the last commit occured at
    /// </summary>
    public DateTimeOffset LastCommitTime { get; private set; }

    /// <summary>
    /// Commit the current state to history
    /// </summary>
    /// <remarks>
    /// Side effect: Clears future stack
    /// </remarks>
    /// <param name="type">Change type</param>
    /// <param name="selection">Selected event IDs</param>
    /// <returns>ID of the commit</returns>
    public int Commit(ChangeType type, IReadOnlyList<int>? selection = null)
    {
        int id;
        lock (_lock)
        {
            var commit = CreateCommit(type, selection);
            PushHistory(commit);

            LastCommitTime = DateTimeOffset.Now;
            LastCommitType = type;
            _future.Clear();
            id = commit.Id;
        }

        NotifyAbilitiesChanged();
        return id;
    }

    /// <summary>
    /// Commit an event modification to history
    /// </summary>
    /// <remarks>
    /// Side effect: Clears future stack
    /// </remarks>
    /// <param name="type">Change type</param>
    /// <param name="target">The new state of the modified event</param>
    /// <param name="coalesce">Whether to amend the previous commit or not</param>
    /// <param name="selection">Selected event IDs</param>
    /// <returns>ID of the commit</returns>
    /// <exception cref="InvalidOperationException">If an amend is attempted where disallowed</exception>
    public int Commit(
        ChangeType type,
        Event target,
        bool coalesce = false,
        IReadOnlyList<int>? selection = null
    )
    {
        int id;
        lock (_lock)
        {
            Commit commit;
            if (coalesce)
            {
                if (!CanUndo || _history.Last?.Value is not { } latest)
                    throw new InvalidOperationException(
                        "Cannot amend, no commits in the undo stack!"
                    );
                if (type != ChangeType.ModifyEventText && type != ChangeType.ModifyEventMeta)
                    throw new InvalidOperationException("Cannot amend non-Modify changes!");
                if (latest.Type != type)
                    throw new InvalidOperationException("Cannot amend to a different change type!");
                commit = latest;
            }
            else
                commit = CreateCommit(type, selection);

            // Perform the coalescing
            if (coalesce && commit.Events.TryGetValue(target.Id, out var modEvent))
            {
                modEvent.SetFields(EventField.All, target);
            }
            else
                PushHistory(commit);

            LastCommitTime = DateTimeOffset.Now;
            LastCommitType = type;
            _future.Clear();
            id = commit.Id;
        }

        NotifyAbilitiesChanged();
        return id;
    }

    /// <summary>
    /// Commit a style modification to history
    /// </summary>
    /// <remarks>
    /// Side effect: Clears future stack
    /// </remarks>
    /// <param name="target">The new state of the modified style</param>
    /// <param name="coalesce">Whether to amend the previous commit or not</param>
    /// <returns>ID of the commit</returns>
    /// <exception cref="InvalidOperationException">If an amend is attempted where disallowed</exception>
    public int Commit(Style target, bool coalesce = false)
    {
        int id;
        lock (_lock)
        {
            Commit commit;
            if (coalesce)
            {
                if (!CanUndo || _history.Last?.Value is not { } latest)
                    throw new InvalidOperationException(
                        "Cannot amend, no commits in the undo stack!"
                    );
                if (latest.Type != ChangeType.ModifyStyle)
                    throw new InvalidOperationException("Cannot amend to a different change type!");
                commit = latest;
            }
            else
                commit = CreateCommit(ChangeType.ModifyStyle, null);

            // Perform the coalescing
            if (coalesce && commit.Styles.Any(s => s.Id == target.Id))
            {
                var modStyle = commit.Styles.First(s => s.Id == target.Id);
                modStyle.SetFields(StyleField.All, target);
            }
            else
                PushHistory(commit);

            LastCommitTime = DateTimeOffset.Now;
            LastCommitType = ChangeType.ModifyStyle;
            _future.Clear();
            id = commit.Id;
        }

        NotifyAbilitiesChanged();
        return id;
    }

    /// <summary>
    /// Retrieve the latest commit from the Undo stack,
    /// apply its state, and add it to the Redo stack
    /// </summary>
    /// <param name="applied">The commit that was applied (n-1)</param>
    /// <param name="undone">The commit that was undone (n)</param>
    /// <returns><see langword="true"/> on success</returns>
    /// <exception cref="InvalidOperationException">If not enough commits are in the stack</exception>
    public bool Undo(
        [NotNullWhen(true)] out Commit? applied,
        [NotNullWhen(true)] out Commit? undone
    )
    {
        lock (_lock)
        {
            if (!CanUndo)
            {
                applied = null;
                undone = null;
                return false;
            }

            undone = _history.Last!.Value;
            _history.RemoveLast();
            _future.Push(undone);
            applied = _history.Last!.Value;

            eventManager.RestoreState(applied);
            styleManager.RestoreState(applied);
            extradataManager.RestoreState(applied);

            LastCommitTime = DateTimeOffset.Now;
            LastCommitType = ChangeType.TimeMachine;
        }

        NotifyAbilitiesChanged();
        return true;
    }

    /// <summary>
    /// Retrieve the latest commit from the Redo stack,
    /// apply its state, and add it to the Undo stack
    /// </summary>
    /// <param name="commit">The commit that was applied</param>
    /// <returns><see langword="true"/> on success</returns>
    public bool Redo([NotNullWhen(true)] out Commit? commit)
    {
        lock (_lock)
        {
            if (!CanRedo || !_future.TryPop(out commit))
            {
                commit = null;
                return false;
            }

            PushHistory(commit);

            eventManager.RestoreState(commit);
            styleManager.RestoreState(commit);
            extradataManager.RestoreState(commit);

            LastCommitTime = DateTimeOffset.Now;
            LastCommitType = ChangeType.TimeMachine;
        }

        NotifyAbilitiesChanged();
        return true;
    }

    /// <summary>
    /// Peek the history stack
    /// </summary>
    /// <returns>The commit at the top of the stack</returns>
    /// <exception cref="InvalidOperationException">If the stack is empty</exception>
    public Commit PeekHistory()
    {
        lock (_lock)
        {
            if (_history.Last?.Value is not { } commit)
                throw new InvalidOperationException(
                    "Cannot peek history, no commits in the undo stack!"
                );
            return commit;
        }
    }

    /// <summary>
    /// Peek the future stack
    /// </summary>
    /// <returns>The commit at the top of the stack</returns>
    /// <exception cref="InvalidOperationException">If the stack is empty</exception>
    public Commit PeekFuture()
    {
        lock (_lock)
        {
            if (!_future.TryPeek(out var commit))
                throw new InvalidOperationException(
                    "Cannot peek future, no commits in the redo stack!"
                );
            return commit;
        }
    }

    /// <summary>
    /// Add a commit to the history, dropping the oldest ones
    /// beyond <see cref="MaxHistoryDepth"/>
    /// </summary>
    /// <param name="commit">Commit to add</param>
    private void PushHistory(Commit commit)
    {
        _history.AddLast(commit);
        while (_history.Count > MaxHistoryDepth)
            _history.RemoveFirst();
    }

    /// <summary>
    /// Create a commit with the current state
    /// </summary>
    /// <param name="type"></param>
    /// <param name="selection">Selected events</param>
    /// <returns>Commit containing the current state</returns>
    private Commit CreateCommit(ChangeType type, IReadOnlyList<int>? selection)
    {
        var (chain, events) = eventManager.GetState();

        return new Commit(
            Id: NextId,
            Type: type,
            Chain: chain,
            Events: events,
            Styles: styleManager.GetState(),
            Extradata: extradataManager.Get().Select(e => e.Clone()).ToList(),
            Selection: selection
        );
    }

    /// <summary>
    /// Raise property changed events for undo/redo abilities.
    /// </summary>
    private void NotifyAbilitiesChanged()
    {
        RaisePropertyChanged(nameof(CanUndo));
        RaisePropertyChanged(nameof(CanRedo));
        ChangeMade?.Invoke(this, EventArgs.Empty);
    }

    /// <summary>
    /// Event raised when a commit or other operation occurs
    /// </summary>
    public event EventHandler<EventArgs>? ChangeMade;
}
