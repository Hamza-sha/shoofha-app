using System;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace Shoofha.Infrastructure.Data
{
    /// <summary>
    /// Used ONLY by the EF Core CLI (`dotnet ef migrations …`) at design time.
    /// Having this factory means the tools build the DbContext directly instead
    /// of booting Program.cs (which would run middleware, Redis/Hangfire wiring
    /// and the startup DB-init block). Not used by the running application.
    ///
    /// Connection precedence: env var SHOOFHA_DESIGN_CONNECTION, else a local
    /// dev default. No production secret lives here.
    /// </summary>
    public class DesignTimeDbContextFactory : IDesignTimeDbContextFactory<ApplicationDbContext>
    {
        public ApplicationDbContext CreateDbContext(string[] args)
        {
            var connectionString =
                Environment.GetEnvironmentVariable("SHOOFHA_DESIGN_CONNECTION")
                ?? "Host=localhost;Database=shoofha_db;Username=shoofha_user;Password=shoofha_secure_password_2026";

            var options = new DbContextOptionsBuilder<ApplicationDbContext>()
                .UseNpgsql(connectionString, b => b.MigrationsAssembly("Shoofha.WebApi"))
                .Options;

            return new ApplicationDbContext(options);
        }
    }
}
