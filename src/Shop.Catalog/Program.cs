using Shop.Catalog;
using Shop.Catalog.Carts;
using Shop.Catalog.Catalog;
using Shop.Catalog.Common;
using Shop.Catalog.Infrastructure;
using StackExchange.Redis;

var builder = ServiceDefaults.CreateBuilder(args);

builder.Services.AddValidatedOptions<RedisOptions>(RedisOptions.Section);
builder.Services.AddValidatedOptions<CacheOptions>(CacheOptions.Section);
builder.Services.AddValidatedOptions<OriginOptions>(OriginOptions.Section);
builder.Services.AddValidatedOptions<CartOptions>(CartOptions.Section);

builder.Services.AddSingleton<IConnectionMultiplexer>(RedisConnection.Connect);
builder.Services.AddSingleton<ProductOrigin>();
builder.Services.AddSingleton<ProductService>();
builder.Services.AddSingleton<CartStore>();
builder.Services.AddHealthChecks()
    .AddCheck<RedisHealthCheck>("redis", tags: [ServiceDefaults.ReadyTag]);

var app = builder.Build();

// Connect now so that a bad Redis configuration shows up at startup, not on the first request.
app.Services.GetRequiredService<IConnectionMultiplexer>();

app.UseServiceDefaults();
app.MapCatalogEndpoints();
app.Run();

public partial class Program;
