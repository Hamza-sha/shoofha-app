using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.WebApi.Filters;

namespace Shoofha.WebApi.Controllers
{
    /// <summary>
    /// POST /api/v1/events — batched interaction/telemetry ingest
    /// (EVENT_TAXONOMY_V1). Hard rules:
    ///  • UserId/AccountId are stamped from the validated account context —
    ///    the payload cannot impersonate anyone (those fields don't even bind).
    ///  • Closed event-type allowlist; only typed columns are stored (no blobs,
    ///    no emails/phones/tokens can enter the table).
    ///  • Idempotent per (AccountId, EventId): replays count as duplicates.
    ///  • hidden/reported/not_interested also upsert AccountContentFeedback,
    ///    which the feed eligibility gate enforces on the next request.
    /// </summary>
    [Authorize]
    [ApiController]
    [Route("api/v1/events")]
    [RequireAccountContext]
    public class EventsController : ControllerBase
    {
        private const int MaxBatchSize = 100;

        private readonly ApplicationDbContext _db;
        private readonly IAccountContext _account;
        private readonly ITrendingVelocityService _trending;
        private readonly ILogger<EventsController> _logger;

        public EventsController(
            ApplicationDbContext db, IAccountContext account,
            ITrendingVelocityService trending, ILogger<EventsController> logger)
        {
            _db = db;
            _account = account;
            _trending = trending;
            _logger = logger;
        }

        [HttpPost]
        public async Task<IActionResult> IngestBatch([FromBody] EventsBatchDto batch, CancellationToken ct)
        {
            if (batch?.Events == null || batch.Events.Count == 0)
            {
                return BadRequest(new
                {
                    code = "EVENTS_EMPTY",
                    message = "لا توجد أحداث في الطلب",
                    detail = "لا توجد أحداث في الطلب",
                    errors = new { }
                });
            }

            if (batch.Events.Count > MaxBatchSize)
            {
                return BadRequest(new
                {
                    code = "EVENTS_BATCH_TOO_LARGE",
                    message = $"الحد الأقصى {MaxBatchSize} حدثاً في الطلب الواحد",
                    detail = $"الحد الأقصى {MaxBatchSize} حدثاً في الطلب الواحد",
                    errors = new { }
                });
            }

            var accountId = _account.AccountId;
            var userId = _account.UserId;
            var now = DateTime.UtcNow;

            var accepted = 0;
            var rejected = 0;
            var duplicates = 0;

            // In-batch dedup first, then a single existence query against the DB.
            var seenIds = new HashSet<string>();
            var valid = new List<ClientEventDto>();
            foreach (var e in batch.Events)
            {
                if (!IsValid(e)) { rejected++; continue; }
                if (!seenIds.Add(e.EventId)) { duplicates++; continue; }
                valid.Add(e);
            }

            var batchIds = valid.Select(e => e.EventId).ToList();
            var existing = batchIds.Count == 0
                ? new HashSet<string>()
                : (await _db.FeedInteractionEvents.AsNoTracking()
                    .Where(f => f.AccountId == accountId && batchIds.Contains(f.EventId))
                    .Select(f => f.EventId)
                    .ToListAsync(ct)).ToHashSet();

            var feedbackUpserts = new List<AccountContentFeedback>();
            foreach (var e in valid)
            {
                if (existing.Contains(e.EventId)) { duplicates++; continue; }

                _db.FeedInteractionEvents.Add(new FeedInteractionEvent
                {
                    EventId = e.EventId,
                    EventVersion = e.EventVersion,
                    EventType = e.EventType,
                    UserId = userId,
                    AccountId = accountId,
                    SessionId = e.SessionId,
                    Surface = e.Surface,
                    ItemId = e.ItemId,
                    ItemType = e.ItemType,
                    StoreId = e.StoreId,
                    CreatorAccountId = e.CreatorAccountId,
                    Position = e.Position,
                    CandidateSource = e.CandidateSource,
                    ReasonCode = e.ReasonCode,
                    ExperimentId = e.ExperimentId,
                    FeedRequestId = e.FeedRequestId,
                    WatchTimeMs = e.WatchTimeMs,
                    MetricName = e.MetricName,
                    MetricValue = e.MetricValue,
                    OccurredAtClient = e.OccurredAt,
                    ServerReceivedAt = now
                });
                accepted++;

                // Negative-feedback events feed the mandatory eligibility gate.
                if (FeedEventTypes.FeedbackTypeByEvent.TryGetValue(e.EventType, out var feedbackType)
                    && !string.IsNullOrEmpty(e.ItemId)
                    && !string.IsNullOrEmpty(e.ItemType))
                {
                    feedbackUpserts.Add(new AccountContentFeedback
                    {
                        AccountId = accountId,
                        ItemType = e.ItemType!,
                        ItemId = e.ItemId!,
                        FeedbackType = feedbackType,
                        ReasonCode = e.ReasonCode
                    });
                }
            }

            foreach (var feedback in feedbackUpserts)
            {
                var exists = await _db.AccountContentFeedbacks.AnyAsync(f =>
                    f.AccountId == feedback.AccountId
                    && f.ItemType == feedback.ItemType
                    && f.ItemId == feedback.ItemId
                    && f.FeedbackType == feedback.FeedbackType, ct);
                if (!exists) _db.AccountContentFeedbacks.Add(feedback);
            }

            try
            {
                await _db.SaveChangesAsync(ct);
            }
            catch (DbUpdateException ex)
            {
                // Race on the (AccountId, EventId) unique index — a concurrent
                // request already stored some rows. Count them as duplicates.
                _logger.LogInformation(ex, "Event ingest hit idempotency index; retrying row-by-row.");
                _db.ChangeTracker.Clear();
                (accepted, duplicates) = await IngestRowByRowAsync(valid, existing, accountId, userId, now, ct);
            }

            // Accepted item-level signals feed trending velocity. RecordAsync
            // swallows its own failures — telemetry ingest never depends on Redis.
            foreach (var e in valid)
            {
                if (existing.Contains(e.EventId)) continue;
                if (string.IsNullOrEmpty(e.ItemId) || string.IsNullOrEmpty(e.ItemType)) continue;
                await _trending.RecordAsync(
                    new TrendingSignal(e.ItemType!, e.ItemId!, accountId, e.EventType, e.WatchTimeMs), ct);
            }

            return Ok(new EventsIngestResponseDto
            {
                Accepted = accepted,
                Duplicates = duplicates,
                Rejected = rejected
            });
        }

        private async Task<(int Accepted, int Duplicates)> IngestRowByRowAsync(
            List<ClientEventDto> valid, HashSet<string> knownExisting,
            string accountId, string userId, DateTime now, CancellationToken ct)
        {
            var accepted = 0;
            var duplicates = knownExisting.Count(id => valid.Any(v => v.EventId == id));
            foreach (var e in valid)
            {
                if (knownExisting.Contains(e.EventId)) continue;
                try
                {
                    _db.FeedInteractionEvents.Add(new FeedInteractionEvent
                    {
                        EventId = e.EventId,
                        EventVersion = e.EventVersion,
                        EventType = e.EventType,
                        UserId = userId,
                        AccountId = accountId,
                        SessionId = e.SessionId,
                        Surface = e.Surface,
                        ItemId = e.ItemId,
                        ItemType = e.ItemType,
                        StoreId = e.StoreId,
                        CreatorAccountId = e.CreatorAccountId,
                        Position = e.Position,
                        CandidateSource = e.CandidateSource,
                        ReasonCode = e.ReasonCode,
                        ExperimentId = e.ExperimentId,
                        FeedRequestId = e.FeedRequestId,
                        WatchTimeMs = e.WatchTimeMs,
                        MetricName = e.MetricName,
                        MetricValue = e.MetricValue,
                        OccurredAtClient = e.OccurredAt,
                        ServerReceivedAt = now
                    });
                    await _db.SaveChangesAsync(ct);
                    accepted++;
                }
                catch (DbUpdateException)
                {
                    _db.ChangeTracker.Clear();
                    duplicates++;
                }
            }
            return (accepted, duplicates);
        }

        private static bool IsValid(ClientEventDto e)
        {
            if (string.IsNullOrWhiteSpace(e.EventId) || e.EventId.Length > 64 || e.EventId.Contains(' '))
                return false;
            if (string.IsNullOrWhiteSpace(e.EventType) || !FeedEventTypes.All.Contains(e.EventType))
                return false;
            if (e.EventVersion is < 1 or > 100) return false;
            if (e.ItemType != null && !FeedItemTypes.All.Contains(e.ItemType)) return false;
            if (e.WatchTimeMs is < 0 or > 86_400_000) return false;
            if (e.Position is < 0 or > 100_000) return false;
            if (e.MetricValue is < 0 or > 1e12) return false;
            if (TooLong(e.SessionId, 64) || TooLong(e.Surface, 32) || TooLong(e.ItemId, 80)
                || TooLong(e.StoreId, 80) || TooLong(e.CreatorAccountId, 80)
                || TooLong(e.CandidateSource, 48) || TooLong(e.ReasonCode, 48)
                || TooLong(e.ExperimentId, 80) || TooLong(e.FeedRequestId, 80)
                || TooLong(e.MetricName, 48))
                return false;
            return true;
        }

        private static bool TooLong(string? value, int max) => value != null && value.Length > max;
    }
}
