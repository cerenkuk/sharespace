using ShareSpace.Api.Community;

namespace ShareSpace.Api.Tests.Community;

public sealed class TrustCalculatorTests
{
    [Fact]
    public void RequiresMinimumCompletedRentals()
    {
        Assert.Null(TrustCalculator.Calculate(new(2, 0, 0, 2, 2, 5, 2), new()));
        Assert.Equal("Yetersiz veri", TrustCalculator.Label(null));
    }

    [Fact]
    public void PerfectHistoryScoresOneHundred()
    {
        Assert.Equal(100, TrustCalculator.Calculate(new(3, 0, 0, 3, 3, 5, 3), new()));
    }

    [Fact]
    public void EachComponentContributesItsConfiguredWeight()
    {
        var weights = new TrustWeights { OnTime = 0, Completed = 0, Reviews = 20, IncidentFree = 0, Verified = 0 };
        Assert.Equal(50, TrustCalculator.Calculate(new(3, 2, 2, 3, 0, 3, 1), weights));
        Assert.Equal(0, TrustCalculator.Calculate(new(3, 2, 2, 3, 0, 1, 1), weights));
    }

    [Fact]
    public void MissingReviewsAndReturnDatesUseNeutralValues()
    {
        Assert.Equal(65, TrustCalculator.Calculate(new(3, 0, 0, 0, 0, null, 0), new()));
    }

    [Fact]
    public void CancellingAndUpheldDisputesLowerTheScore()
    {
        Assert.Equal(68, TrustCalculator.Calculate(new(3, 1, 1, 3, 2, 4, 2), new()));
    }

    [Theory]
    [InlineData(90, "Yüksek güven")]
    [InlineData(89, "İyi")]
    [InlineData(70, "İyi")]
    [InlineData(69, "Orta")]
    [InlineData(50, "Orta")]
    [InlineData(49, "Düşük")]
    public void DefinesTrustLabelBoundaries(int score, string label) =>
        Assert.Equal(label, TrustCalculator.Label(score));

    [Fact]
    public void RejectsInvalidWeights()
    {
        Assert.False(new TrustWeights { Verified = -1 }.IsValid());
        Assert.False(new TrustWeights { MinimumCompleted = 0 }.IsValid());
        Assert.False(new TrustWeights { OnTime = double.NaN }.IsValid());
    }
}
