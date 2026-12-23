using System.Net;
using System.Text;
using ShareSpace.Api.Community;
using ShareSpace.Api.Reservations;
using ShareSpace.Api.Storage;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using Microsoft.AspNetCore.Mvc;

namespace ShareSpace.Api.Items;

[ApiController]
[Route("api")]
public sealed class ItemsController(ItemService itemService, IWebHostEnvironment env, ShareSpaceDbContext db, IMediaStorage? media = null) : ControllerBase
{
    private readonly IMediaStorage storage = media ?? new LocalMediaStorage(env);
    private Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub")!);
    private Guid? OptionalActor => User.Identity?.IsAuthenticated == true ? Actor : null;

    public record LocationInput(double? Latitude, double? Longitude);
    [Authorize]
    [HttpPut("items/{id:guid}/location")]
    public async Task<IActionResult> SetLocation(Guid id, LocationInput input, CancellationToken ct)
    {
        if (input.Latitude.HasValue != input.Longitude.HasValue) return BadRequest();
        var item = await db.Items.SingleOrDefaultAsync(x => x.Id == id && x.OwnerId == Actor && x.DeletedAtUtc == null, ct);
        if (item is null) return NotFound();
        try { (item.Latitude, item.Longitude) = ApproximateLocation.Cell(input.Latitude, input.Longitude); }
        catch (ArgumentException ex) { return BadRequest(new { message = ex.Message }); }
        item.UpdatedAtUtc = DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(ct);
        return NoContent();
    }

    [Authorize]
    [HttpGet("items/mine")]
    public async Task<IActionResult> Mine(CancellationToken ct) => Ok(await itemService.SearchItemsAsync(
        new ItemSearchQuery(null, null, null, null, null, null, null, null, null, null, null), ct, Actor));

    [HttpGet("categories")]
    public async Task<ActionResult<IReadOnlyList<CategoryDto>>> GetCategories(CancellationToken ct)
        => Ok(await itemService.GetCategoriesAsync(ct));

    [HttpGet("items")]
    public async Task<ActionResult<IReadOnlyList<ItemSummaryDto>>> SearchItems(
        [FromQuery] string? keyword,
        [FromQuery] Guid? categoryId,
        [FromQuery] decimal? minPrice,
        [FromQuery] decimal? maxPrice,
        [FromQuery] string? city,
        [FromQuery] double? latitude,
        [FromQuery] double? longitude,
        [FromQuery] double? radiusKm,
        [FromQuery] DateOnly? startDate,
        [FromQuery] DateOnly? endDate,
        [FromQuery] string? sortBy,
        CancellationToken ct)
    {
        var query = new ItemSearchQuery(keyword, categoryId, minPrice, maxPrice, city, latitude, longitude, radiusKm, startDate, endDate, sortBy);
        try { return Ok(await itemService.SearchItemsAsync(query, ct)); }
        catch (ArgumentException ex) { return BadRequest(new { message = ex.Message }); }
    }

    [HttpGet("items/{id:guid}")]
    public async Task<ActionResult<ItemDetailDto>> GetItemDetail(Guid id, CancellationToken ct)
    {
        var detail = await itemService.GetItemDetailAsync(id, ct, OptionalActor);
        return detail is null ? NotFound() : Ok(detail);
    }

    [HttpGet("/ilan/{id:guid}")]
    public async Task<IActionResult> SharePage(Guid id, CancellationToken ct)
    {
        var item = await itemService.GetItemDetailAsync(id, ct);
        if (item is null) return NotFound();
        var title = WebUtility.HtmlEncode(item.Title);
        var description = WebUtility.HtmlEncode(item.Description.Length > 180 ? item.Description[..180] + "…" : item.Description);
        var image = item.Images.FirstOrDefault()?.Url;
        var imageHtml = image is null ? "" : $"<img src=\"{WebUtility.HtmlEncode(image)}\" alt=\"{title}\">";
        var price = item.DailyPrice.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture);
        return Content($$"""
            <!doctype html><html lang="tr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
            <title>{{title}} · ShareSpace</title><meta property="og:title" content="{{title}}"><meta property="og:description" content="{{description}}">
            <style>body{font:17px system-ui;background:linear-gradient(135deg,#bddaff,#ddd0f4,#ccd1dd);margin:0;padding:24px;color:#252842}main{max-width:540px;margin:24px auto;background:#ffffffdc;border-radius:24px;padding:24px}img{width:100%;max-height:360px;object-fit:contain;border-radius:18px}a{display:block;margin-top:16px;padding:16px;background:#506ad4;color:white;text-align:center;border-radius:16px;text-decoration:none}p{overflow-wrap:anywhere}</style></head>
            <body><main><strong>ShareSpace</strong><h1>{{title}}</h1>{{imageHtml}}<p>{{description}}</p><p>{{price}} ₺ / gün</p><p>{{WebUtility.HtmlEncode(item.City)}} / {{WebUtility.HtmlEncode(item.District)}}</p>
            <a href="sharespace://ilan/{{id}}">İlanı uygulamada aç</a><a href="https://github.com/cerenkuk/mobil-proje/releases/tag/sharespace-cloud-test-v0.2.0">Android test uygulamasını indir</a><p>Müsaitlik ve güncel ücretler uygulamada kontrol edilir.</p></main></body></html>
            """, "text/html", Encoding.UTF8);
    }

    [Authorize]
    [HttpGet("items/{id:guid}/reviews")]
    public async Task<IActionResult> Reviews(Guid id, [FromQuery] int page = 0, CancellationToken ct = default)
    {
        if (page < 0 || page > 10000) return BadRequest();
        var item = await itemService.GetItemDetailAsync(id, ct, Actor);
        if (item is null) return NotFound();
        var query = from review in db.Set<Review>().AsNoTracking()
                    join rental in db.Reservations on review.ReservationId equals rental.Id
                    where rental.ItemId == id && rental.Status == ReservationStatus.Completed && review.AuthorId == rental.RenterId && review.RecipientId == item.OwnerId
                    select new { review.Id, review.AuthorId, review.Stars, review.Comment, rental.EndDate };
        var count = await query.CountAsync(ct);
        var averageStars = await query.Select(x => (double?)x.Stars).AverageAsync(ct);
        var reviews = await query.OrderByDescending(x => x.EndDate).ThenByDescending(x => x.Id).Skip(page * 20).Take(20)
            .Select(x => new { x.Id, x.Stars, x.Comment, AuthorName = db.UserProfiles.Where(p => p.UserId == x.AuthorId).Select(p => p.FullName).FirstOrDefault() ?? "ShareSpace kullanıcısı" }).ToListAsync(ct);
        return Ok(new { count, averageStars, reviews, hasMore = (page + 1) * 20 < count });
    }

    [Authorize]
    [HttpPost("items")]
    public async Task<ActionResult<ItemDetailDto>> CreateItem([FromBody] CreateItemRequest request, CancellationToken ct)
    {
        try
        {
            var created = await itemService.CreateItemAsync(Actor, request, ct);
            return CreatedAtAction(nameof(GetItemDetail), new { id = created.Id }, created);
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { message = ex.Message });
        }
    }

    [Authorize]
    [HttpPut("items/{id:guid}")]
    public async Task<ActionResult<ItemDetailDto>> UpdateItem(Guid id, [FromBody] UpdateItemRequest request, CancellationToken ct)
    {
        try {
            var updated = await itemService.UpdateItemAsync(id, Actor, request, ct);
            return updated is null ? NotFound() : Ok(updated);
        } catch (ArgumentException ex) { return BadRequest(new { message = ex.Message }); }
    }

    [Authorize]
    [HttpDelete("items/{id:guid}")]
    public async Task<IActionResult> DeleteItem(Guid id, CancellationToken ct)
    {
        var deleted = await itemService.DeleteItemAsync(id, Actor, ct);
        return deleted ? NoContent() : NotFound();
    }

    [Authorize]
    [HttpPost("items/{id:guid}/images")]
    [RequestSizeLimit(50 * 1024 * 1024)]

    public async Task<ActionResult<IReadOnlyList<ItemImageDto>>> UploadImages(Guid id, IFormFileCollection files, CancellationToken ct)
    {
        try
        {
            var uploaded = await itemService.UploadImagesAsync(id, Actor, files, ct);
            return Ok(uploaded);
        }
        catch (KeyNotFoundException ex)
        {
            return NotFound(new { message = ex.Message });
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { message = ex.Message });
        }
    }

    [HttpGet("items/images/{storageName}")]
    public async Task<IActionResult> GetImage(string storageName, CancellationToken ct)
    {
        if (storageName != Path.GetFileName(storageName)) return NotFound();
        var actor = OptionalActor;
        if (!await db.ItemImages.AnyAsync(x => x.StorageName == storageName && x.Item != null && x.Item.DeletedAtUtc == null && (x.Item.IsActive || x.Item.OwnerId == actor), ct)) return NotFound();
        var safeName = Path.GetFileName(storageName);
        var data = await storage.ReadAsync("items/" + safeName, ct);
        if (data is null) return NotFound();

        var contentType = safeName.EndsWith(".png", StringComparison.OrdinalIgnoreCase) ? "image/png" : "image/jpeg";
        return File(data, contentType);
    }

    [Authorize]
    [HttpPost("items/price-suggestion")]
    public async Task<ActionResult<PriceSuggestionResponse>> SuggestPrice([FromBody] PriceSuggestionRequest request, CancellationToken ct)
    {
        try
        {
            return Ok(await itemService.SuggestPriceAsync(Actor, request, ct));
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { message = ex.Message });
        }
    }

    [HttpPost("items/ai-search")]
    public async Task<ActionResult<AiSearchResponse>> AiSearch([FromBody] AiSearchRequest request, CancellationToken ct)
    {
        try
        {
            return Ok(await itemService.AiAssistedSearchAsync(request, ct));
        }
        catch (ArgumentException ex)
        {
            return BadRequest(new { message = ex.Message });
        }
    }
}
