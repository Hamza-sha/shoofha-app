using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;

namespace Shoofha.WebApi.Controllers
{
    [ApiController]
    [Route("api/v1/livestreams")]
    public class LiveStreamsController : ControllerBase
    {
        private readonly ApplicationDbContext _db;

        public LiveStreamsController(ApplicationDbContext db)
        {
            _db = db;
        }

        [HttpGet]
        public async Task<IActionResult> ListLiveStreams(
            [FromQuery] string status = "live", // scheduled, live, ended
            [FromQuery] int page = 1,
            [FromQuery] int perPage = 20)
        {
            var query = _db.LiveStreams
                .AsNoTracking()
                .Include(ls => ls.Store)
                .Where(ls => ls.Status == status);

            var total = await query.CountAsync();

            var streams = await query
                .OrderByDescending(ls => ls.CreatedAt)
                .Skip((page - 1) * perPage)
                .Take(perPage)
                .ToListAsync();

            var streamDtos = streams.Select(ls => new LiveStreamResponseDto
            {
                Id = ls.Id,
                StoreId = ls.StoreId,
                StoreName = ls.Store.Name,
                Title = ls.Title,
                Description = ls.Description,
                PlaybackUrl = ls.PlaybackUrl,
                Status = ls.Status,
                ViewerCount = ls.ViewerCount,
                StartedAt = ls.StartedAt,
                EndedAt = ls.EndedAt
            }).ToList();

            return Ok(new LiveStreamListResponseDto
            {
                Streams = streamDtos,
                Total = total,
                Page = page,
                PerPage = perPage
            });
        }

        [Authorize]
        [HttpPost]
        public async Task<IActionResult> CreateLiveStream([FromBody] LiveStreamCreateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var store = await _db.Stores.FirstOrDefaultAsync(s => s.OwnerId == userId);

            if (store == null)
            {
                return BadRequest(new { detail = "يجب أن تمتلك متجراً لتبدأ البث المباشر" });
            }

            // Simulate third-party Live Video SDK integration (Agora / Mux / Cloudflare Stream)
            var streamKey = $"live_key_{Guid.NewGuid().ToString().Substring(0, 10)}";
            var playbackUrl = $"https://stream.shoofha.com/live/{Guid.NewGuid().ToString().Substring(0, 8)}/index.m3u8";

            var stream = new LiveStream
            {
                StoreId = store.Id,
                Title = req.Title,
                Description = req.Description,
                StreamKey = streamKey,
                PlaybackUrl = playbackUrl,
                Status = "scheduled"
            };

            _db.LiveStreams.Add(stream);
            await _db.SaveChangesAsync();

            return StatusCode(201, new LiveStreamResponseDto
            {
                Id = stream.Id,
                StoreId = stream.StoreId,
                StoreName = store.Name,
                Title = stream.Title,
                Description = stream.Description,
                StreamKey = stream.StreamKey,
                PlaybackUrl = stream.PlaybackUrl,
                Status = stream.Status,
                ViewerCount = 0
            });
        }

        [Authorize]
        [HttpPost("{id}/start")]
        public async Task<IActionResult> StartStream(string id)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var stream = await _db.LiveStreams.Include(ls => ls.Store).FirstOrDefaultAsync(ls => ls.Id == id);

            if (stream == null)
            {
                return NotFound(new { detail = "البث غير موجود" });
            }

            if (stream.Store.OwnerId != userId && User.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return Forbid();
            }

            stream.Status = "live";
            stream.StartedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(new { status = "live", detail = "بدأ البث المباشر بنجاح" });
        }

        [Authorize]
        [HttpPost("{id}/end")]
        public async Task<IActionResult> EndStream(string id)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var stream = await _db.LiveStreams.Include(ls => ls.Store).FirstOrDefaultAsync(ls => ls.Id == id);

            if (stream == null)
            {
                return NotFound(new { detail = "البث غير موجود" });
            }

            if (stream.Store.OwnerId != userId && User.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return Forbid();
            }

            stream.Status = "ended";
            stream.EndedAt = DateTime.UtcNow;
            await _db.SaveChangesAsync();

            return Ok(new { status = "ended", detail = "تم إنهاء البث المباشر بنجاح" });
        }

        [Authorize]
        [HttpPost("{id}/auctions")]
        public async Task<IActionResult> CreateAuction(string id, [FromBody] AuctionCreateDto req)
        {
            var userId = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            var stream = await _db.LiveStreams.Include(ls => ls.Store).FirstOrDefaultAsync(ls => ls.Id == id);

            if (stream == null) return NotFound(new { detail = "البث غير موجود" });
            if (stream.Store.OwnerId != userId && User.FindFirst(ClaimTypes.Role)?.Value != "admin")
            {
                return Forbid();
            }

            var product = await _db.Products.FindAsync(req.ProductId);
            if (product == null)
            {
                return BadRequest(new { detail = "المنتج غير موجود" });
            }

            var auction = new Auction
            {
                LiveStreamId = id,
                ProductId = req.ProductId,
                StartPrice = req.StartPrice,
                CurrentHighestBid = req.StartPrice,
                Status = "active",
                EndsAt = DateTime.UtcNow.AddSeconds(req.DurationSeconds)
            };

            _db.Auctions.Add(auction);
            await _db.SaveChangesAsync();

            return StatusCode(201, new AuctionResponseDto
            {
                Id = auction.Id,
                LiveStreamId = auction.LiveStreamId,
                ProductId = auction.ProductId,
                ProductName = product.Name,
                ProductPrice = product.Price,
                StartPrice = auction.StartPrice,
                CurrentHighestBid = auction.CurrentHighestBid,
                Status = auction.Status,
                EndsAt = auction.EndsAt
            });
        }
    }
}
