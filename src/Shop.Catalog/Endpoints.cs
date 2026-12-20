using Shop.Catalog.Carts;
using Shop.Catalog.Catalog;
using Shop.Catalog.Infrastructure;

namespace Shop.Catalog;

public sealed record SetCartItemRequest(int Quantity);

public static class Endpoints
{
    public static void MapCatalogEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/products/{id:int}", GetProductAsync);
        app.MapGet("/api/carts/{userId}", GetCartAsync);
        app.MapPut("/api/carts/{userId}/items/{productId:int}", SetCartItemAsync);
        app.MapDelete("/api/carts/{userId}", DeleteCartAsync);
    }

    private static async Task<IResult> GetProductAsync(int id, ProductService products, HttpContext context, ILoggerFactory loggers)
    {
        try
        {
            var product = await products.GetAsync(id, context.RequestAborted);
            return product is null ? Results.NotFound() : Results.Ok(product);
        }
        catch (CacheUnavailableException ex)
        {
            return Unavailable(loggers, ex, "Catalog is temporarily unavailable.");
        }
        catch (OriginOverloadedException ex)
        {
            return Unavailable(loggers, ex, "Catalog is overloaded.");
        }
    }

    private static Task<IResult> GetCartAsync(string userId, CartStore carts, ILoggerFactory loggers) =>
        WithCartAsync(userId, loggers, async () => Results.Ok(await carts.GetAsync(userId)));

    private static Task<IResult> SetCartItemAsync(
        string userId, int productId, SetCartItemRequest request, CartStore carts, ProductOrigin origin, ILoggerFactory loggers) =>
        WithCartAsync(userId, loggers, async () =>
        {
            if (request.Quantity <= 0)
            {
                return Results.ValidationProblem(new Dictionary<string, string[]> { ["quantity"] = ["Must be greater than zero."] });
            }

            if (!origin.Exists(productId))
            {
                return Results.NotFound();
            }

            await carts.SetItemAsync(userId, productId, request.Quantity);
            return Results.NoContent();
        });

    private static Task<IResult> DeleteCartAsync(string userId, CartStore carts, ILoggerFactory loggers) =>
        WithCartAsync(userId, loggers, async () =>
        {
            await carts.DeleteAsync(userId);
            return Results.NoContent();
        });

    private static async Task<IResult> WithCartAsync(string userId, ILoggerFactory loggers, Func<Task<IResult>> action)
    {
        if (!IsValidUserId(userId))
        {
            return Results.ValidationProblem(new Dictionary<string, string[]> { ["userId"] = ["Invalid user id."] });
        }

        try
        {
            return await action();
        }
        catch (Exception ex) when (RedisMetrics.IsRedisFailure(ex))
        {
            return Unavailable(loggers, ex, "Cart is temporarily unavailable.");
        }
    }

    public static bool IsValidUserId(string userId) =>
        userId.Length is > 0 and <= 64 && userId.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');

    private static IResult Unavailable(ILoggerFactory loggers, Exception ex, string title)
    {
        loggers.CreateLogger(nameof(Endpoints)).LogError(ex, "{Title}", title);
        return Results.Problem(statusCode: StatusCodes.Status503ServiceUnavailable, title: title);
    }
}
