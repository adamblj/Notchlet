namespace Notchlet.Core;

/// Activités brèves en attente : la première est affichée, puis retirée à la fin de sa durée.
public sealed class ActivityQueue(IScheduler scheduler)
{
    readonly List<IActivity> items = [];
    IDisposable? timer;

    public IActivity? Current => items.Count > 0 ? items[0] : null;
    public int Count => items.Count;

    public event Action? Changed;

    public void Enqueue(IActivity activity)
    {
        // Brancher et débrancher plusieurs fois ne doit pas empiler la même alerte.
        if (items.Any(a => a.Id == activity.Id)) return;
        items.Add(activity);
        if (items.Count == 1) StartTimer();
        Changed?.Invoke();
    }

    /// Affiche l'activité tout de suite, sans attendre la file : un HUD doit répondre à
    /// l'appui. Elle remplace une activité de même genre et relance la durée d'affichage.
    public void ShowImmediately(IActivity activity)
    {
        items.RemoveAll(a => a.Id == activity.Id);
        items.Insert(0, activity);
        StartTimer();
        Changed?.Invoke();
    }

    /// Retire l'activité brève affichée et passe à la suivante.
    public void FinishCurrent()
    {
        timer?.Dispose();
        timer = null;
        if (items.Count == 0) return;
        items.RemoveAt(0);
        if (items.Count > 0) StartTimer();
        Changed?.Invoke();
    }

    void StartTimer()
    {
        timer?.Dispose();
        timer = Current is { } current ? scheduler.Schedule(current.DisplayDuration, FinishCurrent) : null;
    }
}
