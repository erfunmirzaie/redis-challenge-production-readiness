using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;
using Shop.Catalog.Common;
using StackExchange.Redis;

namespace Shop.Catalog.Infrastructure;

public sealed class RedisHealthCheck(
    IConnectionMultiplexer redis,
    IOptions<RedisOptions> redisOptions,
    IOptions<AppOptions> appOptions) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken cancellationToken = default)
    {
        try
        {
            var latency = await redis.GetDatabase()
                .PingAsync()
                .WaitAsync(TimeSpan.FromMilliseconds(appOptions.Value.HealthCheckTimeoutMs), cancellationToken);
            return HealthCheckResult.Healthy($"PING {latency.TotalMilliseconds:0.0} ms");
        }
        catch (Exception ex) when (RedisMetrics.IsRedisFailure(ex) || ex is TimeoutException)
        {
            var status = redisOptions.Value.RequiredForReadiness ? HealthStatus.Unhealthy : HealthStatus.Degraded;
            return new HealthCheckResult(status, "Redis is not responding.");
        }
    }
}
