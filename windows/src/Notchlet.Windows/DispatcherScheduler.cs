using System.Windows.Threading;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Planifie les actions sur le thread de l'interface.
sealed class DispatcherScheduler : IScheduler
{
    public IDisposable Schedule(TimeSpan delay, Action action)
    {
        var timer = new DispatcherTimer { Interval = delay };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            action();
        };
        timer.Start();
        return new Cancellation(timer);
    }

    sealed class Cancellation(DispatcherTimer timer) : IDisposable
    {
        public void Dispose() => timer.Stop();
    }
}
