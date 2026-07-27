using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shoofha.WebApi.Migrations
{
    /// <inheritdoc />
    public partial class ReshapeIdempotencyRecordForClaims : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AlterColumn<int>(
                name: "StatusCode",
                table: "IdempotencyRecords",
                type: "integer",
                nullable: true,
                oldClrType: typeof(int),
                oldType: "integer");

            migrationBuilder.AlterColumn<string>(
                name: "ResponseBody",
                table: "IdempotencyRecords",
                type: "text",
                nullable: true,
                oldClrType: typeof(string),
                oldType: "text");

            migrationBuilder.AddColumn<string>(
                name: "ClaimToken",
                table: "IdempotencyRecords",
                type: "character varying(64)",
                maxLength: 64,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<DateTime>(
                name: "ClaimedAt",
                table: "IdempotencyRecords",
                type: "timestamp with time zone",
                nullable: false,
                defaultValue: new DateTime(1, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified));

            migrationBuilder.AddColumn<DateTime>(
                name: "CompletedAt",
                table: "IdempotencyRecords",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "ResponseTruncated",
                table: "IdempotencyRecords",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<string>(
                name: "Status",
                table: "IdempotencyRecords",
                type: "character varying(20)",
                maxLength: 20,
                nullable: false,
                defaultValue: "");

            // Backfill. Every row written by the previous mechanism was created
            // ONLY after a successful action, so those rows are completed by
            // definition. Left at the column defaults they would instead read as
            // empty-status claims dated 0001-01-01 — which the stale-claim path
            // would treat as abandoned and allow a caller to re-execute, defeating
            // the record. The claim token is randomised per row so it behaves as a
            // concurrency token from the first update onwards.
            migrationBuilder.Sql("""
                UPDATE "IdempotencyRecords"
                   SET "Status"      = 'completed',
                       "ClaimedAt"   = "CreatedAt",
                       "CompletedAt" = "CreatedAt",
                       "ClaimToken"  = md5(random()::text || clock_timestamp()::text)
                 WHERE "Status" = '';
                """);

            migrationBuilder.CreateIndex(
                name: "IX_IdempotencyRecords_ClaimedAt",
                table: "IdempotencyRecords",
                column: "ClaimedAt");

            migrationBuilder.CreateIndex(
                name: "IX_IdempotencyRecords_Status_ClaimedAt",
                table: "IdempotencyRecords",
                columns: new[] { "Status", "ClaimedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_IdempotencyRecords_ClaimedAt",
                table: "IdempotencyRecords");

            migrationBuilder.DropIndex(
                name: "IX_IdempotencyRecords_Status_ClaimedAt",
                table: "IdempotencyRecords");

            migrationBuilder.DropColumn(
                name: "ClaimToken",
                table: "IdempotencyRecords");

            migrationBuilder.DropColumn(
                name: "ClaimedAt",
                table: "IdempotencyRecords");

            migrationBuilder.DropColumn(
                name: "CompletedAt",
                table: "IdempotencyRecords");

            migrationBuilder.DropColumn(
                name: "ResponseTruncated",
                table: "IdempotencyRecords");

            migrationBuilder.DropColumn(
                name: "Status",
                table: "IdempotencyRecords");

            // Rolling back re-imposes NOT NULL, which PostgreSQL refuses while any
            // row still holds a null. In-progress claims and expired bodies are
            // exactly the rows that do.
            migrationBuilder.Sql("""
                DELETE FROM "IdempotencyRecords"
                 WHERE "StatusCode" IS NULL OR "ResponseBody" IS NULL;
                """);

            migrationBuilder.AlterColumn<int>(
                name: "StatusCode",
                table: "IdempotencyRecords",
                type: "integer",
                nullable: false,
                defaultValue: 0,
                oldClrType: typeof(int),
                oldType: "integer",
                oldNullable: true);

            migrationBuilder.AlterColumn<string>(
                name: "ResponseBody",
                table: "IdempotencyRecords",
                type: "text",
                nullable: false,
                defaultValue: "",
                oldClrType: typeof(string),
                oldType: "text",
                oldNullable: true);
        }
    }
}
