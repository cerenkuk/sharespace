using Microsoft.EntityFrameworkCore;
using ShareSpace.Api.Persistence;
using ShareSpace.Api.Reservations;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddControllers();
builder.Services.AddOpenApi();
builder.Services.AddHttpClient("image-comparison", client => {
    client.BaseAddress = new Uri(builder.Configuration["ImageComparison:BaseUrl"] ?? "http://localhost:8001/");
    client.Timeout = TimeSpan.FromSeconds(30);
});
builder.Services.AddDbContext<ShareSpaceDbContext>(options =>
    options.UseNpgsql(builder.Configuration.GetConnectionString("ShareSpace")));
builder.Services.AddScoped<IReservationRepository, EfReservationRepository>();
builder.Services.AddScoped<ReservationService>();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<ShareSpace.Api.Rentals.RentalVerificationService>();

var app = builder.Build();

await using (var scope = app.Services.CreateAsyncScope())
{
    var database = scope.ServiceProvider.GetRequiredService<ShareSpaceDbContext>();
    await DatabaseInitializer.InitializeAsync(database);
}

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.UseHttpsRedirection();

app.UseAuthorization();

app.MapControllers();

app.Run();

public partial class Program;
