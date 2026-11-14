using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;

namespace ShareSpace.Api.Reservations;

[ApiController]
[DevelopmentReservations]
[Route("api/reservations")]
public sealed class ReservationsController(ReservationService service) : ControllerBase
{
    [HttpPost]
    [ProducesResponseType<ReservationResponse>(StatusCodes.Status201Created)]
    [ProducesResponseType<ProblemDetails>(StatusCodes.Status409Conflict)]
    public async Task<ActionResult<ReservationResponse>> Create(
        CreateReservationRequest request,
        CancellationToken cancellationToken)
    {
        try
        {
            var reservation = await service.CreateAsync(
                request.ItemId, request.RenterId, request.StartDate, request.EndDate, cancellationToken);
            return CreatedAtAction(nameof(Get), new { id = reservation.Id }, ReservationResponse.From(reservation));
        }
        catch (ReservationConflictException exception)
        {
            return Conflict(new ProblemDetails { Title = "Reservation conflict", Detail = exception.Message });
        }
        catch (ArgumentException exception)
        {
            return BadRequest(new ProblemDetails { Title = "Invalid reservation", Detail = exception.Message });
        }
    }

    [HttpGet("{id:guid}")]
    public async Task<ActionResult<ReservationResponse>> Get(
        Guid id,
        [FromServices] IReservationRepository repository,
        CancellationToken cancellationToken)
    {
        var reservation = await repository.GetAsync(id, cancellationToken);
        return reservation is null ? NotFound() : Ok(ReservationResponse.From(reservation));
    }

    [HttpGet]
    public async Task<ActionResult<IReadOnlyList<ReservationResponse>>> ListForRenter(
        [FromQuery] Guid renterId,
        [FromServices] IReservationRepository repository,
        CancellationToken cancellationToken)
    {
        if (renterId == Guid.Empty)
            return BadRequest(new ProblemDetails { Title = "Renter is required" });

        var reservations = await repository.ListForRenterAsync(renterId, cancellationToken);
        return Ok(reservations.Select(ReservationResponse.From).ToList());
    }

    [HttpPost("{id:guid}/actions/{reservationAction}")]
    public async Task<ActionResult<ReservationResponse>> ChangeStatus(
        Guid id,
        ReservationAction reservationAction,
        CancellationToken cancellationToken)
    {
        if (!Enum.IsDefined(reservationAction)) return BadRequest();
        try
        {
            return Ok(ReservationResponse.From(await service.ChangeStatusAsync(id, reservationAction, cancellationToken)));
        }
        catch (KeyNotFoundException) { return NotFound(); }
        catch (Microsoft.EntityFrameworkCore.DbUpdateConcurrencyException) { return Conflict(); }
        catch (InvalidOperationException exception)
        {
            return Conflict(new ProblemDetails { Title = "Invalid status transition", Detail = exception.Message });
        }
    }
}

// Request-supplied user IDs are supported only by the local demo.
internal sealed class DevelopmentReservationsAttribute : ActionFilterAttribute
{
    public override void OnActionExecuting(ActionExecutingContext context)
    {
        var environment = context.HttpContext.RequestServices.GetRequiredService<IWebHostEnvironment>();
        if (!environment.IsDevelopment())
            context.Result = new NotFoundResult();
    }
}

public sealed record CreateReservationRequest(Guid ItemId, Guid RenterId, DateOnly StartDate, DateOnly EndDate);

public sealed record ReservationResponse(
    Guid Id, Guid ItemId, Guid RenterId, DateOnly StartDate, DateOnly EndDate, string Status)
{
    public static ReservationResponse From(Reservation reservation) => new(
        reservation.Id, reservation.ItemId, reservation.RenterId,
        reservation.StartDate, reservation.EndDate, reservation.Status.ToString());
}
