using ShareSpace.Api.Community;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;

namespace ShareSpace.Api.Reservations;

[ApiController, Authorize, Route("api/reservations")]
public sealed class ReservationsController(ReservationService service, ShareSpaceDbContext db, ReservationAccess access, TimeProvider clock) : ControllerBase
{
    private Guid Actor => ReservationAccess.Actor(User);
    [HttpPost]
    public async Task<ActionResult<ReservationResponse>> Create(CreateReservationRequest request, CancellationToken ct)
    {
        var item = await db.Items.AsNoTracking().SingleOrDefaultAsync(i => i.Id == request.ItemId && i.IsActive && !db.Set<ListingModeration>().Any(m => m.Id == i.Id), ct);
        if (item is null) return NotFound();
        if (item.OwnerId == Actor) return BadRequest(new { message = "Kendi ilanınızı kiralayamazsınız." });
        var today = DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(clock.GetUtcNow(), TimeZoneInfo.FindSystemTimeZoneById("Europe/Istanbul")).DateTime);
        if (request.StartDate < today) return BadRequest(new { message = "Geçmiş tarihler için rezervasyon yapılamaz." });
        if (request.EndDate < request.StartDate) return BadRequest(new { message = "Geçersiz kiralama tarihleri." });
        if (request.ExpectedDailyPrice is decimal expectedDaily && expectedDaily != item.DailyPrice || request.ExpectedDepositAmount is decimal expectedDeposit && expectedDeposit != item.DepositAmount)
            return Conflict(new { message = "İlanın ücreti değişti. Güncel özeti kontrol edip yeniden onaylayın." });
        if (await db.ItemAvailability.AnyAsync(x => x.ItemId == item.Id && x.IsBlocked && x.StartDate <= request.EndDate && request.StartDate <= x.EndDate, ct)) return Conflict();
        try {
            var reservation = await service.CreateAsync(item.Id, Actor, request.StartDate, request.EndDate, ct, item.DailyPrice, item.DepositAmount);
            return CreatedAtAction(nameof(Get), new { id = reservation.Id }, await access.Response(reservation, Actor, ct));
        } catch (ReservationConflictException e) { return Conflict(new ProblemDetails { Title = "Reservation conflict", Detail = e.Message }); }
        catch (ArgumentException e) { return BadRequest(new { message = e.Message }); }
    }
    [HttpGet("{id:guid}")]
    public async Task<ActionResult<ReservationResponse>> Get(Guid id, CancellationToken ct)
    {
        var r = await access.Participants(Actor).AsNoTracking().SingleOrDefaultAsync(x => x.Id == id, ct);
        return r is null ? NotFound() : Ok(await access.Response(r, Actor, ct));
    }
    [HttpGet]
    public async Task<ActionResult<IReadOnlyList<ReservationResponse>>> List(CancellationToken ct)
    {
        var rows = await access.Participants(Actor).AsNoTracking().Where(x => x.RenterId == Actor).ToListAsync(ct);
        var result = new List<ReservationResponse>();
        foreach (var r in rows.OrderByDescending(x => x.CreatedAtUtc)) result.Add(await access.Response(r, Actor, ct));
        return Ok(result);
    }
    [HttpPost("{id:guid}/actions/{reservationAction}")]
    public async Task<ActionResult<ReservationResponse>> ChangeStatus(Guid id, ReservationAction reservationAction, CancellationToken ct)
    {
        if (reservationAction != ReservationAction.Cancel) return BadRequest();
        if (!await access.Participants(Actor).AnyAsync(x => x.Id == id && x.RenterId == Actor, ct)) return NotFound();
        try { return Ok(await access.Response(await service.ChangeStatusAsync(id, reservationAction, ct), Actor, ct)); }
        catch (KeyNotFoundException) { return NotFound(); }
        catch (DbUpdateConcurrencyException) { return Conflict(); }
        catch (InvalidOperationException e) { return Conflict(new ProblemDetails { Title = "Invalid status transition", Detail = e.Message }); }
    }
}
public sealed record CreateReservationRequest(Guid ItemId, DateOnly StartDate, DateOnly EndDate, decimal? ExpectedDailyPrice = null, decimal? ExpectedDepositAmount = null);
public sealed record ReservationResponse(Guid Id, Guid ItemId, Guid RenterId, DateOnly StartDate, DateOnly EndDate, string Status,
    string ItemTitle, bool IsRenter, decimal? AgreedDailyPrice, decimal? AgreedDepositAmount, decimal? TotalPrice)
{
    public static ReservationResponse From(Reservation r, string title = "", bool isRenter = true) => new(r.Id, r.ItemId, r.RenterId, r.StartDate, r.EndDate, r.Status.ToString(), title, isRenter, r.AgreedDailyPrice, r.AgreedDepositAmount, r.TotalPrice);
}
