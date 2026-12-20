using System.ComponentModel.DataAnnotations;

namespace Shop.Catalog.Common;

public sealed class AppOptions
{
    public const string Section = "App";

    [Required]
    public string ServiceName { get; set; } = "shop-catalog";

    [Range(1, 600)]
    public int ShutdownTimeoutSeconds { get; set; } = 30;

    [Range(100, 60000)]
    public int HealthCheckTimeoutMs { get; set; } = 2000;

    [Required]
    public string MetricsPath { get; set; } = "/metrics";
}
