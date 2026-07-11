CREATE TABLE IF NOT EXISTS "__EFMigrationsHistory" (
    "MigrationId" character varying(150) NOT NULL,
    "ProductVersion" character varying(32) NOT NULL,
    CONSTRAINT "PK___EFMigrationsHistory" PRIMARY KEY ("MigrationId")
);

START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Campaigns" (
        "Id" text NOT NULL,
        "Title" text NOT NULL,
        "Description" text,
        "ImageUrl" text,
        "TargetUrl" text,
        "StartDate" timestamp with time zone NOT NULL,
        "EndDate" timestamp with time zone NOT NULL,
        "IsActive" boolean NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Campaigns" PRIMARY KEY ("Id")
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Categories" (
        "Id" text NOT NULL,
        "Name" text NOT NULL,
        "NameAr" text NOT NULL,
        "Slug" text NOT NULL,
        "Icon" text,
        "Color" text,
        "SortOrder" integer NOT NULL,
        "Subcategories" text,
        "IsActive" boolean NOT NULL,
        CONSTRAINT "PK_Categories" PRIMARY KEY ("Id")
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Conversations" (
        "Id" text NOT NULL,
        "StoreId" text NOT NULL,
        "UserId" text NOT NULL,
        "StoreName" text NOT NULL,
        "CustomerName" text NOT NULL,
        "LastMessage" text,
        "UpdatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Conversations" PRIMARY KEY ("Id")
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Coupons" (
        "Id" text NOT NULL,
        "Code" text NOT NULL,
        "DiscountType" text NOT NULL,
        "DiscountValue" double precision NOT NULL,
        "MaxUses" integer NOT NULL,
        "UsesCount" integer NOT NULL,
        "ExpiryDate" timestamp with time zone NOT NULL,
        "IsActive" boolean NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Coupons" PRIMARY KEY ("Id")
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Users" (
        "Id" text NOT NULL,
        "Phone" text,
        "Name" text NOT NULL,
        "Email" text,
        "PasswordHash" text NOT NULL,
        "AvatarUrl" text,
        "Bio" text,
        "Interests" text,
        "IsActive" boolean NOT NULL,
        "IsVerified" boolean NOT NULL,
        "Role" text NOT NULL,
        "FcmToken" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        "UpdatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Users" PRIMARY KEY ("Id")
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Messages" (
        "Id" text NOT NULL,
        "ConversationId" text NOT NULL,
        "SenderId" text NOT NULL,
        "Text" text NOT NULL,
        "IsMe" boolean NOT NULL,
        "IsRead" boolean NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Messages" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Messages_Conversations_ConversationId" FOREIGN KEY ("ConversationId") REFERENCES "Conversations" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Notifications" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "Title" text NOT NULL,
        "Body" text NOT NULL,
        "Payload" text,
        "IsRead" boolean NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Notifications" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Notifications_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Referrals" (
        "Id" text NOT NULL,
        "ReferrerId" text NOT NULL,
        "ReferredId" text NOT NULL,
        "Code" text NOT NULL,
        "Status" text NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Referrals" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Referrals_Users_ReferredId" FOREIGN KEY ("ReferredId") REFERENCES "Users" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_Referrals_Users_ReferrerId" FOREIGN KEY ("ReferrerId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Stores" (
        "Id" text NOT NULL,
        "OwnerId" text NOT NULL,
        "Name" text NOT NULL,
        "Slug" text NOT NULL,
        "Description" text,
        "Category" text NOT NULL,
        "Phone" text,
        "LogoUrl" text,
        "CoverUrl" text,
        "Rating" double precision NOT NULL,
        "RatingCount" integer NOT NULL,
        "Latitude" double precision,
        "Longitude" double precision,
        "IsActive" boolean NOT NULL,
        "IsFeatured" boolean NOT NULL,
        "VerificationStatus" text NOT NULL,
        "CommercialRegisterUrl" text,
        "NationalIdUrl" text,
        "Iban" text,
        "IbanHolderName" text,
        "SubmittedAt" timestamp with time zone,
        "VerifiedAt" timestamp with time zone,
        "VerifiedBy" text,
        "RejectionReason" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Stores" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Stores_Users_OwnerId" FOREIGN KEY ("OwnerId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "UserStyleDnas" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "Height" double precision,
        "Weight" double precision,
        "Age" integer,
        "Gender" text,
        "BodyShape" text,
        "StylePreferences" text,
        "FavoriteColors" text,
        "FavoriteBrands" text,
        "DnaVector" text,
        "UpdatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_UserStyleDnas" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_UserStyleDnas_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "LiveStreams" (
        "Id" text NOT NULL,
        "StoreId" text NOT NULL,
        "Title" text NOT NULL,
        "Description" text,
        "StreamKey" text,
        "PlaybackUrl" text,
        "Status" text NOT NULL,
        "ViewerCount" integer NOT NULL,
        "StartedAt" timestamp with time zone,
        "EndedAt" timestamp with time zone,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_LiveStreams" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_LiveStreams_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Orders" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "StoreId" text NOT NULL,
        "Total" double precision NOT NULL,
        "Status" text NOT NULL,
        "DeliveryAddress" text,
        "Notes" text,
        "PaymentMethod" text,
        "IsPaid" boolean NOT NULL,
        "StripePaymentIntentId" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        "UpdatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Orders" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Orders_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE RESTRICT,
        CONSTRAINT "FK_Orders_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE RESTRICT
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Products" (
        "Id" text NOT NULL,
        "StoreId" text NOT NULL,
        "Name" text NOT NULL,
        "Description" text,
        "Price" double precision NOT NULL,
        "DiscountPrice" double precision,
        "Category" text NOT NULL,
        "Subcategory" text,
        "ImageUrl" text,
        "Images" text,
        "Stock" integer NOT NULL,
        "Sizes" text,
        "Brand" text,
        "IsActive" boolean NOT NULL,
        "ViewsCount" integer NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Products" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Products_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Reels" (
        "Id" text NOT NULL,
        "StoreId" text NOT NULL,
        "VideoUrl" text NOT NULL,
        "Caption" text,
        "AssociatedProductIds" text,
        "LikesCount" integer NOT NULL,
        "ViewsCount" integer NOT NULL,
        "ThumbColor" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Reels" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Reels_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "StoreFollows" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "StoreId" text NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_StoreFollows" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_StoreFollows_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "AffiliateLinks" (
        "Id" text NOT NULL,
        "InfluencerId" text NOT NULL,
        "ProductId" text NOT NULL,
        "Code" text NOT NULL,
        "ClicksCount" integer NOT NULL,
        "SalesCount" integer NOT NULL,
        "RevenueGenerated" double precision NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_AffiliateLinks" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_AffiliateLinks_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_AffiliateLinks_Users_InfluencerId" FOREIGN KEY ("InfluencerId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "AnalyticsEvents" (
        "Id" text NOT NULL,
        "UserId" text,
        "StoreId" text,
        "ProductId" text,
        "EventType" text NOT NULL,
        "Payload" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_AnalyticsEvents" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_AnalyticsEvents_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id") ON DELETE SET NULL,
        CONSTRAINT "FK_AnalyticsEvents_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE SET NULL,
        CONSTRAINT "FK_AnalyticsEvents_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE SET NULL
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Auctions" (
        "Id" text NOT NULL,
        "LiveStreamId" text NOT NULL,
        "ProductId" text NOT NULL,
        "StartPrice" double precision NOT NULL,
        "CurrentHighestBid" double precision NOT NULL,
        "HighestBidderId" text,
        "Status" text NOT NULL,
        "EndsAt" timestamp with time zone NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Auctions" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Auctions_LiveStreams_LiveStreamId" FOREIGN KEY ("LiveStreamId") REFERENCES "LiveStreams" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_Auctions_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_Auctions_Users_HighestBidderId" FOREIGN KEY ("HighestBidderId") REFERENCES "Users" ("Id") ON DELETE SET NULL
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "CartItems" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "ProductId" text NOT NULL,
        "Quantity" integer NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_CartItems" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_CartItems_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_CartItems_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "OrderItems" (
        "Id" text NOT NULL,
        "OrderId" text NOT NULL,
        "ProductId" text NOT NULL,
        "Quantity" integer NOT NULL,
        "Price" double precision NOT NULL,
        "SelectedSize" text,
        "SelectedColor" text,
        CONSTRAINT "PK_OrderItems" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_OrderItems_Orders_OrderId" FOREIGN KEY ("OrderId") REFERENCES "Orders" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_OrderItems_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id") ON DELETE RESTRICT
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "Reviews" (
        "Id" text NOT NULL,
        "UserId" text NOT NULL,
        "StoreId" text NOT NULL,
        "ProductId" text,
        "Rating" double precision NOT NULL,
        "Comment" text NOT NULL,
        "VideoUrl" text,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_Reviews" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_Reviews_Products_ProductId" FOREIGN KEY ("ProductId") REFERENCES "Products" ("Id"),
        CONSTRAINT "FK_Reviews_Stores_StoreId" FOREIGN KEY ("StoreId") REFERENCES "Stores" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_Reviews_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "ReelLikes" (
        "Id" text NOT NULL,
        "ReelId" text NOT NULL,
        "UserId" text NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_ReelLikes" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_ReelLikes_Reels_ReelId" FOREIGN KEY ("ReelId") REFERENCES "Reels" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE TABLE "AuctionBids" (
        "Id" text NOT NULL,
        "AuctionId" text NOT NULL,
        "UserId" text NOT NULL,
        "Amount" double precision NOT NULL,
        "CreatedAt" timestamp with time zone NOT NULL,
        CONSTRAINT "PK_AuctionBids" PRIMARY KEY ("Id"),
        CONSTRAINT "FK_AuctionBids_Auctions_AuctionId" FOREIGN KEY ("AuctionId") REFERENCES "Auctions" ("Id") ON DELETE CASCADE,
        CONSTRAINT "FK_AuctionBids_Users_UserId" FOREIGN KEY ("UserId") REFERENCES "Users" ("Id") ON DELETE CASCADE
    );
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_AffiliateLinks_Code" ON "AffiliateLinks" ("Code");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AffiliateLinks_InfluencerId" ON "AffiliateLinks" ("InfluencerId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AffiliateLinks_ProductId" ON "AffiliateLinks" ("ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AnalyticsEvents_EventType" ON "AnalyticsEvents" ("EventType");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AnalyticsEvents_ProductId" ON "AnalyticsEvents" ("ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AnalyticsEvents_StoreId" ON "AnalyticsEvents" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AnalyticsEvents_UserId" ON "AnalyticsEvents" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AuctionBids_AuctionId" ON "AuctionBids" ("AuctionId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_AuctionBids_UserId" ON "AuctionBids" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Auctions_HighestBidderId" ON "Auctions" ("HighestBidderId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Auctions_LiveStreamId" ON "Auctions" ("LiveStreamId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Auctions_ProductId" ON "Auctions" ("ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_CartItems_ProductId" ON "CartItems" ("ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_CartItems_UserId_ProductId" ON "CartItems" ("UserId", "ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Conversations_UserId_StoreId" ON "Conversations" ("UserId", "StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Coupons_Code" ON "Coupons" ("Code");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_LiveStreams_Status" ON "LiveStreams" ("Status");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_LiveStreams_StoreId" ON "LiveStreams" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Messages_ConversationId" ON "Messages" ("ConversationId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Messages_ConversationId_CreatedAt" ON "Messages" ("ConversationId", "CreatedAt");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Notifications_UserId" ON "Notifications" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_OrderItems_OrderId" ON "OrderItems" ("OrderId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_OrderItems_ProductId" ON "OrderItems" ("ProductId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Orders_StoreId_CreatedAt" ON "Orders" ("StoreId", "CreatedAt");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Orders_UserId" ON "Orders" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Orders_UserId_CreatedAt" ON "Orders" ("UserId", "CreatedAt");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Products_Category" ON "Products" ("Category");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Products_StoreId" ON "Products" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Products_StoreId_Category_IsActive" ON "Products" ("StoreId", "Category", "IsActive");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_ReelLikes_ReelId" ON "ReelLikes" ("ReelId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Reels_StoreId" ON "Reels" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Reels_StoreId_CreatedAt" ON "Reels" ("StoreId", "CreatedAt");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Referrals_ReferredId" ON "Referrals" ("ReferredId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Referrals_ReferrerId" ON "Referrals" ("ReferrerId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Reviews_ProductId_CreatedAt" ON "Reviews" ("ProductId", "CreatedAt");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Reviews_StoreId" ON "Reviews" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Reviews_UserId" ON "Reviews" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_StoreFollows_StoreId" ON "StoreFollows" ("StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_StoreFollows_UserId_StoreId" ON "StoreFollows" ("UserId", "StoreId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE INDEX "IX_Stores_Category" ON "Stores" ("Category");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Stores_OwnerId" ON "Stores" ("OwnerId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Stores_Slug" ON "Stores" ("Slug");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Users_Email" ON "Users" ("Email");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_Users_Phone" ON "Users" ("Phone");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    CREATE UNIQUE INDEX "IX_UserStyleDnas_UserId" ON "UserStyleDnas" ("UserId");
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20260711171408_InitialBaseline') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20260711171408_InitialBaseline', '8.0.4');
    END IF;
END $EF$;
COMMIT;

