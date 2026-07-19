using System;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Deterministic bucketing: SHA-256("{experimentKey}:{accountId}") → bucket
    /// 0..99; bucket &lt; TreatmentPercent ⇒ treatment. The ExperimentAssignment
    /// row is an exposure RECORD for analysis joins — the hash is the source of
    /// truth, so a lost row can never flip a variant.
    /// </summary>
    public class ExperimentService : IExperimentService
    {
        private readonly ApplicationDbContext _db;
        private readonly IConfiguration _config;
        private readonly ILogger<ExperimentService> _logger;

        public ExperimentService(ApplicationDbContext db, IConfiguration config, ILogger<ExperimentService> logger)
        {
            _db = db;
            _config = config;
            _logger = logger;
        }

        public async Task<ExperimentVariant> GetVariantAsync(
            string accountId, string experimentKey, CancellationToken ct = default)
        {
            var bucket = ComputeBucket(accountId, experimentKey);

            var enabled = _config.GetValue($"Experiments:{experimentKey}:Enabled", false);
            if (!enabled)
                return new ExperimentVariant(experimentKey, ExperimentVariant.Control, bucket, false);

            var treatmentPercent = Math.Clamp(
                _config.GetValue($"Experiments:{experimentKey}:TreatmentPercent", 0), 0, 100);
            var variant = bucket < treatmentPercent
                ? ExperimentVariant.Treatment
                : ExperimentVariant.Control;

            await RecordExposureAsync(accountId, experimentKey, variant, bucket, ct);
            return new ExperimentVariant(experimentKey, variant, bucket, true);
        }

        public static int ComputeBucket(string accountId, string experimentKey)
        {
            var hash = SHA256.HashData(Encoding.UTF8.GetBytes($"{experimentKey}:{accountId}"));
            return (int)(BitConverter.ToUInt32(hash, 0) % 100);
        }

        private async Task RecordExposureAsync(
            string accountId, string experimentKey, string variant, int bucket, CancellationToken ct)
        {
            try
            {
                var exists = await _db.ExperimentAssignments.AsNoTracking()
                    .AnyAsync(a => a.AccountId == accountId && a.ExperimentKey == experimentKey, ct);
                if (exists) return;

                _db.ExperimentAssignments.Add(new ExperimentAssignment
                {
                    AccountId = accountId,
                    ExperimentKey = experimentKey,
                    Variant = variant,
                    BucketValue = bucket
                });
                await _db.SaveChangesAsync(ct);
            }
            catch (DbUpdateException)
            {
                // Concurrent first exposure — the unique index kept one row; fine.
                _db.ChangeTracker.Clear();
            }
            catch (Exception ex)
            {
                // Exposure recording must never break the feed.
                _logger.LogWarning(ex, "Experiment exposure record failed for {Key}", experimentKey);
            }
        }
    }
}
