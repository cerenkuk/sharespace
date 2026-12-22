using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using ShareSpace.Api.Community;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

namespace ShareSpace.Api.Payments;

[ApiController]
[Authorize]
[Route("api/reservations/{reservationId:guid}/test-payments")]
public sealed class TestPaymentsController(ShareSpaceDbContext db, ReservationAccess access, TimeProvider clock) : ControllerBase
{
    private Guid Actor => ReservationAccess.Actor(User);
    private const string Notice = "Test ödeme: Gerçek tahsilat yapılmaz. Kart bilgisi kaydedilmez.";
    public static object View(TestPayment row) => new
    {
        row.Id, row.ReservationId, row.RentalAmount, row.DepositAmount,
        totalAmount = row.RentalAmount + row.DepositAmount, row.Status,
        row.CreatedAtUtc, row.RefundedAtUtc, currency = "TRY", isTest = true
    };

    [HttpGet]
    public async Task<IActionResult> Get(Guid reservationId, CancellationToken ct)
    {
        var rental = await access.Participants(Actor).SingleOrDefaultAsync(x => x.Id == reservationId, ct);
        if (rental is null) return NotFound();
        var rows = await db.Set<TestPayment>().AsNoTracking().Where(x => x.ReservationId == reservationId)
            .OrderByDescending(x => x.CreatedAtUtc).ThenByDescending(x => x.Id).ToListAsync(ct);
        var settled = rows.Any(x => x.Status is "Succeeded" or "Refunded");
        return Ok(new
        {
            reservationId, title = await db.Items.Where(x => x.Id == rental.ItemId).Select(x => x.Title).SingleAsync(ct),
            rentalAmount = rental.TotalPrice, depositAmount = rental.AgreedDepositAmount,
            totalAmount = rental.TotalPrice + rental.AgreedDepositAmount,
            rentalStatus = rental.Status.ToString(), isRenter = rental.RenterId == Actor,
            canPay = rental.RenterId == Actor && rental.Status == ReservationStatus.Approved && !settled
                && rental.TotalPrice.HasValue && rental.AgreedDepositAmount.HasValue,
            canRefund = rental.RenterId == Actor && (rental.Status is ReservationStatus.Cancelled or ReservationStatus.Completed)
                && rows.Any(x => x.Status == "Succeeded"),
            isTest = true, currency = "TRY", notice = Notice, payments = rows.Select(View)
        });
    }

    public record PayInput(Guid AttemptId, [Required, RegularExpression("^(success|decline)$")] string Scenario);

    [HttpPost]
    public async Task<IActionResult> Pay(Guid reservationId, PayInput input, CancellationToken ct)
    {
        if (input.AttemptId == Guid.Empty) return BadRequest();
        // No PAN, expiry or CVV fields exist in the request model or payment table.
        await using var transaction = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable, ct);
        var rental = await db.Reservations.SingleOrDefaultAsync(x => x.Id == reservationId && x.RenterId == Actor, ct);
        if (rental is null) return NotFound();
        var previous = await db.Set<TestPayment>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == input.AttemptId, ct);
        if (previous is not null)
            return previous.PayerId == Actor && previous.ReservationId == reservationId && previous.Scenario == input.Scenario
                ? Ok(View(previous)) : Conflict(new { message = "Bu deneme kimliği farklı bir işlemde kullanılmış." });
        if (rental.Status != ReservationStatus.Approved)
            return Conflict(new { message = "Test ödeme yalnızca onaylanmış kiralamada yapılabilir." });
        if (rental.TotalPrice is null || rental.AgreedDepositAmount is null)
            return Conflict(new { message = "Bu eski kiralamanın sabit ücret bilgisi bulunmuyor." });
        if (await db.Set<TestPayment>().AnyAsync(x => x.ReservationId == reservationId && x.Status != "Failed", ct))
            return Conflict(new { message = "Bu kiralama için test ödeme zaten tamamlanmış." });
        var payment = new TestPayment
        {
            Id = input.AttemptId, ReservationId = reservationId, PayerId = Actor,
            RentalAmount = rental.TotalPrice.Value, DepositAmount = rental.AgreedDepositAmount.Value,
            Status = input.Scenario == "success" ? "Succeeded" : "Failed", Scenario = input.Scenario,
            CreatedAtUtc = clock.GetUtcNow()
        };
        db.Add(payment);
        try
        {
            await db.SaveChangesAsync(ct);
            await transaction.CommitAsync(ct);
        }
        catch (DbUpdateException)
        {
            await transaction.RollbackAsync(ct);
            return Conflict(new { message = "İşlem durumu değişti. Kayıtları yenileyip tekrar kontrol edin." });
        }
        catch (PostgresException ex) when (ex.SqlState == PostgresErrorCodes.SerializationFailure)
        {
            await transaction.RollbackAsync(ct);
            return Conflict(new { message = "İşlem durumu değişti. Aynı denemeyle yeniden kontrol edin." });
        }
        return Ok(View(payment));
    }

    [HttpPut("{id:guid}/refund")]
    public async Task<IActionResult> Refund(Guid reservationId, Guid id, CancellationToken ct)
    {
        var rental = await db.Reservations.SingleOrDefaultAsync(x => x.Id == reservationId && x.RenterId == Actor, ct);
        if (rental is null) return NotFound();
        if (rental.Status is not (ReservationStatus.Cancelled or ReservationStatus.Completed))
            return Conflict(new { message = "Test iade için kiralama iptal edilmiş veya tamamlanmış olmalı." });
        var row = await db.Set<TestPayment>().SingleOrDefaultAsync(x => x.Id == id && x.ReservationId == reservationId && x.PayerId == Actor, ct);
        if (row is null) return NotFound();
        if (row.Status == "Refunded") return NoContent();
        if (row.Status != "Succeeded") return Conflict();
        await db.Set<TestPayment>().Where(x => x.Id == id && x.Status == "Succeeded")
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Status, "Refunded").SetProperty(x => x.RefundedAtUtc, clock.GetUtcNow()), ct);
        return NoContent();
    }
}

[ApiController]
[Authorize(Policy = CommunityIdentity.AdminPolicy)]
[Route("api/community/admin/test-payments")]
public sealed class AdminTestPayments(ShareSpaceDbContext db, TimeProvider clock) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get([FromQuery] int page = 0, [FromQuery] string? status = null,
        [FromQuery] DateOnly? from = null, [FromQuery] DateOnly? to = null, CancellationToken ct = default)
    {
        if (page is < 0 or > 10000 || status is not (null or "Succeeded" or "Failed" or "Refunded")
            || (from.HasValue && to.HasValue && from > to) || to == DateOnly.MaxValue) return BadRequest();
        var query = db.Set<TestPayment>().AsNoTracking();
        if (from.HasValue) { var start = new DateTimeOffset(from.Value.ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc)); query = query.Where(x => x.CreatedAtUtc >= start); }
        if (to.HasValue) { var end = new DateTimeOffset(to.Value.AddDays(1).ToDateTime(TimeOnly.MinValue, DateTimeKind.Utc)); query = query.Where(x => x.CreatedAtUtc < end); }
        if (status is not null) query = query.Where(x => x.Status == status);
        var amounts = await query.Select(x => new { x.Status, x.RentalAmount, x.DepositAmount }).ToListAsync(ct);
        var rows = await query.OrderByDescending(x => x.CreatedAtUtc).ThenByDescending(x => x.Id).Skip(page * 50).Take(51)
            .Join(db.Reservations, p => p.ReservationId, r => r.Id, (p, r) => new { payment = p, itemId = r.ItemId })
            .Join(db.Items, p => p.itemId, i => i.Id, (p, i) => new { p.payment, title = i.Title }).ToListAsync(ct);
        return Ok(new
        {
            isTest = true, currency = "TRY", page, hasMore = rows.Count > 50,
            totalCount = amounts.Count, successfulCount = amounts.Count(x => x.Status == "Succeeded"),
            failedCount = amounts.Count(x => x.Status == "Failed"), refundedCount = amounts.Count(x => x.Status == "Refunded"),
            // Explicitly report test totals, never revenue or real settlement.
            testPaidAmount = amounts.Where(x => x.Status != "Failed").Sum(x => x.RentalAmount + x.DepositAmount),
            testRefundedAmount = amounts.Where(x => x.Status == "Refunded").Sum(x => x.RentalAmount + x.DepositAmount),
            payments = rows.Take(50).Select(x => new { x.title, payment = TestPaymentsController.View(x.payment) })
        });
    }

    [HttpPut("{id:guid}/refund")]
    public async Task<IActionResult> Refund(Guid id, CancellationToken ct)
    {
        var row = await db.Set<TestPayment>().AsNoTracking().SingleOrDefaultAsync(x => x.Id == id, ct);
        if (row is null) return NotFound();
        if (row.Status == "Refunded") return NoContent();
        if (row.Status != "Succeeded") return Conflict();
        await db.Set<TestPayment>().Where(x => x.Id == id && x.Status == "Succeeded")
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Status, "Refunded").SetProperty(x => x.RefundedAtUtc, clock.GetUtcNow()), ct);
        return NoContent();
    }
}
