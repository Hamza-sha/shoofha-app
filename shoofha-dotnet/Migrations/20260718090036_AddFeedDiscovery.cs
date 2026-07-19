using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shoofha.WebApi.Migrations
{
    /// <inheritdoc />
    public partial class AddFeedDiscovery : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "AccountContentFeedbacks",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    ItemType = table.Column<string>(type: "text", nullable: false),
                    ItemId = table.Column<string>(type: "text", nullable: false),
                    FeedbackType = table.Column<string>(type: "text", nullable: false),
                    ReasonCode = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AccountContentFeedbacks", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "ExperimentAssignments",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    ExperimentKey = table.Column<string>(type: "text", nullable: false),
                    Variant = table.Column<string>(type: "text", nullable: false),
                    BucketValue = table.Column<int>(type: "integer", nullable: false),
                    AssignedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ExperimentAssignments", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "FeedInteractionEvents",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    EventId = table.Column<string>(type: "text", nullable: false),
                    EventVersion = table.Column<int>(type: "integer", nullable: false),
                    EventType = table.Column<string>(type: "text", nullable: false),
                    UserId = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    SessionId = table.Column<string>(type: "text", nullable: true),
                    Surface = table.Column<string>(type: "text", nullable: true),
                    ItemId = table.Column<string>(type: "text", nullable: true),
                    ItemType = table.Column<string>(type: "text", nullable: true),
                    StoreId = table.Column<string>(type: "text", nullable: true),
                    CreatorAccountId = table.Column<string>(type: "text", nullable: true),
                    Position = table.Column<int>(type: "integer", nullable: true),
                    CandidateSource = table.Column<string>(type: "text", nullable: true),
                    ReasonCode = table.Column<string>(type: "text", nullable: true),
                    ExperimentId = table.Column<string>(type: "text", nullable: true),
                    FeedRequestId = table.Column<string>(type: "text", nullable: true),
                    WatchTimeMs = table.Column<long>(type: "bigint", nullable: true),
                    MetricName = table.Column<string>(type: "text", nullable: true),
                    MetricValue = table.Column<double>(type: "double precision", nullable: true),
                    OccurredAtClient = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                    ServerReceivedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_FeedInteractionEvents", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "FeedRequestLogs",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    UserId = table.Column<string>(type: "text", nullable: false),
                    Surface = table.Column<string>(type: "text", nullable: false),
                    SessionSeed = table.Column<long>(type: "bigint", nullable: false),
                    Offset = table.Column<int>(type: "integer", nullable: false),
                    Limit = table.Column<int>(type: "integer", nullable: false),
                    CandidateCount = table.Column<int>(type: "integer", nullable: false),
                    EligibleCount = table.Column<int>(type: "integer", nullable: false),
                    ReturnedCount = table.Column<int>(type: "integer", nullable: false),
                    ServedFromCache = table.Column<bool>(type: "boolean", nullable: false),
                    DurationMs = table.Column<long>(type: "bigint", nullable: false),
                    ExperimentId = table.Column<string>(type: "text", nullable: true),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_FeedRequestLogs", x => x.Id);
                });

            migrationBuilder.CreateIndex(
                name: "IX_Reels_CreatedAt",
                table: "Reels",
                column: "CreatedAt");

            migrationBuilder.CreateIndex(
                name: "IX_Products_CreatedAt",
                table: "Products",
                column: "CreatedAt");

            migrationBuilder.CreateIndex(
                name: "IX_AccountContentFeedbacks_AccountId_FeedbackType",
                table: "AccountContentFeedbacks",
                columns: new[] { "AccountId", "FeedbackType" });

            migrationBuilder.CreateIndex(
                name: "IX_AccountContentFeedbacks_AccountId_ItemType_ItemId_FeedbackT~",
                table: "AccountContentFeedbacks",
                columns: new[] { "AccountId", "ItemType", "ItemId", "FeedbackType" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_ExperimentAssignments_AccountId_ExperimentKey",
                table: "ExperimentAssignments",
                columns: new[] { "AccountId", "ExperimentKey" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_FeedInteractionEvents_AccountId_EventId",
                table: "FeedInteractionEvents",
                columns: new[] { "AccountId", "EventId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_FeedInteractionEvents_AccountId_EventType_ServerReceivedAt",
                table: "FeedInteractionEvents",
                columns: new[] { "AccountId", "EventType", "ServerReceivedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_FeedInteractionEvents_FeedRequestId",
                table: "FeedInteractionEvents",
                column: "FeedRequestId");

            migrationBuilder.CreateIndex(
                name: "IX_FeedInteractionEvents_ItemType_ItemId",
                table: "FeedInteractionEvents",
                columns: new[] { "ItemType", "ItemId" });

            migrationBuilder.CreateIndex(
                name: "IX_FeedRequestLogs_AccountId_CreatedAt",
                table: "FeedRequestLogs",
                columns: new[] { "AccountId", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_FeedRequestLogs_Surface_CreatedAt",
                table: "FeedRequestLogs",
                columns: new[] { "Surface", "CreatedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "AccountContentFeedbacks");

            migrationBuilder.DropTable(
                name: "ExperimentAssignments");

            migrationBuilder.DropTable(
                name: "FeedInteractionEvents");

            migrationBuilder.DropTable(
                name: "FeedRequestLogs");

            migrationBuilder.DropIndex(
                name: "IX_Reels_CreatedAt",
                table: "Reels");

            migrationBuilder.DropIndex(
                name: "IX_Products_CreatedAt",
                table: "Products");
        }
    }
}
