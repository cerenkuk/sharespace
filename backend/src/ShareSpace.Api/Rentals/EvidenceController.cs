using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.ModelBinding;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Rentals;

[ApiController, Authorize]
[Route("api/evidence/{reservationId:guid}")]
public sealed class EvidenceController(ShareSpaceDbContext database, IWebHostEnvironment environment,
    IHttpClientFactory clients, ReservationAccess access) : ControllerBase
{
    private string Root => Path.Combine(environment.ContentRootPath, "uploads");
    private Guid Actor => ReservationAccess.Actor(User);
    private Task<bool> Allowed(Guid id, CancellationToken ct) => access.Participants(Actor).AnyAsync(x => x.Id == id, ct);

    [HttpGet]
    public async Task<IActionResult> List(Guid reservationId, CancellationToken ct)
    {
        if (!await Allowed(reservationId, ct)) return NotFound();
        return Ok(new {
            photos = await database.RentalEvidence.Where(x => x.ReservationId == reservationId)
                .Select(x => new { x.Id, x.Purpose, x.CreatedAtUtc }).ToListAsync(ct),
            reports = await database.DamageReports.Where(x => x.ReservationId == reservationId).ToListAsync(ct)
        });
    }

    [HttpPost("photos/{purpose}")]
    [RequestSizeLimit(11 * 1024 * 1024)]
    public async Task<IActionResult> Upload(Guid reservationId, VerificationPurpose purpose, IFormFile file, CancellationToken ct)
    {
        if (!await Allowed(reservationId, ct)) return NotFound();
        if (!Enum.IsDefined(purpose) || file.Length == 0 || file.Length > 10 * 1024 * 1024) return BadRequest();
        var reservation = await database.Reservations.SingleAsync(x => x.Id == reservationId, ct);
        if (reservation.RenterId != Actor) return NotFound();
        if (purpose == VerificationPurpose.Delivery && reservation.Status != ReservationStatus.Approved ||
            purpose == VerificationPurpose.Return && reservation.Status != ReservationStatus.Active) return Conflict();
        using var memory = new MemoryStream();
        await file.CopyToAsync(memory, ct);
        var data = memory.ToArray();
        var jpeg = data.Length > 3 && data[0] == 255 && data[1] == 216 && data[2] == 255;
        var png = data.AsSpan().StartsWith(new byte[] {137,80,78,71,13,10,26,10});
        if (!jpeg && !png) return BadRequest(new ProblemDetails { Title = "Only JPEG and PNG images are accepted" });
        using var validation = new MultipartFormDataContent();
        validation.Add(new ByteArrayContent(data), "image", jpeg ? "photo.jpg" : "photo.png");
        try
        {
            using var response = await clients.CreateClient("image-comparison").PostAsync("validate", validation, ct);
            if (response.StatusCode is System.Net.HttpStatusCode.UnprocessableEntity or System.Net.HttpStatusCode.RequestEntityTooLarge)
                return BadRequest(new ProblemDetails { Title = "Invalid image data or image dimensions" });
            if (!response.IsSuccessStatusCode) return StatusCode(502);
        }
        catch (HttpRequestException) { return StatusCode(503, new ProblemDetails { Title = "Image validation service unavailable" }); }
        catch (TaskCanceledException) when (!ct.IsCancellationRequested) { return StatusCode(504); }
        // Recheck after the external validator before persisting a new record.
        await database.Entry(reservation).ReloadAsync(ct);
        if (reservation.Status != (purpose == VerificationPurpose.Delivery ? ReservationStatus.Approved : ReservationStatus.Active)) return Conflict();
        var photo = new RentalEvidence { ReservationId = reservationId, UploadedById = Actor, Purpose = purpose,
            StorageName = Guid.NewGuid().ToString("N") + (jpeg ? ".jpg" : ".png"), ContentType = jpeg ? "image/jpeg" : "image/png" };
        Directory.CreateDirectory(Root);
        var path = Path.Combine(Root, photo.StorageName);
        try
        {
            await System.IO.File.WriteAllBytesAsync(path, data, ct);
            database.RentalEvidence.Add(photo);
            await database.SaveChangesAsync(ct);
        }
        catch { System.IO.File.Delete(path); throw; }
        return Ok(new { photo.Id, photo.Purpose });
    }

    [HttpGet("photos/{photoId:guid}")]
    public async Task<IActionResult> Photo(Guid reservationId, Guid photoId, CancellationToken ct)
    {
        if (!await Allowed(reservationId, ct)) return NotFound();
        var photo = await database.RentalEvidence.AsNoTracking().SingleOrDefaultAsync(x => x.Id == photoId && x.ReservationId == reservationId, ct);
        if (photo is null) return NotFound();
        var path = Path.Combine(Root, photo.StorageName);
        return System.IO.File.Exists(path) ? PhysicalFile(path, photo.ContentType) : NotFound();
    }

    [HttpPost("damage")]
    public async Task<IActionResult> Report(Guid reservationId, DamageRequest request, CancellationToken ct)
    {
        if (!await Allowed(reservationId, ct)) return NotFound();
        if (string.IsNullOrWhiteSpace(request.Description) || request.Description.Length > 2000) return BadRequest();
        var status = await database.Reservations.Where(x => x.Id == reservationId).Select(x => x.Status).SingleAsync(ct);
        if (status is not (ReservationStatus.Active or ReservationStatus.Completed)) return Conflict();
        var report = new DamageReport { ReservationId = reservationId, ReportedById = Actor, Description = request.Description.Trim() };
        database.DamageReports.Add(report); await database.SaveChangesAsync(ct);
        return Ok(new { report.Id });
    }

    [HttpPost("compare")]
    public async Task<IActionResult> Compare(Guid reservationId,
        [FromBody(EmptyBodyBehavior = EmptyBodyBehavior.Allow)] ComparisonRequest? request, CancellationToken ct)
    {
        if (!await Allowed(reservationId, ct)) return NotFound();
        if (request is not null && (request.Before is null || request.After is null ||
            !request.Before.IsValid() || !request.After.IsValid()))
            return BadRequest(new ProblemDetails { Title = "Select a valid object region in both photos" });
        var photos = await database.RentalEvidence.Where(x => x.ReservationId == reservationId).ToListAsync(ct);
        photos = photos.OrderByDescending(x => x.CreatedAtUtc).ToList();
        var before = photos.FirstOrDefault(x => x.Purpose == VerificationPurpose.Delivery);
        var after = photos.FirstOrDefault(x => x.Purpose == VerificationPurpose.Return);
        if (before is null || after is null) return BadRequest(new ProblemDetails { Title = "Delivery and return photos are required" });
        if (request is not null && (request.BeforePhotoId != before.Id || request.AfterPhotoId != after.Id))
            return Conflict(new ProblemDetails { Title = "Photos changed; select the regions again" });
        var beforePath = Path.Combine(Root, before.StorageName);
        var afterPath = Path.Combine(Root, after.StorageName);
        if (!System.IO.File.Exists(beforePath) || !System.IO.File.Exists(afterPath))
            return NotFound(new ProblemDetails { Title = "A recorded photo is missing from storage" });
        using var form = new MultipartFormDataContent();
        form.Add(new ByteArrayContent(await System.IO.File.ReadAllBytesAsync(beforePath, ct)), "before", before.StorageName);
        form.Add(new ByteArrayContent(await System.IO.File.ReadAllBytesAsync(afterPath, ct)), "after", after.StorageName);
        if (request is not null) {
            var options = new JsonSerializerOptions(JsonSerializerDefaults.Web);
            form.Add(new StringContent(JsonSerializer.Serialize(request.Before, options)), "before_region");
            form.Add(new StringContent(JsonSerializer.Serialize(request.After, options)), "after_region");
        }
        try {
            using var response = await clients.CreateClient("image-comparison").PostAsync("compare", form, ct);
            if (response.StatusCode == System.Net.HttpStatusCode.UnprocessableEntity)
                return BadRequest(new ProblemDetails { Title = "Select a larger object region in both photos" });
            if (!response.IsSuccessStatusCode) return StatusCode(502, new ProblemDetails { Title = "Comparison could not be completed" });
            return Content(await response.Content.ReadAsStringAsync(ct), "application/json");
        } catch (HttpRequestException) { return StatusCode(503, new ProblemDetails { Title = "Comparison service unavailable" }); }
        catch (TaskCanceledException) when (!ct.IsCancellationRequested) { return StatusCode(504); }
    }
}
public sealed record DamageRequest(string Description);
public sealed record ComparisonRequest(Guid BeforePhotoId, Guid AfterPhotoId, ComparisonRegion? Before, ComparisonRegion? After);
public sealed record ComparisonRegion(double X, double Y, double Width, double Height)
{
    public bool IsValid() => double.IsFinite(X) && double.IsFinite(Y) && double.IsFinite(Width) && double.IsFinite(Height)
        && X >= 0 && Y >= 0 && Width > 0 && Height > 0 && X + Width <= 1.000001 && Y + Height <= 1.000001;
}
