using Prometheus;
using StackExchange.Redis;

namespace Shop.Catalog.Infrastructure;

public static class RedisMetrics
{
    public static readonly Gauge Connected = Metrics.CreateGauge(
        "redis_connected", "1 when the client has a usable connection to Redis.");

    public static readonly Gauge NodesKnown = Metrics.CreateGauge(
        "redis_nodes_known", "Redis nodes known to the client.");

    public static readonly Gauge NodesConnected = Metrics.CreateGauge(
        "redis_nodes_connected", "Redis nodes the client is connected to.");

    public static readonly Counter ConnectionEvents = Metrics.CreateCounter(
        "redis_connection_events_total", "Connection state changes.", "event");

    public static readonly Histogram OperationDuration = Metrics.CreateHistogram(
        "redis_operation_duration_seconds", "Redis command latency as seen by the application.",
        new HistogramConfiguration
        {
            LabelNames = ["operation"],
            Buckets = Histogram.ExponentialBuckets(0.0005, 2, 15),
        });

    public static readonly Counter OperationErrors = Metrics.CreateCounter(
        "redis_operation_errors_total", "Failed Redis commands.", "operation", "error");

    /// <summary>Runs a Redis call, recording its latency and classifying any failure.</summary>
    public static async Task<T> TrackAsync<T>(string operation, Func<Task<T>> call)
    {
        using var timer = OperationDuration.WithLabels(operation).NewTimer();
        try
        {
            return await call();
        }
        catch (Exception ex) when (IsRedisFailure(ex))
        {
            OperationErrors.WithLabels(operation, Classify(ex)).Inc();
            throw;
        }
    }

    public static bool IsRedisFailure(Exception ex) => ex is RedisException or RedisTimeoutException;

    public static string Classify(Exception ex) => ex switch
    {
        RedisTimeoutException => "timeout",
        RedisConnectionException => "connection",
        RedisServerException e when e.Message.StartsWith("OOM", StringComparison.Ordinal) => "oom",
        RedisServerException e when e.Message.StartsWith("READONLY", StringComparison.Ordinal) => "readonly",
        RedisServerException e when e.Message.StartsWith("NOAUTH", StringComparison.Ordinal) => "auth",
        RedisServerException e when e.Message.StartsWith("CLUSTERDOWN", StringComparison.Ordinal) => "cluster_down",
        RedisServerException => "server",
        _ => "other",
    };
}
