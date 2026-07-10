using System;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using StackExchange.Redis;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Hubs
{
    [Authorize]
    public class LiveShoppingHub : Hub
    {
        private readonly ApplicationDbContext _db;
        private readonly IDatabase _redis;

        public LiveShoppingHub(ApplicationDbContext db, IConnectionMultiplexer redisConnection)
        {
            _db = db;
            _redis = redisConnection.GetDatabase();
        }

        public async Task JoinStream(string streamId)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? Context.ConnectionId;
            var setKey = $"stream:viewers:{streamId}";

            await Groups.AddToGroupAsync(Context.ConnectionId, streamId);
            await _redis.SetAddAsync(setKey, userId);
            var viewerCount = await _redis.SetLengthAsync(setKey);

            // Notify everyone in the stream of new viewer count
            await Clients.Group(streamId).SendAsync("UpdateViewerCount", viewerCount);

            // Fetch and send currently pinned product if exists
            var pinnedProductId = await _redis.StringGetAsync($"stream:pinned:{streamId}");
            if (!pinnedProductId.IsNullOrEmpty)
            {
                await Clients.Caller.SendAsync("ProductPinned", new { productId = pinnedProductId.ToString() });
            }
        }

        public async Task LeaveStream(string streamId)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? Context.ConnectionId;
            var setKey = $"stream:viewers:{streamId}";

            await Groups.RemoveFromGroupAsync(Context.ConnectionId, streamId);
            await _redis.SetRemoveAsync(setKey, userId);
            var viewerCount = await _redis.SetLengthAsync(setKey);

            await Clients.Group(streamId).SendAsync("UpdateViewerCount", viewerCount);
        }

        public async Task SendComment(string streamId, string text)
        {
            var senderId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var senderName = Context.User?.FindFirst(ClaimTypes.Name)?.Value ?? "مشاهد";
            if (string.IsNullOrEmpty(senderId)) return;

            // Moderation check: Simple word filter
            var cleanText = ModerateText(text);

            await Clients.Group(streamId).SendAsync("ReceiveComment", new
            {
                senderId,
                senderName,
                text = cleanText,
                createdAt = DateTime.UtcNow
            });
        }

        public async Task PinProduct(string streamId, string productId)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var stream = await _db.LiveStreams.Include(s => s.Store).FirstOrDefaultAsync(s => s.Id == streamId);

            if (stream == null) return;
            if (stream.Store.OwnerId != userId && Context.User?.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return; // Unauthorized
            }

            // Save pinned product inside Redis (TTL 2 hours)
            await _redis.StringSetAsync($"stream:pinned:{streamId}", productId, TimeSpan.FromHours(2));

            await Clients.Group(streamId).SendAsync("ProductPinned", new { productId });
        }

        public async Task PlaceBid(string auctionId, double amount)
        {
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var userName = Context.User?.FindFirst(ClaimTypes.Name)?.Value ?? "مزايد";
            if (string.IsNullOrEmpty(userId)) return;

            // Redis Lock to prevent race conditions on concurrent bids
            var lockKey = $"lock:auction:{auctionId}";
            var token = Guid.NewGuid().ToString();

            if (await _redis.LockTakeAsync(lockKey, token, TimeSpan.FromSeconds(5)))
            {
                try
                {
                    var auction = await _db.Auctions.Include(a => a.Product).FirstOrDefaultAsync(a => a.Id == auctionId);
                    if (auction == null || auction.Status != "active" || DateTime.UtcNow > auction.EndsAt)
                    {
                        await Clients.Caller.SendAsync("BidRejected", new { detail = "المزاد منتهي أو غير فعال" });
                        return;
                    }

                    var minRequired = Math.Max(auction.StartPrice, auction.CurrentHighestBid + 1.0);
                    if (amount < minRequired)
                    {
                        await Clients.Caller.SendAsync("BidRejected", new { detail = $"يجب أن تكون المزايدة أعلى من {minRequired}" });
                        return;
                    }

                    // Save Bid
                    var bid = new AuctionBid
                    {
                        AuctionId = auctionId,
                        UserId = userId,
                        Amount = amount
                    };

                    auction.CurrentHighestBid = amount;
                    auction.HighestBidderId = userId;

                    _db.AuctionBids.Add(bid);
                    await _db.SaveChangesAsync();

                    // Broadcast new highest bid to the stream group
                    await Clients.Group(auction.LiveStreamId).SendAsync("BidPlaced", new
                    {
                        auctionId,
                        currentHighestBid = amount,
                        highestBidderName = userName
                    });
                }
                finally
                {
                    await _redis.LockReleaseAsync(lockKey, token);
                }
            }
            else
            {
                await Clients.Caller.SendAsync("BidRejected", new { detail = "سيرفر المزايدات مشغول، يرجى المحاولة بعد قليل" });
            }
        }

        private string ModerateText(string text)
        {
            var badWords = new[] { "شتيمة", "سيء", "مسيء" }; // Expandable list
            foreach (var word in badWords)
            {
                if (text.Contains(word, StringComparison.OrdinalIgnoreCase))
                {
                    text = text.Replace(word, "***", StringComparison.OrdinalIgnoreCase);
                }
            }
            return text;
        }

        public override async Task OnDisconnectedAsync(Exception? exception)
        {
            // Auto clean presence and stream viewers across sets
            var userId = Context.User?.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? Context.ConnectionId;
            // Scan for active streams the user might be viewing and remove them
            // In production, we keep a connection mapping or user set, but for simplicity we rely on LeaveStream call from client.
            await base.OnDisconnectedAsync(exception);
        }
    }
}
