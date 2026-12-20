using System.ComponentModel.DataAnnotations;

namespace Shop.Catalog.Catalog;

public sealed class CacheOptions
{
    public const string Section = "Cache";

    [Range(1, 604800)]
    public int ProductTtlSeconds { get; set; } = 60;

    /// <summary>When true a Redis failure falls through to the origin; when false the request gets 503.</summary>
    public bool FailOpen { get; set; }
}

public sealed class OriginOptions
{
    public const string Section = "Origin";

    /// <summary>Simulated database latency. Reloaded from appsettings without a restart.</summary>
    [Range(0, 600000)]
    public int LatencyMs { get; set; } = 50;

    /// <summary>Simulated database connection pool size. Read once at startup.</summary>
    [Range(1, 10000)]
    public int MaxConcurrency { get; set; } = 20;

    [Range(1, 600000)]
    public int QueueTimeoutMs { get; set; } = 2000;

    [Range(1, 100000000)]
    public int ProductCount { get; set; } = 10000;

    [Range(0, 1048576)]
    public int DescriptionBytes { get; set; } = 512;
}
