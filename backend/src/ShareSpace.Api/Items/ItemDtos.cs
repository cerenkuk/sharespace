namespace ShareSpace.Api.Items;

public sealed record CategoryDto(Guid Id, string Name, string Slug, string? IconName);

public sealed record ItemImageDto(Guid Id, Guid ItemId, string Url, bool IsPrimary, int DisplayOrder);

public sealed record DateRangeDto(DateOnly StartDate, DateOnly EndDate, string Reason);

public sealed record ItemSummaryDto(
    Guid Id, Guid OwnerId, Guid CategoryId, string CategoryName,
    string Title, string Description, decimal DailyPrice, decimal DepositAmount,
    string Condition, int? AgeInMonths, string City, string District,
    double? Latitude, double? Longitude, double? DistanceKm,
    string? PrimaryImageUrl, bool IsAvailable, string? MatchReason, string? AiExplanation, bool IsActive = true);

public sealed record ItemDetailDto(
    Guid Id, Guid OwnerId, Guid CategoryId, string CategoryName,
    string Title, string Description, decimal DailyPrice, decimal DepositAmount,
    string Condition, int? AgeInMonths, string City, string District,
    double? Latitude, double? Longitude, bool IsActive, DateTimeOffset CreatedAtUtc,
    IReadOnlyList<ItemImageDto> Images, IReadOnlyList<DateRangeDto> UnavailableRanges, bool CanReserve = false, string BookingStatus = "available");

public sealed record CreateItemRequest(
    Guid CategoryId, string Title, string Description,
    decimal DailyPrice, decimal DepositAmount, string Condition, int? AgeInMonths,
    string City, string District, double? Latitude, double? Longitude);

public sealed record UpdateItemRequest(
    Guid CategoryId, string Title, string Description,
    decimal DailyPrice, decimal DepositAmount, string Condition, int? AgeInMonths,
    string City, string District, double? Latitude, double? Longitude, bool IsActive);

public sealed record ItemSearchQuery(
    string? Keyword, Guid? CategoryId, decimal? MinPrice, decimal? MaxPrice,
    string? City, double? Latitude, double? Longitude, double? RadiusKm,
    DateOnly? StartDate, DateOnly? EndDate, string? SortBy);

public sealed record PriceSuggestionRequest(Guid CategoryId, string Condition, int? AgeInMonths, Guid? ItemId);

public sealed record PriceSuggestionResponse(
    decimal SuggestedDailyPrice, decimal MinDailyPrice, decimal MaxDailyPrice,
    string MethodUsed, string Explanation, int SampleCount);

public sealed record AiSearchRequest(string Query, string? City, double? Latitude, double? Longitude);

public sealed record AiExtractedCriteria(
    string? CategorySlug, string? CategoryName, List<string> Keywords,
    decimal? MaxDailyBudget, int? DurationDays, DateOnly? StartDate, DateOnly? EndDate, string? City);

public sealed record AiSearchResponse(
    string OriginalQuery, string? CategorySlug, string? CategoryName,
    decimal? MaxDailyBudget, int? DurationDays, DateOnly? StartDate, DateOnly? EndDate,
    string SummaryExplanation, IReadOnlyList<ItemSummaryDto> RecommendedItems);
