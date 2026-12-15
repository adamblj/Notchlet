using Notchlet.Core;

namespace Notchlet.Core.Tests;

/// Planificateur manuel : les actions ne partent que quand le test appelle RunNext().
sealed class FakeScheduler : IScheduler
{
    sealed class Entry(TimeSpan delay, Action action) : IDisposable
    {
        public TimeSpan Delay { get; } = delay;
        public Action Action { get; } = action;
        public bool Disposed { get; private set; }
        public void Dispose() => Disposed = true;
    }

    readonly List<Entry> entries = [];

    public IReadOnlyList<TimeSpan> Delays => entries.Select(e => e.Delay).ToList();
    public int PendingCount => entries.Count(e => !e.Disposed);
    public int DisposedCount => entries.Count(e => e.Disposed);

    public IDisposable Schedule(TimeSpan delay, Action action)
    {
        var entry = new Entry(delay, action);
        entries.Add(entry);
        return entry;
    }

    public void RunNext()
    {
        var next = entries.First(e => !e.Disposed);
        next.Dispose();
        next.Action();
    }
}

sealed record TestActivity(string Id, double Seconds = 3, double ClosedWing = 34) : IActivity
{
    public TimeSpan DisplayDuration => TimeSpan.FromSeconds(Seconds);
}
