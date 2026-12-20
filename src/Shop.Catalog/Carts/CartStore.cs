using System.ComponentModel.DataAnnotations;
using Microsoft.Extensions.Options;
using Prometheus;
using Shop.Catalog.Infrastructure;
using StackExchange.Redis;

namespace Shop.Catalog.Carts;

public sealed class CartOptions
{
    public const string Section = "Cart";

    [Range(1, 8760)]
    public int TtlHours { get; set; } = 24;
}

public sealed record CartItem(int ProductId, int Quantity);

public sealed record Cart(string UserId, IReadOnlyList<CartItem> Items);

/// <summary>Carts live only in Redis, so unlike the product cache they cannot be rebuilt from the origin.</summary>
public sealed class CartStore(
    IConnectionMultiplexer redis,
    IOptions<RedisOptions> redisOptions,
    IOptionsMonitor<CartOptions> cartOptions)
{
    private static readonly Counter Operations = Metrics.CreateCounter(
        "cart_operations_total", "Cart operations by type and result.", "operation", "result");

    public Task SetItemAsync(string userId, int productId, int quantity) => TrackAsync("set_item", async () =>
    {
        var database = redis.GetDatabase();
        var key = Key(userId);
        await RedisMetrics.TrackAsync("cart_hset", () => database.HashSetAsync(key, productId, quantity));
        await RedisMetrics.TrackAsync("cart_expire", () =>
            database.KeyExpireAsync(key, TimeSpan.FromHours(cartOptions.CurrentValue.TtlHours)));
        return true;
    });

    public Task<Cart> GetAsync(string userId) => TrackAsync("get", async () =>
    {
        var database = redis.GetDatabase();
        var entries = await RedisMetrics.TrackAsync("cart_hgetall", () => database.HashGetAllAsync(Key(userId)));
        var items = entries
            .Select(e => new CartItem((int)e.Name, (int)e.Value))
            .OrderBy(i => i.ProductId)
            .ToList();
        return new Cart(userId, items);
    });

    public Task DeleteAsync(string userId) => TrackAsync("delete", () =>
        RedisMetrics.TrackAsync("cart_del", () => redis.GetDatabase().KeyDeleteAsync(Key(userId))));

    private RedisKey Key(string userId) => $"{redisOptions.Value.KeyPrefix}cart:{userId}";

    private static async Task<T> TrackAsync<T>(string operation, Func<Task<T>> action)
    {
        try
        {
            var result = await action();
            Operations.WithLabels(operation, "ok").Inc();
            return result;
        }
        catch (Exception ex) when (RedisMetrics.IsRedisFailure(ex))
        {
            Operations.WithLabels(operation, "error").Inc();
            throw;
        }
    }
}
