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
        if (!await db.ItemImages.AnyAsync(x => x.StorageName == storageName && x.Item != null && (x.Item.IsActive || x.Item.OwnerId == actor), ct)) return NotFound();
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
