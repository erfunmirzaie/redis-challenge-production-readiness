using Microsoft.Extensions.Options;
using Prometheus;

namespace Shop.Catalog.Catalog;

public sealed record Product(int Id, string Name, decimal Price, string Description);

public sealed class OriginOverloadedException() : Exception("Origin connection pool is exhausted.");

/// <summary>
/// Stands in for the product database: every call costs LatencyMs and only MaxConcurrency
/// calls run at once, so it behaves like a connection pool when the cache stops absorbing reads.
/// </summary>
public sealed class ProductOrigin
{
    private static readonly Counter Requests = Metrics.CreateCounter(
        "catalog_origin_requests_total", "Reads against the origin by result.", "result");

    private static readonly Gauge InFlight = Metrics.CreateGauge(
        "catalog_origin_in_flight", "Origin reads holding a connection right now.");

    private static readonly Histogram Duration = Metrics.CreateHistogram(
        "catalog_origin_duration_seconds", "Origin read time including the wait for a connection.",
        new HistogramConfiguration { Buckets = Histogram.ExponentialBuckets(0.005, 2, 12) });

    private readonly IOptionsMonitor<OriginOptions> _options;
    private readonly SemaphoreSlim _pool;

    public ProductOrigin(IOptionsMonitor<OriginOptions> options)
    {
        _options = options;
        _pool = new SemaphoreSlim(options.CurrentValue.MaxConcurrency);
    }

    public bool Exists(int id) => id >= 1 && id <= _options.CurrentValue.ProductCount;

    public async Task<Product?> GetAsync(int id, CancellationToken cancellationToken)
    {
        if (!Exists(id))
        {
            return null;
        }

        var options = _options.CurrentValue;
        using var timer = Duration.NewTimer();
        if (!await _pool.WaitAsync(options.QueueTimeoutMs, cancellationToken))
        {
            Requests.WithLabels("pool_timeout").Inc();
            throw new OriginOverloadedException();
        }

        InFlight.Inc();
        try
        {
            await Task.Delay(options.LatencyMs, cancellationToken);
            Requests.WithLabels("ok").Inc();
            return Create(id, options.DescriptionBytes);
        }
        finally
        {
            InFlight.Dec();
            _pool.Release();
        }
    }

    public static Product Create(int id, int descriptionBytes) =>
        new(id, $"Product {id}", 10 + id % 990 + 0.99m, new string('x', descriptionBytes));
}
