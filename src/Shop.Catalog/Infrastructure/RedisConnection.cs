using Microsoft.Extensions.Options;
using Prometheus;
using StackExchange.Redis;

namespace Shop.Catalog.Infrastructure;

public static class RedisConnection
{
    public static ConfigurationOptions BuildConfiguration(RedisOptions options)
    {
        var configuration = ConfigurationOptions.Parse(options.ConnectionString);
        configuration.ClientName = "shop-catalog";
        configuration.DefaultDatabase = options.Database;
        configuration.Ssl = options.UseSsl;
        configuration.ConnectTimeout = options.ConnectTimeoutMs;
        configuration.SyncTimeout = options.CommandTimeoutMs;
        configuration.AsyncTimeout = options.CommandTimeoutMs;
        configuration.ConnectRetry = options.ConnectRetry;
        configuration.KeepAlive = options.KeepAliveSeconds;
        configuration.AbortOnConnectFail = options.AbortOnConnectFail;
        if (!string.IsNullOrEmpty(options.User))
        {
            configuration.User = options.User;
        }

        if (!string.IsNullOrEmpty(options.Password))
        {
            configuration.Password = options.Password;
        }

        return configuration;
    }

    public static IConnectionMultiplexer Connect(IServiceProvider services)
    {
        var options = services.GetRequiredService<IOptions<RedisOptions>>().Value;
        var logger = services.GetRequiredService<ILoggerFactory>().CreateLogger(nameof(RedisConnection));

        var connection = ConnectionMultiplexer.Connect(BuildConfiguration(options));
        connection.ConnectionFailed += (_, e) =>
        {
            RedisMetrics.ConnectionEvents.WithLabels("failed").Inc();
            logger.LogError(e.Exception, "Redis connection to {Endpoint} failed: {FailureType}", e.EndPoint, e.FailureType);
        };
        connection.ConnectionRestored += (_, e) =>
        {
            RedisMetrics.ConnectionEvents.WithLabels("restored").Inc();
            logger.LogWarning("Redis connection to {Endpoint} restored", e.EndPoint);
        };

        Metrics.DefaultRegistry.AddBeforeCollectCallback(() =>
        {
            RedisMetrics.Connected.Set(connection.IsConnected ? 1 : 0);

            // IsConnected stays true while any node is reachable, so a cluster also needs a per-node view.
            var servers = connection.GetServers();
            RedisMetrics.NodesKnown.Set(servers.Length);
            RedisMetrics.NodesConnected.Set(servers.Count(s => s.IsConnected));
        });
        return connection;
    }
}
