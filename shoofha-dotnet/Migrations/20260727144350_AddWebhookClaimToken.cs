using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shoofha.WebApi.Migrations
{
    /// <inheritdoc />
    public partial class AddWebhookClaimToken : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "ClaimToken",
                table: "ProcessedWebhookEvents",
                type: "character varying(64)",
                maxLength: 64,
                nullable: false,
                defaultValue: "");

            // Existing rows must not all share the empty token: a concurrency token
            // that is identical everywhere would let two instances that both judge a
            // claim stale both reacquire it — precisely what it exists to prevent.
            // Randomised per row.
            migrationBuilder.Sql("""
                UPDATE "ProcessedWebhookEvents"
                   SET "ClaimToken" = md5(random()::text || clock_timestamp()::text)
                 WHERE "ClaimToken" = '';
                """);

            // CompletedAt is deliberately NOT backfilled. A surviving row with a null
            // CompletedAt is exactly the case this change exists to fix: the process
            // claimed the event and died before finishing, and the old code then
            // discarded every retry as a duplicate. Marking those rows completed here
            // would make that loss permanent. Left as they are, they read as expired
            // claims, so a redelivery is reprocessed — which is safe, because the
            // handlers are individually idempotent (Order.IsPaid, StockRestoredAt,
            // and a monotonic RefundedMinorUnits).

            migrationBuilder.CreateIndex(
                name: "IX_ProcessedWebhookEvents_CompletedAt",
                table: "ProcessedWebhookEvents",
                column: "CompletedAt");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_ProcessedWebhookEvents_CompletedAt",
                table: "ProcessedWebhookEvents");

            migrationBuilder.DropColumn(
                name: "ClaimToken",
                table: "ProcessedWebhookEvents");
        }
    }
}
