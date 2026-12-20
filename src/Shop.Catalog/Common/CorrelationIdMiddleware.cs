using System.Diagnostics;
using Microsoft.Extensions.Primitives;

namespace Shop.Catalog.Common;

/// <summary>
/// Accepts or creates an X-Correlation-ID, returns it to the caller, attaches it to every log
/// written during the request and writes one access-log line per business request.
/// </summary>
public sealed class CorrelationIdMiddleware(RequestDelegate next, ILogger<CorrelationIdMiddleware> logger)
{
    public const string HeaderName = "X-Correlation-ID";
    private const string ItemKey = "CorrelationId";
    private const int MaxLength = 128;

    public async Task InvokeAsync(HttpContext context)
    {
        var correlationId = Resolve(context.Request.Headers[HeaderName]);
        context.Items[ItemKey] = correlationId;
        context.Response.Headers[HeaderName] = correlationId;

        using var scope = logger.BeginScope("{CorrelationId}", correlationId);
        var started = Stopwatch.GetTimestamp();
        try
        {
            await next(context);
        }
        finally
        {
            if (context.Request.Path.StartsWithSegments("/api"))
            {
                logger.LogInformation(
                    "HTTP {Method} {Path} responded {StatusCode} in {ElapsedMs:0.0} ms",
                    context.Request.Method,
                    context.Request.Path.Value,
                    context.Response.StatusCode,
                    Stopwatch.GetElapsedTime(started).TotalMilliseconds);
            }
        }
    }

    public static string Get(HttpContext context) => (string)context.Items[ItemKey]!;

    /// <summary>Client values reach logs and message headers, so anything unusual is replaced.</summary>
    public static string Resolve(StringValues header)
    {
        var value = header.ToString();
        var valid = value.Length is > 0 and <= MaxLength
            && value.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_' or '.');
        return valid ? value : Guid.NewGuid().ToString("N");
    }
}
