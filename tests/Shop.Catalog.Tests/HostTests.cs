using System.Net;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;

namespace Shop.Catalog.Tests;

/// <summary>Runs the real host against an unreachable Redis, so no external service is needed.</summary>
public sealed class HostTests : IClassFixture<HostTests.App>
{
    public sealed class App : WebApplicationFactory<Program>
    {
        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            builder.UseSetting("Redis:ConnectionString", "127.0.0.1:1");
            builder.UseSetting("Redis:ConnectTimeoutMs", "200");
            builder.UseSetting("Redis:CommandTimeoutMs", "200");
            builder.UseSetting("Redis:ConnectRetry", "0");
        }
    }

    private readonly HttpClient _client;

    public HostTests(App app) => _client = app.CreateClient();

    [Fact]
    public async Task Liveness_does_not_depend_on_redis()
    {
        var response = await _client.GetAsync("/health/live");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Readiness_fails_without_redis()
    {
        var response = await _client.GetAsync("/health/ready");
        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Metrics_are_exposed()
    {
        var body = await _client.GetStringAsync("/metrics");
        Assert.Contains("app_build_info", body);
        Assert.Contains("redis_connected 0", body);
    }

    [Fact]
    public async Task Product_read_returns_503_when_redis_is_down_and_fail_open_is_off()
    {
        var response = await _client.GetAsync("/api/products/1");
        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
    }

    [Fact]
    public async Task Correlation_id_is_echoed()
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, "/health/live");
        request.Headers.Add("X-Correlation-ID", "abc-123");
        var response = await _client.SendAsync(request);
        Assert.Equal("abc-123", response.Headers.GetValues("X-Correlation-ID").Single());
    }
}
