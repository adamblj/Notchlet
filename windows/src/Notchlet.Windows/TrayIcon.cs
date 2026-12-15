using System.Windows;
using Forms = System.Windows.Forms;

namespace Notchlet.Windows;

/// Icône dans la zone de notification, avec « Réglages… » et « Quitter ».
sealed class TrayIcon : IDisposable
{
    readonly Forms.NotifyIcon icon;

    public TrayIcon(Action openSettings, Action quit)
    {
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add("Réglages…", null, (_, _) => openSettings());
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add("Quitter Notchlet", null, (_, _) => quit());

        using var stream = Application.GetResourceStream(new Uri("pack://application:,,,/Assets/Notchlet.ico")).Stream;
        icon = new Forms.NotifyIcon
        {
            Icon = new System.Drawing.Icon(stream),
            Text = "Notchlet",
            ContextMenuStrip = menu,
            Visible = true,
        };
        icon.MouseClick += (_, e) =>
        {
            if (e.Button == Forms.MouseButtons.Left) openSettings();
        };
    }

    public void Dispose()
    {
        icon.Visible = false;
        icon.Dispose();
    }
}
