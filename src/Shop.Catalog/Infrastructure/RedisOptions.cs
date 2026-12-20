using System.ComponentModel.DataAnnotations;

namespace Shop.Catalog.Infrastructure;

public sealed class RedisOptions
{
    public const string Section = "Redis";

    /// <summary>
    /// Comma-separated host:port list. A standalone server, a Redis Cluster (any subset of its nodes;
    /// the rest are discovered) and Sentinel (add serviceName=name) all use this same setting.
    /// </summary>
    [Required]
    public string ConnectionString { get; set; } = "localhost:6379";

    /// <summary>ACL user name. Empty means the default user.</summary>
    public string? User { get; set; }

    /// <summary>Keep empty in appsettings.json and supply through the environment (Redis__Password).</summary>
    public string? Password { get; set; }

    public bool UseSsl { get; set; }

    /// <summary>Redis Cluster only has database 0.</summary>
    [Range(0, 15)]
    public int Database { get; set; }

    [Required]
    public string KeyPrefix { get; set; } = "shop:";

    [Range(100, 60000)]
    public int ConnectTimeoutMs { get; set; } = 5000;

    [Range(100, 60000)]
    public int CommandTimeoutMs { get; set; } = 5000;

    [Range(0, 20)]
    public int ConnectRetry { get; set; } = 3;

    [Range(1, 300)]
    public int KeepAliveSeconds { get; set; } = 60;

    /// <summary>When true the process refuses to start if Redis is unreachable.</summary>
    public bool AbortOnConnectFail { get; set; }

    /// <summary>When true, losing Redis makes /health/ready return 503; when false it reports Degraded (200).</summary>
    public bool RequiredForReadiness { get; set; } = true;
}
