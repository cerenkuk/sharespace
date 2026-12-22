namespace ShareSpace.Api.Items;

// Public map locations are centres of fixed 0.02-degree cells, never exact pins.
// Distances use the same cells so repeated radius queries cannot reveal a finer pin.
public static class ApproximateLocation
{
    public static (double? Latitude, double? Longitude) Cell(double? latitude, double? longitude)
    {
        if (!latitude.HasValue || !longitude.HasValue) return (null, null);
        if (!double.IsFinite(latitude.Value) || !double.IsFinite(longitude.Value)
            || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180)
            throw new ArgumentException("Geçerli bir yaklaşık konum seçin.");
        return (Centre(latitude.Value, 89.99), Centre(longitude.Value, 179.99));
    }
    private static double Centre(double value, double limit) => Math.Clamp(Math.Round(Math.Floor(value / .02) * .02 + .01, 2), -limit, limit);
}
