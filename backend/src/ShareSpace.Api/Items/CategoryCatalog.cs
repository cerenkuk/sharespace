using Microsoft.EntityFrameworkCore;
namespace ShareSpace.Api.Items;
internal static class CategoryCatalog
{
    internal static void Configure(ModelBuilder model)
    {
        var entries = new[] {
            ("Kamp & Outdoor", "kamp-outdoor", "terrain"),
            ("Fotoğraf & Kamera", "fotograf-kamera", "photo_camera"),
            ("El Aletleri & Tamirat", "el-aletleri", "handyman"),
            ("Elektronik & Projeksiyon", "elektronik", "devices"),
            ("Spor & Hobi", "spor-hobi", "sports_basketball"),
            ("Ev & Etkinlik", "ev-etkinlik", "chair") };
        model.Entity<Category>().HasData(entries.Select((x, i) => new Category {
            Id = Guid.Parse($"10000000-0000-0000-0000-{i + 1:000000000000}"),
            Name = x.Item1, Slug = x.Item2, IconName = x.Item3,
            CreatedAtUtc = new DateTimeOffset(2026, 1, 1, 0, 0, 0, TimeSpan.Zero) }));
    }
}
