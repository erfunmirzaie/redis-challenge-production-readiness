using System.Reflection;
using System.Text.Json;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Hosting.WindowsServices;
using Microsoft.Extensions.Options;
using Prometheus;

namespace Shop.Catalog.Common;

/// <summary>Hosting, health, metrics and logging wiring shared by every role of the service.</summary>
public static class ServiceDefaults
{
    public const string LiveTag = "live";
    public const string ReadyTag = "ready";

    public static WebApplicationBuilder CreateBuilder(string[] args)
    {
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions
        {
            Args = args,
            // A Windows Service starts in System32, so appsettings must be resolved from the binary folder.
            ContentRootPath = WindowsServiceHelpers.IsWindowsService() ? AppContext.BaseDirectory : null,
        });

        builder.Services.AddValidatedOptions<AppOptions>(AppOptions.Section);
        var app = builder.Configuration.GetSection(AppOptions.Section).Get<AppOptions>() ?? new AppOptions();

        builder.Services.Configure<HostOptions>(o => o.ShutdownTimeout = TimeSpan.FromSeconds(app.ShutdownTimeoutSeconds));
        builder.Services.AddWindowsService(o => o.ServiceName = app.ServiceName);
        builder.Services.AddSystemd();
        builder.Services.AddProblemDetails();
        builder.Services.AddHealthChecks()
            .AddCheck("self", () => HealthCheckResult.Healthy(), tags: [LiveTag]);

        return builder;
    }

    public static IServiceCollection AddValidatedOptions<T>(this IServiceCollection services, string section)
        where T : class
    {
        services.AddOptions<T>().BindConfiguration(section).ValidateDataAnnotations().ValidateOnStart();
        return services;
    }

    public static void UseServiceDefaults(this WebApplication app)
    {
        var options = app.Services.GetRequiredService<IOptions<AppOptions>>().Value;
        var version = Assembly.GetEntryAssembly()?
            .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "unknown";

        Metrics.CreateGauge("app_build_info", "Always 1; labels identify the running build.", "service", "version")
            .WithLabels(options.ServiceName, version)
            .Set(1);

        // Written straight to stderr as well: the console logger is asynchronous and would lose the
        // last message when the process is about to terminate.
        var crashLogger = app.Services.GetRequiredService<ILoggerFactory>().CreateLogger("Unhandled");
        AppDomain.CurrentDomain.UnhandledException += (_, e) =>
        {
            Console.Error.WriteLine($"Unhandled exception, terminating={e.IsTerminating}: {e.ExceptionObject}");
            crashLogger.LogCritical(e.ExceptionObject as Exception, "Unhandled exception");
        };
        TaskScheduler.UnobservedTaskException += (_, e) =>
        {
            crashLogger.LogError(e.Exception, "Unobserved task exception");
            e.SetObserved();
        };

        app.UseMiddleware<CorrelationIdMiddleware>();
        app.UseRouting();
        app.UseHttpMetrics();
        app.UseExceptionHandler();

        app.MapHealthChecks("/health/live", HealthOptions(LiveTag));
        app.MapHealthChecks("/health/ready", HealthOptions(ReadyTag));
        app.MapMetrics(options.MetricsPath);
    }

    private static HealthCheckOptions HealthOptions(string tag) => new()
    {
        Predicate = registration => registration.Tags.Contains(tag),
        ResponseWriter = WriteHealthResponse,
    };

    private static Task WriteHealthResponse(HttpContext context, HealthReport report)
    {
        context.Response.ContentType = "application/json";
        return JsonSerializer.SerializeAsync(context.Response.Body, new
        {
            status = report.Status.ToString(),
            checks = report.Entries.Select(e => new
            {
                name = e.Key,
                status = e.Value.Status.ToString(),
                description = e.Value.Description,
                durationMs = e.Value.Duration.TotalMilliseconds,
            }),
        });
    }
}
