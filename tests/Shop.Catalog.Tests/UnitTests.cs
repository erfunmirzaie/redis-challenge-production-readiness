using Microsoft.Extensions.Primitives;
using Shop.Catalog.Catalog;
using Shop.Catalog.Common;
using Shop.Catalog.Infrastructure;
using StackExchange.Redis;

namespace Shop.Catalog.Tests;

public class UnitTests
{
    [Theory]
    [InlineData("user-1", true)]
    [InlineData("a_b", true)]
    [InlineData("", false)]
    [InlineData("a b", false)]
    [InlineData("a:b", false)]
    public void User_id_validation(string userId, bool valid) => Assert.Equal(valid, Endpoints.IsValidUserId(userId));

    [Fact]
    public void Unsafe_correlation_id_is_replaced()
    {
        var resolved = CorrelationIdMiddleware.Resolve(new StringValues("bad\r\nvalue"));
        Assert.Equal(32, resolved.Length);
    }

    [Fact]
    public void Product_description_has_configured_size() =>
        Assert.Equal(128, ProductOrigin.Create(1, 128).Description.Length);

#pragma warning disable CS0618 // The message constructor is the simplest way to build this exception in a test.
    [Fact]
    public void Oom_errors_are_classified() =>
        Assert.Equal("oom", RedisMetrics.Classify(new RedisServerException("OOM command not allowed")));
#pragma warning restore CS0618

    [Fact]
    public void Password_from_settings_is_applied()
    {
        var configuration = RedisConnection.BuildConfiguration(new RedisOptions { Password = "secret", Database = 2 });
        Assert.Equal("secret", configuration.Password);
        Assert.Equal(2, configuration.DefaultDatabase);
    }

    [Fact]
    public void Several_nodes_can_be_configured()
    {
        var configuration = RedisConnection.BuildConfiguration(new RedisOptions { ConnectionString = "r1:7001,r2:7002,r3:7003", User = "app" });
        Assert.Equal(3, configuration.EndPoints.Count);
        Assert.Equal("app", configuration.User);
    }

    [Fact]
    public void Sentinel_service_name_is_kept()
    {
        var configuration = RedisConnection.BuildConfiguration(new RedisOptions { ConnectionString = "s1:26379,s2:26379,serviceName=mymaster" });
        Assert.Equal("mymaster", configuration.ServiceName);
    }

    [Fact]
    public void Unknown_errors_are_classified_as_other() =>
        Assert.Equal("other", RedisMetrics.Classify(new InvalidOperationException()));
}
