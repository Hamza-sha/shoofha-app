using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shoofha.WebApi.Migrations
{
    /// <inheritdoc />
    public partial class AddAccountContext : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "NormalizedUsername",
                table: "Accounts",
                type: "text",
                nullable: false,
                defaultValue: "");

            // Populate NormalizedUsername for existing rows BEFORE the unique index
            // (all-empty defaults would otherwise collide). Backfilled usernames are
            // already lowercase, so this is effectively an identity copy for them.
            migrationBuilder.Sql("UPDATE \"Accounts\" SET \"NormalizedUsername\" = lower(btrim(\"Username\"));");

            migrationBuilder.CreateIndex(
                name: "IX_Accounts_NormalizedUsername",
                table: "Accounts",
                column: "NormalizedUsername",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Accounts_NormalizedUsername",
                table: "Accounts");

            migrationBuilder.DropColumn(
                name: "NormalizedUsername",
                table: "Accounts");
        }
    }
}
