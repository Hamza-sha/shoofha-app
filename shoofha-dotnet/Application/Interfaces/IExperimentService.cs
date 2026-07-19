using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    /// <summary>Resolved variant for one (account, experiment) pair.</summary>
    public sealed record ExperimentVariant(string ExperimentKey, string Variant, int Bucket, bool Enabled)
    {
        public const string Control = "control";
        public const string Treatment = "treatment";

        /// <summary>Client-facing id joined to events (e.g. "feed_ranking_v1:control").</summary>
        public string ExperimentId => $"{ExperimentKey}:{Variant}";
    }

    /// <summary>
    /// Server-authoritative experiment assignment. Deterministic pure function of
    /// (AccountId, ExperimentKey) — the client can NEVER assign itself, and the
    /// same account always resolves the same variant. Config kill switch:
    /// Experiments:{key}:Enabled=false ⇒ everyone is control instantly.
    /// </summary>
    public interface IExperimentService
    {
        Task<ExperimentVariant> GetVariantAsync(string accountId, string experimentKey, CancellationToken ct = default);
    }
}
