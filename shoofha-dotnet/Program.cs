using System.Text;
using System.Text.Json;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using Serilog;
using StackExchange.Redis;
using Hangfire;
using Hangfire.PostgreSql;
using Hangfire.Dashboard;
using Hangfire.AspNetCore;
using Prometheus;
using Shoofha.Application.Interfaces;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;

var builder = WebApplication.CreateBuilder(args);

// --- Structured Logging (Serilog) ---
Log.Logger = new LoggerConfiguration()
    .WriteTo.Console()
    .CreateLogger();

builder.Host.UseSerilog();

// --- Configuration Variables ---
var connectionString = builder.Configuration.GetConnectionString("DefaultConnection") 
    ?? "Host=localhost;Database=shoofha_db;Username=shoofha_user;Password=shoofha_secure_password_2026";
var redisUrl = builder.Configuration["Redis:Url"] ?? "localhost:6379";
var jwtSecretKey = builder.Configuration["JWT:SecretKey"] ?? "super_secret_jwt_key_at_least_32_characters_long";

// --- Fail fast in Production if critical secrets are missing/weak ---
if (builder.Environment.IsProduction())
{
    if (string.IsNullOrWhiteSpace(builder.Configuration["JWT:SecretKey"])
        || jwtSecretKey.Length < 32
        || jwtSecretKey == "super_secret_jwt_key_at_least_32_characters_long")
    {
        throw new InvalidOperationException(
            "JWT:SecretKey must be set to a strong (>=32 char) secret via environment/secret store in Production.");
    }
    if (string.IsNullOrWhiteSpace(builder.Configuration.GetConnectionString("DefaultConnection")))
    {
        throw new InvalidOperationException(
            "ConnectionStrings:DefaultConnection must be provided in Production.");
    }
}

// --- Entity Framework Core (PostgreSQL) ---
builder.Services.AddDbContext<ApplicationDbContext>(options =>
    options.UseNpgsql(connectionString, b => b.MigrationsAssembly("Shoofha.WebApi")));

// --- Redis Client Registration ---
builder.Services.AddSingleton<IConnectionMultiplexer>(sp =>
    ConnectionMultiplexer.Connect(redisUrl));

// --- Service Registration ---
builder.Services.AddScoped<IRedisCacheService, RedisCacheService>();
builder.Services.AddScoped<IJwtTokenGenerator, JwtTokenGenerator>();
builder.Services.AddScoped<IStorageService, CloudflareR2StorageService>();
// Push is UNIMPLEMENTED: the registered token provider cannot mint a token, so
// every send returns PushStatus.NotConfigured. Replacing this single registration
// with a workload-identity or mounted-key provider is what makes push operational.
builder.Services.AddSingleton<IFcmAccessTokenProvider, UnconfiguredFcmAccessTokenProvider>();
builder.Services.AddScoped<INotificationService, FirebaseNotificationService>();
builder.Services.AddScoped<IStockCompensationService, StockCompensationService>();
builder.Services.AddScoped<IPresenceService, PresenceService>();
builder.Services.AddScoped<IAnalyticsService, AnalyticsService>();
builder.Services.AddScoped<IRecommendationService, RecommendationService>();
builder.Services.AddScoped<IAIService, AIService>();
builder.Services.AddScoped<IFashionDnaService, FashionDnaService>();
builder.Services.AddScoped<IOtpSender, DevLogOtpSender>();
builder.Services.AddScoped<IExternalTokenVerifier, ExternalTokenVerifier>();

// --- Firebase App Check ---
// Registered unconditionally so the middleware and its metrics exist, but it is
// INERT by default: AppCheckOptions.Enabled defaults to false and Enforce
// defaults to false. No released client sends an App Check token yet, so
// enabling enforcement before a client rollout would lock out every existing
// install. See docs/remediation/APP_CHECK_ENFORCEMENT_PLAN.md.
var appCheckOptions = builder.Configuration
    .GetSection(AppCheckOptions.SectionName)
    .Get<AppCheckOptions>() ?? new AppCheckOptions();
builder.Services.AddSingleton(appCheckOptions);
builder.Services.AddHttpClient("appcheck-jwks");
builder.Services.AddSingleton<IAppCheckKeyProvider, FirebaseAppCheckKeyProvider>();
builder.Services.AddScoped<IAppCheckTokenVerifier, FirebaseAppCheckTokenVerifier>();
builder.Services.AddScoped<AccountProvisioningService>();
builder.Services.AddScoped<AccountBackfillService>();
// Multi-account context: request-scoped holder + resolver + role→permission map.
builder.Services.AddSingleton<IAccountPermissionResolver, AccountPermissionResolver>();
builder.Services.AddScoped<AccountContext>();
builder.Services.AddScoped<IAccountContext>(sp => sp.GetRequiredService<AccountContext>());
builder.Services.AddScoped<AccountContextResolver>();
builder.Services.AddScoped<HubAccountValidator>();

// --- Social discovery feed (SD1): candidate sources → gate → scorer → reranker ---
builder.Services.Configure<Shoofha.Infrastructure.Feed.FeedOptions>(
    builder.Configuration.GetSection(Shoofha.Infrastructure.Feed.FeedOptions.SectionName));
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.FollowingCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.FreshCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.TrendingCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.NearbyCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.CategoryAffinityCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.StoreAffinityCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.CommerceIntentCandidateSource>();
builder.Services.AddScoped<IFeedCandidateSource, Shoofha.Infrastructure.Feed.Sources.ExplorationCandidateSource>();
builder.Services.AddSingleton<Shoofha.Infrastructure.Feed.FeedCursorProtector>();
builder.Services.AddScoped<Shoofha.Infrastructure.Feed.FeedEligibilityFilter>();
builder.Services.AddScoped<Shoofha.Infrastructure.Feed.FeedPersonalizationLoader>();
builder.Services.AddScoped<Shoofha.Infrastructure.Feed.FeedScorer>();
builder.Services.AddScoped<Shoofha.Infrastructure.Feed.FeedDiversityReranker>();
builder.Services.AddScoped<Shoofha.Infrastructure.Feed.FeedAssemblyService>();
builder.Services.AddScoped<IExperimentService, ExperimentService>();
// Trending velocity (SD2A): Redis windowed counters with DB fallback.
builder.Services.Configure<Shoofha.Infrastructure.Feed.TrendingOptions>(
    builder.Configuration.GetSection(Shoofha.Infrastructure.Feed.TrendingOptions.SectionName));
builder.Services.AddSingleton<ITrendingBackend, RedisTrendingBackend>();
builder.Services.AddSingleton<ITrendingVelocityService, Shoofha.Infrastructure.Feed.TrendingVelocityService>();
builder.Services.AddScoped<Shoofha.Infrastructure.Jobs.FeedDataRetentionJob>();
builder.Services.AddScoped<Shoofha.Infrastructure.Jobs.PaymentIntegrityRetentionJob>();
builder.Services.AddHttpClient();
builder.Services.AddSignalR();

// --- Hangfire Background Jobs Registration ---
builder.Services.AddHangfire(config => config
    .SetDataCompatibilityLevel(CompatibilityLevel.Version_180)
    .UseSimpleAssemblyNameTypeSerializer()
    .UseRecommendedSerializerSettings()
    .UsePostgreSqlStorage(options => options.UseNpgsqlConnection(connectionString), new PostgreSqlStorageOptions
    {
        SchemaName = "hangfire",
        PrepareSchemaIfNecessary = true
    }));
builder.Services.AddHangfireServer();

// --- JWT Authentication & Configuration ---
builder.Services.AddAuthentication(options =>
{
    options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
    options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
})
.AddJwtBearer(options =>
{
    options.TokenValidationParameters = new TokenValidationParameters
    {
        ValidateIssuer = true,
        ValidateAudience = true,
        ValidateLifetime = true,
        ValidateIssuerSigningKey = true,
        ValidIssuer = builder.Configuration["JWT:Issuer"] ?? "Shoofha",
        ValidAudience = builder.Configuration["JWT:Audience"] ?? "ShoofhaUsers",
        IssuerSigningKey = new SymmetricSecurityKey(Encoding.ASCII.GetBytes(jwtSecretKey))
    };
    // WebSockets can't send an Authorization header — read the JWT from the
    // access_token query string for SignalR hub connections.
    options.Events = new JwtBearerEvents
    {
        OnMessageReceived = context =>
        {
            var accessToken = context.Request.Query["access_token"];
            var path = context.HttpContext.Request.Path;
            if (!string.IsNullOrEmpty(accessToken) && path.StartsWithSegments("/hubs"))
                context.Token = accessToken;
            return Task.CompletedTask;
        }
    };
});

// --- Rate Limiting ---
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;

    // Chained: the general per-caller request budget, plus a concurrency cap that
    // applies ONLY to upload paths. Chaining (rather than replacing) is what lets
    // uploads carry an extra, stricter constraint without loosening anything else —
    // a request must satisfy every limiter in the chain.
    //
    // The partition key comes from UploadRateLimit.PartitionKeyFor for every
    // limiter, not only the upload ones. It used to be
    // `User.Identity?.Name ?? ip ?? "anonymous"`, and Identity.Name is the
    // ClaimTypes.Name claim — which JwtTokenGenerator fills with the user's DISPLAY
    // NAME. Two users who chose the same display name shared one global budget, and
    // any caller could collide with a target on purpose by renaming themselves.
    options.GlobalLimiter = PartitionedRateLimiter.CreateChained(
        PartitionedRateLimiter.Create<HttpContext, string>(context =>
            RateLimitPartition.GetFixedWindowLimiter(
                partitionKey: UploadRateLimit.PartitionKeyFor(context),
                factory: partition => new FixedWindowRateLimiterOptions
                {
                    AutoReplenishment = true,
                    PermitLimit = 100,
                    QueueLimit = 0,
                    Window = TimeSpan.FromMinutes(1)
                })),
        PartitionedRateLimiter.Create<HttpContext, string>(UploadRateLimit.ConcurrencyPartition));

    // Stricter policy for auth endpoints (brute-force / OTP abuse protection).
    // Partitioned by client IP so one attacker can't exhaust everyone.
    options.AddPolicy("auth", context =>
        RateLimitPartition.GetFixedWindowLimiter(
            partitionKey: context.Connection.RemoteIpAddress?.ToString() ?? "anonymous",
            factory: _ => new FixedWindowRateLimiterOptions
            {
                AutoReplenishment = true,
                PermitLimit = 15,
                QueueLimit = 0,
                Window = TimeSpan.FromMinutes(1)
            }));

    // Uploads: far fewer permits than the global budget, because each request may
    // carry 50 MB. See UploadRateLimit for the reasoning and for the paired
    // concurrency limiter chained into the global limiter above.
    options.AddPolicy(UploadRateLimit.PolicyName, UploadRateLimit.RatePartition);

    // Deletes get their own budget. They had none: they fell through to the global
    // 100/min allowance a JSON read gets, while each one costs a round trip to
    // object storage.
    options.AddPolicy(UploadRateLimit.DeletePolicyName, UploadRateLimit.DeletePartition);
});

// --- Swagger / OpenAPI Configuration ---
builder.Services.AddControllers()
    .AddJsonOptions(options =>
    {
        options.JsonSerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower;
        options.JsonSerializerOptions.DictionaryKeyPolicy = JsonNamingPolicy.SnakeCaseLower;
    });
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(c =>
{
    c.SwaggerDoc("v1", new OpenApiInfo { Title = "Shoofha Web API", Version = "v1" });
    
    // Add Bearer token support in Swagger UI
    c.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Description = "JWT Authorization header using the Bearer scheme. Example: \"Authorization: Bearer {token}\"",
        Name = "Authorization",
        In = ParameterLocation.Header,
        Type = SecuritySchemeType.ApiKey,
        Scheme = "Bearer"
    });

    c.AddSecurityRequirement(new OpenApiSecurityRequirement
    {
        {
            new OpenApiSecurityScheme
            {
                Reference = new OpenApiReference
                {
                    Type = ReferenceType.SecurityScheme,
                    Id = "Bearer"
                }
            },
            Array.Empty<string>()
        }
    });
});

builder.Services.AddHealthChecks()
    .AddNpgSql(connectionString)
    .AddRedis(redisUrl);

var app = builder.Build();

// --- Apply EF Core migrations at startup ---
// Converted from EnsureCreated() to Migrate() (Phase B0). The existing
// database was baselined out-of-band (InitialBaseline recorded in
// __EFMigrationsHistory without re-running its Up()), so Migrate() is a no-op
// there and applies only NEW migrations going forward. A migration failure in
// a non-Development environment aborts startup — we must never serve traffic
// against a half-migrated schema.
using (var scope = app.Services.CreateScope())
{
    var services = scope.ServiceProvider;
    try
    {
        var context = services.GetRequiredService<ApplicationDbContext>();
        context.Database.Migrate();
        Log.Information("[OK] Database migrations applied/verified successfully.");

        // Idempotent multi-account backfill (Checkpoint B1). No-op once complete.
        var backfill = services.GetRequiredService<AccountBackfillService>();
        if (await backfill.IsBackfillNeededAsync())
        {
            var (personal, business) = await backfill.RunAsync();
            Log.Information("[OK] Account backfill: {Personal} personal, {Business} business accounts created.",
                personal, business);
        }
    }
    catch (Exception ex)
    {
        Log.Error(ex, "Database migration/backfill failed.");
        if (!app.Environment.IsDevelopment())
        {
            // Fail fast: do not start the API on an inconsistent schema.
            throw;
        }
    }
}

// --- Prometheus HTTP Metrics ---
app.UseHttpMetrics();

// --- Global Exception Handling Middleware ---
app.UseExceptionHandler(errorApp =>
{
    errorApp.Run(async context =>
    {
        context.Response.StatusCode = StatusCodes.Status500InternalServerError;
        context.Response.ContentType = "application/json";

        var contextFeature = context.Features.Get<IExceptionHandlerFeature>();
        if (contextFeature != null)
        {
            Log.Error($"Server error occurred: {contextFeature.Error}");
            
            var errorResponse = new { detail = "حدث خطأ غير متوقع في الخادم، يرجى المحاولة لاحقاً." };
            await context.Response.WriteAsync(JsonSerializer.Serialize(errorResponse));
        }
    });
});

// --- Swagger Setup ---
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseRouting();

// CORS: permissive in Development; in other environments restrict to the
// configured origin allow-list. (Native mobile clients don't send an Origin
// header, so they are unaffected either way — this protects browser callers,
// Swagger and any admin web surface.)
if (app.Environment.IsDevelopment())
{
    app.UseCors(policy => policy.AllowAnyOrigin().AllowAnyMethod().AllowAnyHeader());
}
else
{
    var allowedOrigins = (builder.Configuration["Cors:AllowedOrigins"] ?? "")
        .Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
    app.UseCors(policy =>
    {
        if (allowedOrigins.Length > 0)
            policy.WithOrigins(allowedOrigins).AllowAnyMethod().AllowAnyHeader().AllowCredentials();
        else
            policy.AllowAnyMethod().AllowAnyHeader(); // no cross-origin browser access
    });
}

app.UseAuthentication();

// App Check runs AFTER authentication so its log lines can be correlated with a
// request that already has an identity, and BEFORE authorization so an
// unattested request is turned away before it reaches resource logic. It is a
// no-op unless AppCheck:Enabled is true, and rejects nothing unless
// AppCheck:Enforce is also true.
//
// This supplements authentication and ownership checks — it never replaces them.
app.UseMiddleware<Shoofha.WebApi.Middleware.AppCheckMiddleware>();

app.UseAuthorization();
app.UseRateLimiter();

app.UseHangfireDashboard("/hangfire", new DashboardOptions
{
    Authorization = new[] { new HangfireAdminAuthorizationFilter(app.Environment.IsDevelopment()) }
});

// --- Recurring jobs (Hangfire) ---
try
{
    RecurringJob.AddOrUpdate<Shoofha.Infrastructure.Jobs.FeedDataRetentionJob>(
        "feed-data-retention", job => job.RunScheduledAsync(), "0 4 * * *");

    // IdempotencyRecords and ProcessedWebhookEvents both grow without bound, and
    // the first grows with verbatim copies of order-creation responses — buyer
    // name, phone snapshot, delivery address, order contents. The request body was
    // reduced to a hash for exactly that reason; retaining the response forever put
    // the same data back by another route.
    RecurringJob.AddOrUpdate<Shoofha.Infrastructure.Jobs.PaymentIntegrityRetentionJob>(
        "payment-integrity-retention", job => job.RunScheduledAsync(), "30 4 * * *");
}
catch (Exception ex)
{
    Log.Warning(ex, "Could not register feed-data-retention recurring job (Hangfire storage unavailable).");
}

// Request-level idempotency.
//
// PLACEMENT IS THE FIX. This used to be an MVC action filter, which runs AFTER
// model binding — and model binding has already read the request body to its
// end, so the filter's EnableBuffering() call captured nothing and every request
// hashed as an empty body. Here it sits after UseRouting (so endpoint metadata,
// and therefore [Idempotent], is visible) and after UseAuthentication (so the
// account can be resolved), but BEFORE MapControllers — which is before model
// binding. The body is read while it is still unread, and rewound so MVC binds
// exactly the same bytes.
app.UseMiddleware<Shoofha.WebApi.Middleware.IdempotencyMiddleware>();

app.MapControllers();
app.MapHub<Shoofha.WebApi.Hubs.ChatHub>("/hubs/chat");
app.MapHub<Shoofha.WebApi.Hubs.LiveShoppingHub>("/hubs/liveshopping");
app.MapMetrics();
app.MapHealthChecks("/health");

app.Run();

public class HangfireAdminAuthorizationFilter : Hangfire.Dashboard.IDashboardAuthorizationFilter
{
    private readonly bool _isDevelopment;
    public HangfireAdminAuthorizationFilter(bool isDevelopment) => _isDevelopment = isDevelopment;

    public bool Authorize(Hangfire.Dashboard.DashboardContext context)
    {
        // Development: open for local debugging. Otherwise require an
        // authenticated admin — the previous Host=="localhost" check was
        // trivially spoofable via a forged Host header.
        if (_isDevelopment) return true;
        var httpContext = context.GetHttpContext();
        return httpContext.User.FindFirst(System.Security.Claims.ClaimTypes.Role)?.Value == "admin";
    }
}

public partial class Program { }


