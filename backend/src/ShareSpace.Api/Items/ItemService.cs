using ShareSpace.Api.Storage;
using ShareSpace.Api.Community;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Items;

public sealed class ItemService(
    ShareSpaceDbContext db,
    IHttpClientFactory httpClientFactory,
    IWebHostEnvironment env, IMediaStorage? media = null)
{
    private readonly IMediaStorage storage = media ?? new LocalMediaStorage(env);
    public async Task<IReadOnlyList<CategoryDto>> GetCategoriesAsync(CancellationToken ct = default)
    {
        return await db.Categories
            .AsNoTracking()
            .OrderBy(c => c.Name)
            .Select(c => new CategoryDto(c.Id, c.Name, c.Slug, c.IconName))
            .ToListAsync(ct);
    }

    public async Task<ItemDetailDto> CreateItemAsync(Guid actorId, CreateItemRequest req, CancellationToken ct = default)
    {
        if (actorId == Guid.Empty) throw new ArgumentException("Kullanıcı gerekli.");
        await ValidateItemAsync(req.CategoryId, req.Title, req.DailyPrice, req.DepositAmount, req.AgeInMonths, req.Latitude, req.Longitude, ct);

        var item = new Item
        {
            OwnerId = actorId,
            CategoryId = req.CategoryId,
            Title = req.Title.Trim(),
            Description = req.Description?.Trim() ?? string.Empty,
            DailyPrice = req.DailyPrice,
            DepositAmount = req.DepositAmount,
            Condition = string.IsNullOrWhiteSpace(req.Condition) ? "İyi" : req.Condition.Trim(),
            AgeInMonths = req.AgeInMonths,
            City = req.City?.Trim() ?? "Erzurum",
            District = req.District?.Trim() ?? "Merkez",
            Latitude = ApproximateLocation.Cell(req.Latitude, req.Longitude).Latitude,
            Longitude = ApproximateLocation.Cell(req.Latitude, req.Longitude).Longitude,
            IsActive = true
        };

        db.Items.Add(item);
        await db.SaveChangesAsync(ct);

        return (await GetItemDetailAsync(item.Id, ct, actorId))!;
    }

    public async Task<ItemDetailDto?> UpdateItemAsync(Guid id, Guid actorId, UpdateItemRequest req, CancellationToken ct = default)
    {
        var item = await db.Items.FirstOrDefaultAsync(i => i.Id == id && i.OwnerId == actorId && i.DeletedAtUtc == null, ct);
        if (item is null) return null;

        await ValidateItemAsync(req.CategoryId, req.Title, req.DailyPrice, req.DepositAmount, req.AgeInMonths, req.Latitude, req.Longitude, ct);
        if (req.IsActive && await db.Set<ListingModeration>().AnyAsync(x => x.Id == id, ct)) throw new ArgumentException("Bu ilan yönetim tarafından yayından kaldırılmış.");
        item.CategoryId = req.CategoryId;
        item.Title = req.Title.Trim();
        item.Description = req.Description?.Trim() ?? string.Empty;
        item.DailyPrice = req.DailyPrice;
        item.DepositAmount = req.DepositAmount;
        item.Condition = (req.Condition ?? "İyi").Trim();
        item.AgeInMonths = req.AgeInMonths;
        item.City = (req.City ?? "").Trim();
        item.District = (req.District ?? "").Trim();
        if (req.Latitude.HasValue && req.Longitude.HasValue)
        {
            (item.Latitude, item.Longitude) = ApproximateLocation.Cell(req.Latitude, req.Longitude);
        }
        item.IsActive = req.IsActive;
        item.UpdatedAtUtc = DateTimeOffset.UtcNow;

        await db.SaveChangesAsync(ct);
        return await GetItemDetailAsync(id, ct, actorId);
    }

    public async Task<bool> DeleteItemAsync(Guid id, Guid actorId, CancellationToken ct = default)
    {
        var item = await db.Items.FirstOrDefaultAsync(i => i.Id == id && i.OwnerId == actorId, ct);
        if (item is null) return false;
        if (item.DeletedAtUtc.HasValue) return true;

        item.IsActive = false;
        item.UpdatedAtUtc = DateTimeOffset.UtcNow;
        item.DeletedAtUtc = item.UpdatedAtUtc;
        await db.SaveChangesAsync(ct);
        return true;
    }

    public async Task<ItemDetailDto?> GetItemDetailAsync(Guid id, CancellationToken ct = default, Guid? actorId = null)
    {
        var item = await db.Items
            .AsNoTracking()
            .Include(i => i.Category)
            .Include(i => i.Images)
            .Include(i => i.Availabilities)
            .FirstOrDefaultAsync(i => i.Id == id, ct);

        if (item is null || item.DeletedAtUtc.HasValue) return null;
        var moderated = await db.Set<ListingModeration>().AnyAsync(x => x.Id == item.Id, ct);
        if ((!item.IsActive || moderated) && item.OwnerId != actorId) return null;
        var bookingStatus = !item.IsActive ? "inactive" : moderated ? "moderated" : !actorId.HasValue ? "loginRequired" : item.OwnerId == actorId.Value ? "owner" : "available";

        var today = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(DateTimeOffset.UtcNow, TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul")).DateTime);
        var activeReservations = await db.Reservations
            .AsNoTracking()
            .Where(r => r.ItemId == id &&
                        r.EndDate >= today &&
                        (r.Status == ReservationStatus.Pending ||
                         r.Status == ReservationStatus.Approved ||
                         r.Status == ReservationStatus.Active))
            .Select(r => new DateRangeDto(r.StartDate, r.EndDate, "Rezerve Edilmiş"))
            .ToListAsync(ct);

        var blockedRanges = item.Availabilities
            .Where(a => a.IsBlocked && a.EndDate >= today)
            .Select(a => new DateRangeDto(a.StartDate, a.EndDate, a.Note ?? "İlan Sahibi Kapattı"));

        var unavailable = activeReservations
            .Concat(blockedRanges)
            .OrderBy(r => r.StartDate)
            .ToList();

        var images = item.Images
            .OrderBy(img => img.DisplayOrder)
            .Select(img => new ItemImageDto(
                img.Id,
                img.ItemId,
                $"/api/items/images/{img.StorageName}",
                img.IsPrimary,
                img.DisplayOrder))
            .ToList();

        return new ItemDetailDto(
            item.Id, item.OwnerId, item.CategoryId, item.Category?.Name ?? "Genel",
            item.Title, item.Description, item.DailyPrice, item.DepositAmount,
            item.Condition, item.AgeInMonths, item.City, item.District,
            ApproximateLocation.Cell(item.Latitude, item.Longitude).Latitude,
            ApproximateLocation.Cell(item.Latitude, item.Longitude).Longitude, item.IsActive, item.CreatedAtUtc,
            images, unavailable, bookingStatus == "available", bookingStatus);
    }

    public async Task<IReadOnlyList<ItemSummaryDto>> SearchItemsAsync(ItemSearchQuery q, CancellationToken ct = default, Guid? ownerId = null)
    {
        ValidateSearch(q);
        var query = db.Items
            .AsNoTracking()
            .Include(i => i.Category)
            .Include(i => i.Images)
            .Where(i => i.DeletedAtUtc == null)
            .Where(i => ownerId.HasValue ? i.OwnerId == ownerId.Value : i.IsActive && !db.Set<ListingModeration>().Any(m => m.Id == i.Id));

        if (q.CategoryId.HasValue && q.CategoryId.Value != Guid.Empty)
            query = query.Where(i => i.CategoryId == q.CategoryId.Value);

        if (q.MinPrice.HasValue)
            query = query.Where(i => i.DailyPrice >= q.MinPrice.Value);

        if (q.MaxPrice.HasValue)
            query = query.Where(i => i.DailyPrice <= q.MaxPrice.Value);

        if (!string.IsNullOrWhiteSpace(q.City))
        {
            var city = q.City.Trim().ToLower();
            query = query.Where(i => i.City.ToLower().Contains(city) || i.District.ToLower().Contains(city));
        }

        if (!string.IsNullOrWhiteSpace(q.Keyword))
        {
            var kw = q.Keyword.Trim().ToLower();
            query = query.Where(i =>
                i.Title.ToLower().Contains(kw) ||
                i.Description.ToLower().Contains(kw) ||
                (i.Category != null && i.Category.Name.ToLower().Contains(kw)));
        }

        var items = (await query.ToListAsync(ct)).OrderByDescending(i => i.CreatedAtUtc).ToList();

        HashSet<Guid> unavailableIds = [];
        if (q.StartDate.HasValue && q.EndDate.HasValue)
        {
            var start = q.StartDate.Value;
            var end = q.EndDate.Value;

            var reservedIds = await db.Reservations
                .AsNoTracking()
                .Where(r =>
                    (r.Status == ReservationStatus.Pending ||
                     r.Status == ReservationStatus.Approved ||
                     r.Status == ReservationStatus.Active) &&
                    r.StartDate <= end && start <= r.EndDate)
                .Select(r => r.ItemId)
                .ToListAsync(ct);

            var blockedIds = await db.ItemAvailability
                .AsNoTracking()
                .Where(a => a.IsBlocked && a.StartDate <= end && start <= a.EndDate)
                .Select(a => a.ItemId)
                .ToListAsync(ct);

            unavailableIds = reservedIds.Concat(blockedIds).ToHashSet();
        }

        var results = new List<ItemSummaryDto>();
        foreach (var item in items)
        {
            var isAvailable = !unavailableIds.Contains(item.Id);
            if (q.StartDate.HasValue && q.EndDate.HasValue && !isAvailable)
                continue;

            double? distanceKm = null;
            if (q.Latitude.HasValue && q.Longitude.HasValue && item.Latitude.HasValue && item.Longitude.HasValue)
            {
                var origin = ApproximateLocation.Cell(q.Latitude, q.Longitude);
                var destination = ApproximateLocation.Cell(item.Latitude, item.Longitude);
                distanceKm = Math.Round(CalculateHaversineKm(origin.Latitude!.Value, origin.Longitude!.Value, destination.Latitude!.Value, destination.Longitude!.Value), 1);
                if (q.RadiusKm.HasValue && distanceKm > q.RadiusKm.Value)
                    continue;
            }

            if (q.RadiusKm.HasValue && distanceKm is null) continue;
            var primaryImg = item.Images
                .OrderByDescending(img => img.IsPrimary)
                .ThenBy(img => img.DisplayOrder)
                .FirstOrDefault();

            results.Add(new ItemSummaryDto(
                item.Id, item.OwnerId, item.CategoryId, item.Category?.Name ?? "Genel",
                item.Title, item.Description, item.DailyPrice, item.DepositAmount,
                item.Condition, item.AgeInMonths, item.City, item.District,
                ApproximateLocation.Cell(item.Latitude, item.Longitude).Latitude,
                ApproximateLocation.Cell(item.Latitude, item.Longitude).Longitude, distanceKm,
                primaryImg is null ? null : $"/api/items/images/{primaryImg.StorageName}",
                isAvailable, null, null, item.IsActive));
        }

        return q.SortBy switch
        {
            "price_asc" => results.OrderBy(r => r.DailyPrice).ToList(),
            "price_desc" => results.OrderByDescending(r => r.DailyPrice).ToList(),
            "distance" => results.OrderBy(r => r.DistanceKm ?? double.MaxValue).ToList(),
            _ => results
        };
    }

    public async Task<IReadOnlyList<ItemImageDto>> UploadImagesAsync(Guid itemId, Guid actorId, IFormFileCollection files, CancellationToken ct = default)
    {
        var item = await db.Items.Include(i => i.Images).FirstOrDefaultAsync(i => i.Id == itemId && i.OwnerId == actorId && i.DeletedAtUtc == null, ct)
            ?? throw new KeyNotFoundException("İlan bulunamadı.");

        if (files.Count == 0 || files.Count > 5)
            throw new ArgumentException("En az bir fotoğraf seçilmelidir.");

        var nextOrder = item.Images.Count == 0 ? 0 : item.Images.Max(i => i.DisplayOrder) + 1;
        var hasPrimary = item.Images.Any(i => i.IsPrimary);

        foreach (var file in files)
        {
            if (file.Length is <= 0 or > 10 * 1024 * 1024)
                throw new ArgumentException("Dosya boyutu 0 ile 10 MB arasında olmalıdır.");

            await using var stream = file.OpenReadStream();
            var ext = await DetectImageExtensionAsync(stream, ct)
                ?? throw new ArgumentException("Sadece geçerli JPEG veya PNG dosyaları yüklenebilir.");

            var storageName = $"{Guid.NewGuid():N}{ext}";
            stream.Position = 0;
            using var bytes = new MemoryStream();
            await stream.CopyToAsync(bytes, ct);
            await storage.SaveAsync("items/" + storageName, bytes.ToArray(), ext == ".png" ? "image/png" : "image/jpeg", ct);

            var isPrimary = !hasPrimary;
            hasPrimary = true;

            var entity = new ItemImage
            {
                ItemId = itemId,
                StorageName = storageName,
                ContentType = ext == ".png" ? "image/png" : "image/jpeg",
                IsPrimary = isPrimary,
                DisplayOrder = nextOrder++
            };
            db.ItemImages.Add(entity);
        }

        await db.SaveChangesAsync(ct);

        return await db.ItemImages
            .AsNoTracking()
            .Where(i => i.ItemId == itemId)
            .OrderBy(i => i.DisplayOrder)
            .Select(i => new ItemImageDto(i.Id, i.ItemId, $"/api/items/images/{i.StorageName}", i.IsPrimary, i.DisplayOrder))
            .ToListAsync(ct);
    }

    public async Task<PriceSuggestionResponse> SuggestPriceAsync(Guid actorId, PriceSuggestionRequest req, CancellationToken ct = default)
    {
        if (req.AgeInMonths < 0) throw new ArgumentException("Yaş negatif olamaz.");
        if (req.ItemId.HasValue && !await db.Items.AnyAsync(x => x.Id == req.ItemId && x.OwnerId == actorId, ct)) throw new ArgumentException("İlan bulunamadı.");
        var category = await db.Categories.AsNoTracking().FirstOrDefaultAsync(c => c.Id == req.CategoryId, ct)
            ?? throw new ArgumentException("Kategori bulunamadı.");

        var comparablePrices = await db.Items
            .AsNoTracking()
            .Where(i => i.IsActive && i.CategoryId == req.CategoryId && i.DailyPrice > 0)
            .Select(i => i.DailyPrice)
            .ToListAsync(ct); comparablePrices.Sort();

        decimal basePrice;
        string methodUsed;
        if (comparablePrices.Count >= 2)
        {
            var mid = comparablePrices.Count / 2;
            basePrice = comparablePrices.Count % 2 == 0
                ? (comparablePrices[mid - 1] + comparablePrices[mid]) / 2m
                : comparablePrices[mid];
            methodUsed = "CategoryMedian";
        }
        else
        {
            basePrice = category.Slug switch
            {
                "fotograf-kamera" => 450m,
                "kamp-outdoor" => 250m,
                "el-aletleri" => 200m,
                "elektronik" => 350m,
                "spor-hobi" => 180m,
                _ => 150m
            };
            methodUsed = "CategoryBaseline";
        }

        var conditionFactor = (req.Condition ?? "İyi").Trim().ToLower() switch
        {
            "yeni" or "sıfır" => 1.20m,
            "çok iyi" => 1.10m,
            "iyi" => 1.00m,
            "orta" => 0.85m,
            _ => 1.00m
        };

        var ageFactor = req.AgeInMonths switch
        {
            <= 6 => 1.05m,
            <= 24 => 1.00m,
            > 24 => 0.90m,
            _ => 1.00m
        };

        var suggested = Math.Round(basePrice * conditionFactor * ageFactor, 0);
        var minPrice = Math.Round(suggested * 0.85m, 0);
        var maxPrice = Math.Round(suggested * 1.15m, 0);

        var explanation = comparablePrices.Count >= 2
            ? $"{category.Name} kategorisindeki {comparablePrices.Count} aktif ilanın medyanı ({basePrice:0} TL) baz alındı; '{req.Condition}' kondisyon katsayısı uygulandı."
            : $"{category.Name} kategorisi referans baz fiyatı ({basePrice:0} TL) ve '{req.Condition}' kondisyon durumu hesaplanarak önerildi.";

        db.PriceSuggestions.Add(new PriceSuggestion {
            ItemId = req.ItemId, CategoryId = req.CategoryId, Condition = req.Condition ?? "İyi", AgeInMonths = req.AgeInMonths,
            SuggestedDailyPrice = suggested, MinDailyPrice = minPrice, MaxDailyPrice = maxPrice, MethodUsed = methodUsed, Explanation = explanation });
        await db.SaveChangesAsync(ct);
        return new PriceSuggestionResponse(suggested, minPrice, maxPrice, methodUsed, explanation, comparablePrices.Count);
    }

    public async Task<AiSearchResponse> AiAssistedSearchAsync(AiSearchRequest req, CancellationToken ct = default)
    {
        if (string.IsNullOrWhiteSpace(req.Query))
            throw new ArgumentException("İhtiyaç açıklaması boş olamaz.");

        AiExtractedCriteria criteria;
        try
        {
            var client = httpClientFactory.CreateClient("ai-assistant");
            var response = await client.PostAsJsonAsync("extract-intent", new { query = req.Query, city = req.City }, ct);
            if (response.IsSuccessStatusCode)
            {
                criteria = await response.Content.ReadFromJsonAsync<AiExtractedCriteria>(cancellationToken: ct)
                    ?? FallbackExtractCriteria(req.Query, req.City);
            }
            else
            {
                criteria = FallbackExtractCriteria(req.Query, req.City);
            }
        }
        catch
        {
            criteria = FallbackExtractCriteria(req.Query, req.City);
        }

        Guid? categoryId = null;
        string? categoryName = criteria.CategoryName;
        if (!string.IsNullOrWhiteSpace(criteria.CategorySlug))
        {
            var cat = await db.Categories.AsNoTracking().FirstOrDefaultAsync(c => c.Slug == criteria.CategorySlug, ct);
            if (cat is not null)
            {
                categoryId = cat.Id;
                categoryName = cat.Name;
            }
        }

        var allCandidates = await SearchItemsAsync(new ItemSearchQuery(
            Keyword: null,
            CategoryId: categoryId,
            MinPrice: null,
            MaxPrice: criteria.MaxDailyBudget,
            City: criteria.City ?? req.City,
            Latitude: req.Latitude,
            Longitude: req.Longitude,
            RadiusKm: null,
            StartDate: criteria.StartDate,
            EndDate: criteria.EndDate,
            SortBy: "distance"), ct);

        if (allCandidates.Count == 0 && categoryId.HasValue)
        {
            allCandidates = await SearchItemsAsync(new ItemSearchQuery(
                null, null, null, criteria.MaxDailyBudget, criteria.City ?? req.City,
                req.Latitude, req.Longitude, null, criteria.StartDate, criteria.EndDate, "distance"), ct);
        }

        var scored = allCandidates
            .Select(item =>
            {
                var text = $"{item.Title} {item.Description} {item.CategoryName}".ToLower();
                var matchedKeywords = criteria.Keywords.Where(k => text.Contains(k.ToLower())).ToList();
                var score = matchedKeywords.Count * 10 + (item.CategoryId == categoryId ? 15 : 0);

                var reason = matchedKeywords.Count > 0
                    ? $"Eşleşen ihtiyaç: {string.Join(", ", matchedKeywords)}"
                    : $"{item.CategoryName} kategorisinde müsait";

                var aiNote = criteria.DurationDays.HasValue
                    ? $"{criteria.DurationDays} günlük tahmini toplam: {item.DailyPrice * criteria.DurationDays.Value:0} TL. {reason}."
                    : $"Günlük {item.DailyPrice:0} TL. {reason}.";

                return (Score: score, Item: item with { MatchReason = reason, AiExplanation = aiNote });
            })
            .Where(x => x.Score > 0)
            .OrderByDescending(x => x.Score)
            .ThenBy(x => x.Item.DailyPrice)
            .Take(10)
            .Select(x => x.Item)
            .ToList();

        var summary = $"'{req.Query}' talebiniz analiz edildi" +
                      (categoryName is not null ? $" (Kategori: {categoryName})" : "") +
                      (criteria.MaxDailyBudget.HasValue ? $", maks. bütçe: {criteria.MaxDailyBudget:0} TL/gün" : "") +
                      $". Uygun {scored.Count} ilan sıralandı.";

        return new AiSearchResponse(
            req.Query, criteria.CategorySlug, categoryName,
            criteria.MaxDailyBudget, criteria.DurationDays, criteria.StartDate, criteria.EndDate,
            summary, scored);
    }

    private static AiExtractedCriteria FallbackExtractCriteria(string query, string? defaultCity)
    {
        var lower = query.ToLower();
        string? slug = null;
        string? name = null;

        if (lower.Contains("kamp") || lower.Contains("çadır") || lower.Contains("uyku tulumu") || lower.Contains("mat"))
        { slug = "kamp-outdoor"; name = "Kamp & Outdoor"; }
        else if (lower.Contains("kamera") || lower.Contains("fotoğraf") || lower.Contains("lens") || lower.Contains("drone") || lower.Contains("tripod"))
        { slug = "fotograf-kamera"; name = "Fotoğraf & Kamera"; }
        else if (lower.Contains("matkap") || lower.Contains("tamir") || lower.Contains("vida") || lower.Contains("testere") || lower.Contains("merdiven"))
        { slug = "el-aletleri"; name = "El Aletleri & Tamirat"; }
        else if (lower.Contains("projeksiyon") || lower.Contains("hoparlör") || lower.Contains("konsol") || lower.Contains("playstation"))
        { slug = "elektronik"; name = "Elektronik & Projeksiyon"; }
        else if (lower.Contains("sandalye") || lower.Contains("masa") || lower.Contains("etkinlik") || lower.Contains("koltuk") || lower.Contains("temizlik")) { slug = "ev-etkinlik"; name = "Ev & Etkinlik"; } else if (lower.Contains("bisiklet") || lower.Contains("kayak") || lower.Contains("tenis") || lower.Contains("raket"))
        { slug = "spor-hobi"; name = "Spor & Hobi"; }

        decimal? maxBudget = null;
        var budgetMatch = System.Text.RegularExpressions.Regex.Match(lower, @"(\d+)\s*(tl|lira|₺)");
        if (budgetMatch.Success && decimal.TryParse(budgetMatch.Groups[1].Value, out var parsedBudget))
            maxBudget = parsedBudget;

        int? days = null;
        var dayMatch = System.Text.RegularExpressions.Regex.Match(lower, @"(\d+)\s*gün");
        if (dayMatch.Success && int.TryParse(dayMatch.Groups[1].Value, out var parsedDays))
            days = parsedDays;
        else if (lower.Contains("hafta sonu"))
            days = 2;

        var stopWords = new HashSet<string> { "için", "lazım", "istiyorum", "arıyorum", "günlük", "kiralık", "bir", "ve", "ile", "tl", "lira" };
        var keywords = lower.Split([' ', ',', '.', '!', '?'], StringSplitOptions.RemoveEmptyEntries)
            .Where(w => w.Length > 2 && !stopWords.Contains(w) && !int.TryParse(w, out _))
            .Distinct()
            .Take(6)
            .ToList();

        return new AiExtractedCriteria(slug, name, keywords, maxBudget, days, null, null, defaultCity);
    }

    private async Task ValidateItemAsync(Guid categoryId, string title, decimal price, decimal deposit, int? age, double? latitude, double? longitude, CancellationToken ct)
    {
        if (string.IsNullOrWhiteSpace(title) || title.Length > 200) throw new ArgumentException("Başlık 1–200 karakter olmalıdır.");
        if (price <= 0 || price > 9999999999m || deposit < 0 || deposit > 9999999999m) throw new ArgumentException("Geçersiz ücret veya depozito.");
        if (age < 0) throw new ArgumentException("Yaş negatif olamaz.");
        ValidateCoordinates(latitude, longitude);
        if (!await db.Categories.AnyAsync(x => x.Id == categoryId, ct)) throw new ArgumentException("Geçersiz kategori.");
    }
    private static void ValidateCoordinates(double? latitude, double? longitude)
    {
        if (latitude.HasValue != longitude.HasValue || latitude.HasValue && (!double.IsFinite(latitude.Value) || latitude < -90 || latitude > 90 || !double.IsFinite(longitude!.Value) || longitude < -180 || longitude > 180))
            throw new ArgumentException("Geçersiz koordinatlar.");
    }
    private static void ValidateSearch(ItemSearchQuery q)
    {
        if (q.StartDate.HasValue != q.EndDate.HasValue || q.StartDate > q.EndDate) throw new ArgumentException("Başlangıç ve bitiş tarihlerini kontrol edin.");
        if (q.MinPrice < 0 || q.MaxPrice < 0 || q.MinPrice > q.MaxPrice) throw new ArgumentException("Geçersiz fiyat aralığı.");
        ValidateCoordinates(q.Latitude, q.Longitude);
        if (q.RadiusKm.HasValue && (!double.IsFinite(q.RadiusKm.Value) || q.RadiusKm <= 0 || !q.Latitude.HasValue)) throw new ArgumentException("Mesafe için konum ve pozitif yarıçap gerekli.");
        if (q.SortBy is not (null or "" or "price_asc" or "price_desc" or "distance")) throw new ArgumentException("Geçersiz sıralama.");
    }
    private static double CalculateHaversineKm(double lat1, double lon1, double lat2, double lon2)
    {
        const double R = 6371.0;
        var dLat = (lat2 - lat1) * Math.PI / 180.0;
        var dLon = (lon2 - lon1) * Math.PI / 180.0;
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                Math.Cos(lat1 * Math.PI / 180.0) * Math.Cos(lat2 * Math.PI / 180.0) *
                Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
        return R * 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
    }

    private static async Task<string?> DetectImageExtensionAsync(Stream stream, CancellationToken ct)
    {
        var header = new byte[8];
        var read = await stream.ReadAsync(header.AsMemory(0, 8), ct);
        if (read >= 3 && header[0] == 0xFF && header[1] == 0xD8 && header[2] == 0xFF)
            return ".jpg";
        if (read >= 8 && header[0] == 0x89 && header[1] == 0x50 && header[2] == 0x4E && header[3] == 0x47)
            return ".png";
        return null;
    }
}
