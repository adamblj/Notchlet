namespace Notchlet.Core;

/// Ressort amorti, mêmes réglages que `Animation.spring(response:dampingFraction:)` de SwiftUI :
/// `response` est la période d'oscillation, `damping` la fraction d'amortissement.
public sealed class Spring(double response = 0.42, double damping = 0.78)
{
    const double SubStep = 1.0 / 240;
    const double Epsilon = 0.01;

    double stiffness = Math.Pow(2 * Math.PI / response, 2);
    double friction = 4 * Math.PI * damping / response;
    double velocity;

    /// Change le caractère du ressort en gardant sa vitesse : souple à l'ouverture, net à la fermeture.
    public void Configure(double response, double damping)
    {
        stiffness = Math.Pow(2 * Math.PI / response, 2);
        friction = 4 * Math.PI * damping / response;
    }

    public double Value { get; private set; }
    public double Target { get; set; }
    public bool IsSettled => Math.Abs(Target - Value) < Epsilon && Math.Abs(velocity) < Epsilon;

    /// Place la valeur sur la cible sans animation.
    public void SnapTo(double value)
    {
        Value = Target = value;
        velocity = 0;
    }

    /// Avance l'animation de `dt` secondes, par petits pas pour rester stable.
    public void Step(double dt)
    {
        if (IsSettled) { SnapTo(Target); return; }
        for (var t = 0.0; t < dt; t += SubStep)
        {
            var h = Math.Min(SubStep, dt - t);
            var acceleration = stiffness * (Target - Value) - friction * velocity;
            velocity += acceleration * h;
            Value += velocity * h;
        }
        if (IsSettled) SnapTo(Target);
    }
}
