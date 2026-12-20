using System.Text.Json;
using Microsoft.Extensions.Options;
using Prometheus;
using Shop.Catalog.Infrastructure;
using StackExchange.Redis;

namespace Shop.Catalog.Catalog;

public sealed class CacheUnavailableException(Exception inner) : Exception("Redis is unavailable.", inner);

/// <summary>Cache-aside read path: Redis first, origin on a miss.</summary>
public sealed class ProductService(
    IConnectionMultiplexer redis,
    ProductOrigin origin,
    IOptions<RedisOptions> redisOptions,
    IOptionsMonitor<CacheOptions> cacheOptions,
    ILogger<ProductService> logger)
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private static readonly Counter CacheRequests = Metrics.CreateCounter(
        "catalog_cache_requests_total", "Product cache lookups by result.", "result");

    public async Task<Product?> GetAsync(int id, CancellationToken cancellationToken)
    {
        var options = cacheOptions.CurrentValue;
        var database = redis.GetDatabase();
        RedisKey key = $"{redisOptions.Value.KeyPrefix}product:{id}";

        try
        {
            var cached = await RedisMetrics.TrackAsync("product_get", () => database.StringGetAsync(key));
            if (cached.HasValue)
            {
                CacheRequests.WithLabels("hit").Inc();
                return JsonSerializer.Deserialize<Product>(cached.ToString(), Json);
            }

            CacheRequests.WithLabels("miss").Inc();
        }
        catch (Exception ex) when (RedisMetrics.IsRedisFailure(ex))
        {
            CacheRequests.WithLabels("error").Inc();
            if (!options.FailOpen)
            {
                throw new CacheUnavailableException(ex);
            }

            logger.LogWarning(ex, "Redis read failed for product {ProductId}; falling through to origin", id);
        }

        var product = await origin.GetAsync(id, cancellationToken);
        if (product is null)
        {
            return null;
        }

        try
        {
            var value = JsonSerializer.Serialize(product, Json);
            await RedisMetrics.TrackAsync("product_set", () =>
                database.StringSetAsync(key, value, TimeSpan.FromSeconds(options.ProductTtlSeconds)));
        }
        catch (Exception ex) when (RedisMetrics.IsRedisFailure(ex))
        {
            logger.LogWarning(ex, "Could not cache product {ProductId}", id);
        }

        return product;
    }
}
