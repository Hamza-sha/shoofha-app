using Microsoft.EntityFrameworkCore;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>Helpers for classifying PostgreSQL errors without leaking details.</summary>
    public static class PgErrors
    {
        /// <summary>True when the exception is a unique-constraint violation on the
        /// Account NormalizedUsername/Username index (concurrent account creation race).
        /// Unrelated DB errors return false so callers never retry them.</summary>
        public static bool IsUsernameUniqueViolation(DbUpdateException ex)
        {
            if (ex.InnerException is Npgsql.PostgresException pg && pg.SqlState == "23505")
            {
                var c = pg.ConstraintName ?? "";
                return c.Contains("NormalizedUsername") || c.Contains("Username");
            }
            return false;
        }
    }
}
