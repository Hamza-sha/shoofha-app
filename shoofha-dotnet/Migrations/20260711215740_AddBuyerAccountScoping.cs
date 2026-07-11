using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shoofha.WebApi.Migrations
{
    /// <inheritdoc />
    public partial class AddBuyerAccountScoping : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_StoreFollows_UserId_StoreId",
                table: "StoreFollows");

            migrationBuilder.DropIndex(
                name: "IX_CartItems_UserId_ProductId",
                table: "CartItems");

            migrationBuilder.AddColumn<string>(
                name: "FollowerAccountId",
                table: "StoreFollows",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AuthorAccountId",
                table: "Reviews",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "BuyerAccountId",
                table: "Orders",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "BuyerDisplayName",
                table: "Orders",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "StoreName",
                table: "Orders",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "ProductName",
                table: "OrderItems",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "AccountId",
                table: "CartItems",
                type: "text",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "AccountSavedContents",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    ContentType = table.Column<string>(type: "text", nullable: false),
                    ContentId = table.Column<string>(type: "text", nullable: false),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AccountSavedContents", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "AccountSavedProducts",
                columns: table => new
                {
                    Id = table.Column<string>(type: "text", nullable: false),
                    AccountId = table.Column<string>(type: "text", nullable: false),
                    ProductId = table.Column<string>(type: "text", nullable: false),
                    CreatedAt = table.Column<DateTime>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_AccountSavedProducts", x => x.Id);
                    table.ForeignKey(
                        name: "FK_AccountSavedProducts_Products_ProductId",
                        column: x => x.ProductId,
                        principalTable: "Products",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "IX_StoreFollows_FollowerAccountId_StoreId",
                table: "StoreFollows",
                columns: new[] { "FollowerAccountId", "StoreId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_StoreFollows_UserId_StoreId",
                table: "StoreFollows",
                columns: new[] { "UserId", "StoreId" });

            migrationBuilder.CreateIndex(
                name: "IX_Reviews_AuthorAccountId",
                table: "Reviews",
                column: "AuthorAccountId");

            migrationBuilder.CreateIndex(
                name: "IX_Orders_BuyerAccountId_CreatedAt",
                table: "Orders",
                columns: new[] { "BuyerAccountId", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_CartItems_AccountId",
                table: "CartItems",
                column: "AccountId");

            migrationBuilder.CreateIndex(
                name: "IX_CartItems_AccountId_ProductId",
                table: "CartItems",
                columns: new[] { "AccountId", "ProductId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_CartItems_UserId_ProductId",
                table: "CartItems",
                columns: new[] { "UserId", "ProductId" });

            migrationBuilder.CreateIndex(
                name: "IX_AccountSavedContents_AccountId",
                table: "AccountSavedContents",
                column: "AccountId");

            migrationBuilder.CreateIndex(
                name: "IX_AccountSavedContents_AccountId_ContentType_ContentId",
                table: "AccountSavedContents",
                columns: new[] { "AccountId", "ContentType", "ContentId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_AccountSavedProducts_AccountId",
                table: "AccountSavedProducts",
                column: "AccountId");

            migrationBuilder.CreateIndex(
                name: "IX_AccountSavedProducts_AccountId_ProductId",
                table: "AccountSavedProducts",
                columns: new[] { "AccountId", "ProductId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_AccountSavedProducts_ProductId",
                table: "AccountSavedProducts",
                column: "ProductId");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "AccountSavedContents");

            migrationBuilder.DropTable(
                name: "AccountSavedProducts");

            migrationBuilder.DropIndex(
                name: "IX_StoreFollows_FollowerAccountId_StoreId",
                table: "StoreFollows");

            migrationBuilder.DropIndex(
                name: "IX_StoreFollows_UserId_StoreId",
                table: "StoreFollows");

            migrationBuilder.DropIndex(
                name: "IX_Reviews_AuthorAccountId",
                table: "Reviews");

            migrationBuilder.DropIndex(
                name: "IX_Orders_BuyerAccountId_CreatedAt",
                table: "Orders");

            migrationBuilder.DropIndex(
                name: "IX_CartItems_AccountId",
                table: "CartItems");

            migrationBuilder.DropIndex(
                name: "IX_CartItems_AccountId_ProductId",
                table: "CartItems");

            migrationBuilder.DropIndex(
                name: "IX_CartItems_UserId_ProductId",
                table: "CartItems");

            migrationBuilder.DropColumn(
                name: "FollowerAccountId",
                table: "StoreFollows");

            migrationBuilder.DropColumn(
                name: "AuthorAccountId",
                table: "Reviews");

            migrationBuilder.DropColumn(
                name: "BuyerAccountId",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "BuyerDisplayName",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "StoreName",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "ProductName",
                table: "OrderItems");

            migrationBuilder.DropColumn(
                name: "AccountId",
                table: "CartItems");

            migrationBuilder.CreateIndex(
                name: "IX_StoreFollows_UserId_StoreId",
                table: "StoreFollows",
                columns: new[] { "UserId", "StoreId" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_CartItems_UserId_ProductId",
                table: "CartItems",
                columns: new[] { "UserId", "ProductId" },
                unique: true);
        }
    }
}
