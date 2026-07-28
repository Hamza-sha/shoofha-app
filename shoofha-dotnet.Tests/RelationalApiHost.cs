using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.IdentityModel.Tokens.Jwt;
using System.IO;
using System.Net.Http;
using System.Security.Claims;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Data.Sqlite;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.IdentityModel.Tokens;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Filters;

namespace Shoofha.Tests
{
    /// <summary>
    /// A real HTTP pipeline over a REAL RELATIONAL DATABASE.
    ///
    /// WHY THIS EXISTS. Two classes of defect were invisible to the previous tests:
    ///
    ///  1. Anything that depends on WHERE in the pipeline code runs. The idempotency
    ///     hash was computed in an MVC action filter — after model binding had
    ///     already drained the request body — so on a real request it hashed an
    ///     empty body. A <c>DefaultHttpContext</c> with a freshly created
    ///     <c>MemoryStream</c> cannot reproduce that, because nothing in that setup
    ///     consumes the stream. Only an actual HTTP request through actual routing,
    ///     authentication and model binding can.
    ///
    ///  2. Anything that depends on the DATABASE enforcing a constraint. The EF
    ///     in-memory provider does not enforce unique indexes and has no
    ///     transactions, so a test can "prove" that a concurrent insert is rejected
    ///     while the production guarantee is entirely absent.
    ///
    /// SQLite is used rather than PostgreSQL because no PostgreSQL instance and no
    /// container runtime are available in this environment (Docker is not running,
    /// which is also why <c>SignalREndToEndTests</c> cannot run here). SQLite is a
    /// genuine relational engine: it enforces unique indexes, runs real
    /// transactions, and raises a real constraint violation on a losing insert —
    /// which is the property under test. It is NOT a substitute for verifying
    /// PostgreSQL behaviour on the deployment target; that remains a release gate.
    /// </summary>
    public sealed class RelationalApiHost : IAsyncDisposable
    {
        public const string Issuer = "Shoofha";
        public const string Audience = "ShoofhaUsers";
        public const string SecretKey = "test-only-signing-key-that-is-long-enough-for-hmac-sha256";

        private readonly string _dbPath;
        private readonly SqliteConnection _keepAlive;
        private readonly IHost _host;

        public HttpClient Client { get; }
        public IServiceProvider Services => _host.Services;
        public ProbeState Probe { get; }

        private RelationalApiHost(string dbPath, SqliteConnection keepAlive, IHost host, ProbeState probe)
        {
            _dbPath = dbPath;
            _keepAlive = keepAlive;
            _host = host;
            Probe = probe;
            Client = host.GetTestClient();
        }

        public static async Task<RelationalApiHost> StartAsync(
            Action<IServiceCollection>? configureServices = null,
            IDictionary<string, string?>? settings = null)
        {
            // A FILE-backed SQLite database, not `:memory:`. Several connections are
            // opened concurrently by the concurrency tests, and each `:memory:`
            // connection would otherwise get its own private database — the tests
            // would pass while proving nothing.
            var dbPath = Path.Combine(
                Path.GetTempPath(), $"shoofha-tests-{Guid.NewGuid():N}.db");

            var connectionString = new SqliteConnectionStringBuilder
            {
                DataSource = dbPath,
                Cache = SqliteCacheMode.Shared,
                Pooling = true
            }.ToString();

            // Held open for the lifetime of the host so the file is not reclaimed
            // between connections.
            var keepAlive = new SqliteConnection(connectionString);
            await keepAlive.OpenAsync();

            // SQLite serialises writers. Without a busy timeout a concurrent write
            // fails instantly with SQLITE_BUSY, which would masquerade as the
            // constraint violation the tests are looking for.
            await using (var pragma = keepAlive.CreateCommand())
            {
                pragma.CommandText = "PRAGMA journal_mode=WAL; PRAGMA busy_timeout=15000;";
                await pragma.ExecuteNonQueryAsync();
            }

            var probe = new ProbeState();

            var host = await new HostBuilder()
                .ConfigureWebHost(web =>
                {
                    web.UseTestServer();

                    web.ConfigureAppConfiguration(config =>
                        config.AddInMemoryCollection(
                            settings ?? new Dictionary<string, string?>()));

                    web.ConfigureServices(services =>
                    {
                        services.AddDbContext<ApplicationDbContext>(o =>
                            o.UseSqlite(connectionString, sqlite => sqlite.CommandTimeout(15)));

                        services.AddSingleton(probe);
                        services.AddScoped<AccountContext>();
                        services.AddScoped<IAccountContext>(sp => sp.GetRequiredService<AccountContext>());
                        services.AddScoped<IAccountPermissionResolver, AccountPermissionResolver>();
                        services.AddScoped<AccountContextResolver>();

                        services.AddAuthentication(options =>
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
                                ValidIssuer = Issuer,
                                ValidAudience = Audience,
                                IssuerSigningKey = new SymmetricSecurityKey(
                                    Encoding.ASCII.GetBytes(SecretKey))
                            };
                        });

                        services.AddAuthorization();

                        services.AddControllers()
                            .AddApplicationPart(typeof(RelationalApiHost).Assembly)
                            .AddJsonOptions(json =>
                            {
                                // Identical to Program.cs, so a replayed body is
                                // compared against the real wire format.
                                json.JsonSerializerOptions.PropertyNamingPolicy =
                                    System.Text.Json.JsonNamingPolicy.SnakeCaseLower;
                                json.JsonSerializerOptions.DictionaryKeyPolicy =
                                    System.Text.Json.JsonNamingPolicy.SnakeCaseLower;
                            });

                        configureServices?.Invoke(services);
                    });

                    web.Configure(app =>
                    {
                        // The order under test. Idempotency sits after routing (so
                        // endpoint metadata is visible) and after authentication (so
                        // the account resolves), but before the endpoint delegate —
                        // and therefore before model binding.
                        app.UseRouting();
                        app.UseAuthentication();
                        app.UseAuthorization();
                        app.UseMiddleware<Shoofha.WebApi.Middleware.IdempotencyMiddleware>();
                        app.UseEndpoints(e => e.MapControllers());
                    });
                })
                .StartAsync();

            using (var scope = host.Services.CreateScope())
            {
                var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
                await db.Database.EnsureCreatedAsync();
            }

            return new RelationalApiHost(dbPath, keepAlive, host, probe);
        }

        /// <summary>Creates a user, a personal account and an active membership, so
        /// <c>AccountContextResolver</c> resolves for the returned account id.</summary>
        public async Task SeedAccountAsync(string userId, string accountId, string displayName = "Test")
        {
            using var scope = _host.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();

            db.Users.Add(new User
            {
                Id = userId,
                Name = displayName,
                Phone = $"+9627{Guid.NewGuid().ToString("N")[..8]}",
                Email = $"{userId}@example.test",
                PasswordHash = "not-a-real-hash",
                Role = "user",
                LastActiveAccountId = accountId
            });

            db.Accounts.Add(new Account
            {
                Id = accountId,
                AccountType = "personal",
                DisplayName = displayName,
                Username = accountId,
                NormalizedUsername = accountId.ToLowerInvariant(),
                Status = "active"
            });

            db.AccountMembers.Add(new AccountMember
            {
                AccountId = accountId,
                UserId = userId,
                MembershipRole = "owner",
                Status = "active"
            });

            await db.SaveChangesAsync();
        }

        public string TokenFor(string userId, string displayName = "Test")
        {
            var handler = new JwtSecurityTokenHandler();
            var descriptor = new SecurityTokenDescriptor
            {
                Issuer = Issuer,
                Audience = Audience,
                Expires = DateTime.UtcNow.AddMinutes(30),
                Subject = new ClaimsIdentity(new[]
                {
                    new Claim(ClaimTypes.NameIdentifier, userId),
                    new Claim(ClaimTypes.Role, "user"),
                    new Claim(ClaimTypes.Name, displayName)
                }),
                SigningCredentials = new SigningCredentials(
                    new SymmetricSecurityKey(Encoding.ASCII.GetBytes(SecretKey)),
                    SecurityAlgorithms.HmacSha256)
            };
            return handler.WriteToken(handler.CreateToken(descriptor));
        }

        public HttpRequestMessage Post(
            string path, string userId, string? idempotencyKey, string? json,
            string contentType = "application/json")
        {
            var request = new HttpRequestMessage(HttpMethod.Post, path);
            request.Headers.Authorization =
                new System.Net.Http.Headers.AuthenticationHeaderValue("Bearer", TokenFor(userId));

            if (json != null)
                request.Content = new StringContent(json, Encoding.UTF8, contentType);

            if (idempotencyKey != null)
                request.Headers.TryAddWithoutValidation("Idempotency-Key", idempotencyKey);

            return request;
        }

        public async Task<T> WithDbAsync<T>(Func<ApplicationDbContext, Task<T>> work)
        {
            using var scope = _host.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            return await work(db);
        }

        public Task WithDbAsync(Func<ApplicationDbContext, Task> work) =>
            WithDbAsync<object?>(async db => { await work(db); return null; });

        public async ValueTask DisposeAsync()
        {
            Client.Dispose();
            await _host.StopAsync();
            _host.Dispose();

            await _keepAlive.CloseAsync();
            await _keepAlive.DisposeAsync();
            SqliteConnection.ClearAllPools();

            try { File.Delete(_dbPath); } catch (IOException) { /* best effort */ }
        }
    }

    /// <summary>Shared, thread-safe record of what the probe endpoints actually did.</summary>
    public sealed class ProbeState
    {
        private int _executions;

        public int Executions => Volatile.Read(ref _executions);

        /// <summary>Bodies as MVC model-bound them. Proves the request body survived
        /// the middleware that read it.</summary>
        public ConcurrentQueue<string?> BoundStoreIds { get; } = new();

        /// <summary>Ids the probe "created". Distinct per execution, so a replayed
        /// response is distinguishable from a second execution.</summary>
        public ConcurrentQueue<string> CreatedIds { get; } = new();

        /// <summary>Released to let a slow probe finish. Used to hold one request
        /// inside the action while another arrives with the same key.</summary>
        public SemaphoreSlim Gate { get; } = new(0);

        public string NextId()
        {
            var n = Interlocked.Increment(ref _executions);
            var id = $"probe-{n}";
            CreatedIds.Enqueue(id);
            return id;
        }
    }

    public sealed class ProbeRequestDto
    {
        public string? StoreId { get; set; }
        public int Quantity { get; set; }
    }

    /// <summary>
    /// Stands in for the real idempotent endpoint (<c>POST /api/v1/orders</c>).
    ///
    /// It carries the same attribute stack that endpoint carries —
    /// <c>[Authorize]</c>, <c>[RequireAccountContext]</c>, <c>[Idempotent]</c> — and
    /// binds a <c>[FromBody]</c> DTO, which is what makes it able to detect a
    /// middleware that forgets to rewind the request stream. Using the real
    /// <c>OrdersController</c> would drag in stores, products, stock, pricing and
    /// configuration, none of which is what these tests are about.
    /// </summary>
    [ApiController]
    [Route("api/v1/probe")]
    public class IdempotencyProbeController : ControllerBase
    {
        private readonly ProbeState _state;

        public IdempotencyProbeController(ProbeState state) => _state = state;

        [Authorize]
        [RequireAccountContext]
        [Idempotent]
        [HttpPost("orders")]
        public IActionResult Create([FromBody] ProbeRequestDto req)
        {
            _state.BoundStoreIds.Enqueue(req?.StoreId);
            return StatusCode(201, new { id = _state.NextId(), store_id = req?.StoreId });
        }

        /// <summary>Blocks inside the action until the gate is released, so a second
        /// request carrying the same key arrives while the first is still running.</summary>
        [Authorize]
        [RequireAccountContext]
        [Idempotent]
        [HttpPost("orders/slow")]
        public async Task<IActionResult> CreateSlow([FromBody] ProbeRequestDto req)
        {
            _state.BoundStoreIds.Enqueue(req?.StoreId);
            var id = _state.NextId();
            await _state.Gate.WaitAsync(TimeSpan.FromSeconds(20));
            return StatusCode(201, new { id, store_id = req?.StoreId });
        }

        /// <summary>Waits on the gate but honours <c>RequestAborted</c>, so a client
        /// disconnect really does abandon the action mid-flight.</summary>
        [Authorize]
        [RequireAccountContext]
        [Idempotent]
        [HttpPost("orders/cancellable")]
        public async Task<IActionResult> CreateCancellable([FromBody] ProbeRequestDto req)
        {
            _state.BoundStoreIds.Enqueue(req?.StoreId);
            var id = _state.NextId();
            await _state.Gate.WaitAsync(TimeSpan.FromSeconds(20), HttpContext.RequestAborted);
            return StatusCode(201, new { id, store_id = req?.StoreId });
        }

        [Authorize]
        [RequireAccountContext]
        [Idempotent]
        [HttpPost("orders/fail")]
        public IActionResult CreateFailing([FromBody] ProbeRequestDto req)
        {
            _state.NextId();
            return StatusCode(500, new { code = "PROBE_FAILED", message = "فشل", detail = "فشل", errors = new { } });
        }

        /// <summary>Returns a response larger than the retention ceiling, to drive
        /// the "the operation happened but its response was not retained" path.</summary>
        [Authorize]
        [RequireAccountContext]
        [Idempotent]
        [HttpPost("orders/huge")]
        public IActionResult CreateHuge([FromBody] ProbeRequestDto req)
        {
            _state.BoundStoreIds.Enqueue(req?.StoreId);
            return StatusCode(201, new
            {
                id = _state.NextId(),
                padding = new string('x', 400 * 1024)
            });
        }

        /// <summary>Not marked <c>[Idempotent]</c>: proves the middleware is inert on
        /// endpoints that did not opt in, even when a key is supplied.</summary>
        [Authorize]
        [RequireAccountContext]
        [HttpPost("orders/unmarked")]
        public IActionResult CreateUnmarked([FromBody] ProbeRequestDto req)
        {
            _state.BoundStoreIds.Enqueue(req?.StoreId);
            return StatusCode(201, new { id = _state.NextId() });
        }
    }
}
