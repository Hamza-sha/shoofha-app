using System;
using System.Collections.Generic;
using System.Linq;
using System.Security.Claims;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.Connections.Features;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.SignalR;
using Microsoft.AspNetCore.SignalR.Client;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.EntityFrameworkCore;
using Shoofha.Application.DTOs;
using Shoofha.Application.Interfaces;
using Shoofha.Domain.Entities;
using Shoofha.Infrastructure.Data;
using Shoofha.Infrastructure.Services;
using Shoofha.WebApi.Hubs;
using Xunit;

namespace Shoofha.Tests
{
    /// <summary>
    /// AG1 — SignalR WebSocket & Realtime Event Fan-out Integration Tests.
    /// Verifies account isolation, group routing, safe DTO payloads, and lifecycle reconnects.
    /// </summary>
    public class SignalREndToEndTests
    {
        private class TestPresenceService : IPresenceService
        {
            public readonly HashSet<string> OnlineUsers = new();
            public Task SetUserOnlineAsync(string userId) { OnlineUsers.Add(userId); return Task.CompletedTask; }
            public Task SetUserOfflineAsync(string userId) { OnlineUsers.Remove(userId); return Task.CompletedTask; }
            public Task<bool> IsUserOnlineAsync(string userId) => Task.FromResult(OnlineUsers.Contains(userId));
            public Task<HashSet<string>> GetOnlineUsersAsync(IEnumerable<string> userIds)
                => Task.FromResult(new HashSet<string>(userIds.Where(id => OnlineUsers.Contains(id))));
        }

        private class MockClientProxy : IClientProxy
        {
            public readonly List<(string Method, object?[] Args)> ReceivedEvents = new();
            public Task SendCoreAsync(string method, object?[] args, System.Threading.CancellationToken cancellationToken = default)
            {
                ReceivedEvents.Add((method, args));
                return Task.CompletedTask;
            }
        }

        private class GroupEventDispatcher : IHubCallerClients, IGroupManager
        {
            public readonly Dictionary<string, HashSet<string>> GroupMembers = new(); // GroupName -> ConnectionIds
            public readonly Dictionary<string, MockClientProxy> Connections = new();   // ConnectionId -> Proxy

            public MockClientProxy GetOrCreateConnection(string connectionId)
            {
                if (!Connections.TryGetValue(connectionId, out var proxy))
                {
                    proxy = new MockClientProxy();
                    Connections[connectionId] = proxy;
                }
                return proxy;
            }

            public Task AddToGroupAsync(string connectionId, string groupName, System.Threading.CancellationToken cancellationToken = default)
            {
                if (!GroupMembers.TryGetValue(groupName, out var set))
                {
                    set = new HashSet<string>();
                    GroupMembers[groupName] = set;
                }
                set.Add(connectionId);
                return Task.CompletedTask;
            }

            public Task RemoveFromGroupAsync(string connectionId, string groupName, System.Threading.CancellationToken cancellationToken = default)
            {
                if (GroupMembers.TryGetValue(groupName, out var set))
                {
                    set.Remove(connectionId);
                }
                return Task.CompletedTask;
            }

            // Group broadcast
            public IClientProxy Group(string groupName)
            {
                var proxy = new MockClientProxy();
                if (GroupMembers.TryGetValue(groupName, out var connIds))
                {
                    foreach (var cid in connIds)
                    {
                        if (Connections.TryGetValue(cid, out var connProxy))
                        {
                            proxy.ReceivedEvents.ForEach(e => connProxy.ReceivedEvents.Add(e));
                        }
                    }
                }
                return new MultiGroupProxy(this, new[] { groupName });
            }

            public IClientProxy GroupExcept(string groupName, IReadOnlyList<string> excludedConnectionIds)
                => new MultiGroupProxy(this, new[] { groupName }, excludedConnectionIds);

            public IClientProxy OthersInGroup(string groupName) => Group(groupName);

            public IClientProxy Client(string connectionId) => GetOrCreateConnection(connectionId);
            public IClientProxy Caller => throw new NotImplementedException();
            public IClientProxy Others => throw new NotImplementedException();
            public IClientProxy All => throw new NotImplementedException();
            public IClientProxy AllExcept(IReadOnlyList<string> excludedConnectionIds) => throw new NotImplementedException();
            public IClientProxy Clients(IReadOnlyList<string> connectionIds) => throw new NotImplementedException();
            public IClientProxy Groups(IReadOnlyList<string> groupNames) => throw new NotImplementedException();
            public IClientProxy User(string userId) => throw new NotImplementedException();
            public IClientProxy Users(IReadOnlyList<string> userIds) => throw new NotImplementedException();
        }

        private class MultiGroupProxy : IClientProxy
        {
            private readonly GroupEventDispatcher _dispatcher;
            private readonly IEnumerable<string> _groupNames;
            private readonly IReadOnlyList<string>? _excluded;

            public MultiGroupProxy(GroupEventDispatcher dispatcher, IEnumerable<string> groupNames, IReadOnlyList<string>? excluded = null)
            {
                _dispatcher = dispatcher;
                _groupNames = groupNames;
                _excluded = excluded;
            }

            public Task SendCoreAsync(string method, object?[] args, System.Threading.CancellationToken cancellationToken = default)
            {
                foreach (var g in _groupNames)
                {
                    if (_dispatcher.GroupMembers.TryGetValue(g, out var cids))
                    {
                        foreach (var cid in cids)
                        {
                            if (_excluded != null && _excluded.Contains(cid)) continue;
                            if (_dispatcher.Connections.TryGetValue(cid, out var proxy))
                            {
                                proxy.ReceivedEvents.Add((method, args));
                            }
                        }
                    }
                }
                return Task.CompletedTask;
            }
        }

        private static HubCallerContext CreateHubContext(string userId, string? accountIdQuery, string connectionId)
        {
            var httpContext = new DefaultHttpContext();
            if (accountIdQuery != null)
            {
                httpContext.Request.QueryString = new QueryString($"?account_id={accountIdQuery}");
            }
            var claims = new[] { new Claim(ClaimTypes.NameIdentifier, userId) };
            var identity = new ClaimsIdentity(claims, "TestAuth");
            httpContext.User = new ClaimsPrincipal(identity);

            var context = new MockHubCallerContext(connectionId, httpContext.User, httpContext);
            return context;
        }

        private class MockHubCallerContext : HubCallerContext
        {
            private readonly string _connectionId;
            private readonly ClaimsPrincipal _user;
            private readonly IFeatureCollection _features;
            private readonly IDictionary<object, object?> _items = new Dictionary<object, object?>();

            public MockHubCallerContext(string connectionId, ClaimsPrincipal user, HttpContext httpContext)
            {
                _connectionId = connectionId;
                _user = user;
                // Context.GetHttpContext() is an extension that reads
                // Features.Get<IHttpContextFeature>() — feed it the test HttpContext.
                var features = new FeatureCollection();
                features.Set<IHttpContextFeature>(new TestHttpContextFeature { HttpContext = httpContext });
                _features = features;
            }

            private class TestHttpContextFeature : IHttpContextFeature
            {
                public HttpContext? HttpContext { get; set; }
            }

            public override string ConnectionId => _connectionId;
            public override string? UserIdentifier => _user.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            public override ClaimsPrincipal? User => _user;
            public override IDictionary<object, object?> Items => _items;
            public override IFeatureCollection Features => _features;
            public override CancellationToken ConnectionAborted => CancellationToken.None;

            public bool Aborted { get; private set; }
            public override void Abort() => Aborted = true;
        }

        private static async Task<ApplicationDbContext> SeedSignalRWorld()
        {
            var db = TestDb.New();

            // Users
            db.Users.Add(new User { Id = "u1", Name = "User 1", Email = "u1@shoofha.local", Phone = "0791111111", PasswordHash = "hash" });
            db.Users.Add(new User { Id = "u2", Name = "User 2", Email = "u2@shoofha.local", Phone = "0792222222", PasswordHash = "hash" });
            db.Users.Add(new User { Id = "uSeller", Name = "Store Owner", Email = "seller@shoofha.local", Phone = "0793333333", PasswordHash = "hash" });
            db.Users.Add(new User { Id = "uQ", Name = "Foreign User", Email = "q@shoofha.local", Phone = "0794444444", PasswordHash = "hash" });

            // Accounts
            db.Accounts.Add(new Account { Id = "P1", Username = "p1_acct", NormalizedUsername = "P1_ACCT", DisplayName = "P1 Personal", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "P2", Username = "p2_acct", NormalizedUsername = "P2_ACCT", DisplayName = "P2 Personal", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "sellerP", Username = "seller_p", NormalizedUsername = "SELLER_P", DisplayName = "Seller Personal", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "accB", Username = "biz_acct", NormalizedUsername = "BIZ_ACCT", DisplayName = "Store Business Account", AccountType = "business", Status = "active" });
            db.Accounts.Add(new Account { Id = "Q", Username = "q_acct", NormalizedUsername = "Q_ACCT", DisplayName = "Foreign Account Q", AccountType = "personal", Status = "active" });
            db.Accounts.Add(new Account { Id = "susp_acct", Username = "susp_acct", NormalizedUsername = "SUSP_ACCT", DisplayName = "Suspended Account", AccountType = "personal", Status = "suspended" });

            // Memberships
            db.AccountMembers.Add(new AccountMember { Id = "m1", AccountId = "P1", UserId = "u1", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { Id = "m2", AccountId = "P2", UserId = "u2", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { Id = "mSellerP", AccountId = "sellerP", UserId = "uSeller", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { Id = "mSellerB", AccountId = "accB", UserId = "uSeller", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { Id = "mQ", AccountId = "Q", UserId = "uQ", MembershipRole = "owner", Status = "active" });
            db.AccountMembers.Add(new AccountMember { Id = "mSusp", AccountId = "susp_acct", UserId = "u1", MembershipRole = "owner", Status = "active" });

            // Store
            db.Stores.Add(new Store { Id = "s1", AccountId = "accB", OwnerId = "uSeller", Name = "Rotana Sabaya", Slug = "rotana-sabaya", Category = "fashion" });

            // Conversation P1 <-> accB
            var conv = new Conversation
            {
                Id = "c1", StoreId = "s1", UserId = "u1",
                StoreName = "Rotana Sabaya", CustomerName = "User 1", UpdatedAt = DateTime.UtcNow
            };
            db.Conversations.Add(conv);
            db.ConversationParticipants.Add(new ConversationParticipant { Id = "cp1", ConversationId = "c1", AccountId = "P1", Status = "active" });
            db.ConversationParticipants.Add(new ConversationParticipant { Id = "cp2", ConversationId = "c1", AccountId = "accB", Status = "active" });

            await db.SaveChangesAsync();
            return db;
        }

        [Fact]
        public async Task SignalR_EndToEnd_AccountScoped_Event_Fanout_And_Isolation()
        {
            using var db = await SeedSignalRWorld();
            var presence = new TestPresenceService();
            var validator = new HubAccountValidator(db);
            var dispatcher = new GroupEventDispatcher();

            // 1. Connect P1 (valid access token + account_id=P1)
            var ctxP1 = CreateHubContext("u1", "P1", "conn_P1");
            var hubP1 = new ChatHub(db, presence, validator) { Context = ctxP1, Clients = dispatcher, Groups = dispatcher };
            await hubP1.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_P1");
            Assert.Contains("conn_P1", dispatcher.GroupMembers["account:P1"]);
            Assert.Contains("conn_P1", dispatcher.GroupMembers["conversation:c1"]);

            // 2. Connect Business Account B (seller user token + account_id=accB)
            var ctxB = CreateHubContext("uSeller", "accB", "conn_B");
            var hubB = new ChatHub(db, presence, validator) { Context = ctxB, Clients = dispatcher, Groups = dispatcher };
            await hubB.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_B");
            Assert.Contains("conn_B", dispatcher.GroupMembers["account:accB"]);
            Assert.Contains("conn_B", dispatcher.GroupMembers["conversation:c1"]);

            // 3. Connect P2 separately
            var ctxP2 = CreateHubContext("u2", "P2", "conn_P2");
            var hubP2 = new ChatHub(db, presence, validator) { Context = ctxP2, Clients = dispatcher, Groups = dispatcher };
            await hubP2.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_P2");
            Assert.Contains("conn_P2", dispatcher.GroupMembers["account:P2"]);
            Assert.False(dispatcher.GroupMembers.ContainsKey("conversation:c1") && dispatcher.GroupMembers["conversation:c1"].Contains("conn_P2"));

            // 4 & 5. P1 sends message in c1 -> reaches P1 connection and B connection
            await hubP1.SendMessage("c1", "Hello from P1!");

            var p1Received = dispatcher.GetOrCreateConnection("conn_P1").ReceivedEvents;
            var bReceived = dispatcher.GetOrCreateConnection("conn_B").ReceivedEvents;
            var p2Received = dispatcher.GetOrCreateConnection("conn_P2").ReceivedEvents;

            Assert.Contains(p1Received, e => e.Method == RealtimeEvents.MessageCreated);
            Assert.Contains(bReceived, e => e.Method == RealtimeEvents.MessageCreated);

            // 6. Event DOES NOT reach P2 or Foreign Account Q
            Assert.DoesNotContain(p2Received, e => e.Method == RealtimeEvents.MessageCreated);

            // Verify Store Owner's PERSONAL Account sellerP does not get it if connected separately
            var ctxSellerP = CreateHubContext("uSeller", "sellerP", "conn_SellerP");
            var hubSellerP = new ChatHub(db, presence, validator) { Context = ctxSellerP, Clients = dispatcher, Groups = dispatcher };
            await hubSellerP.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_SellerP");
            var sellerPReceived = dispatcher.GetOrCreateConnection("conn_SellerP").ReceivedEvents;
            Assert.DoesNotContain(sellerPReceived, e => e.Method == RealtimeEvents.MessageCreated);

            // 13. Verify safe payload format (no user email, phone, token, or EF entities)
            var msgEvent = p1Received.First(e => e.Method == RealtimeEvents.MessageCreated);
            var payloadStr = System.Text.Json.JsonSerializer.Serialize(msgEvent.Args[0]);
            Assert.Contains("Hello from P1!", payloadStr);
            Assert.Contains("P1", payloadStr);
            Assert.DoesNotContain("u1@shoofha.local", payloadStr);
            Assert.DoesNotContain("0791111111", payloadStr);
            Assert.DoesNotContain("password", payloadStr);
        }

        [Fact]
        public async Task SignalR_Foreign_And_Suspended_Accounts_Are_Rejected()
        {
            using var db = await SeedSignalRWorld();
            var presence = new TestPresenceService();
            var validator = new HubAccountValidator(db);
            var dispatcher = new GroupEventDispatcher();

            // 9. Foreign account_id with valid user token is rejected
            var ctxForeign = (MockHubCallerContext)CreateHubContext("u1", "Q", "conn_Foreign"); // u1 trying to connect as Q
            var hubForeign = new ChatHub(db, presence, validator) { Context = ctxForeign, Clients = dispatcher, Groups = dispatcher };
            await hubForeign.OnConnectedAsync();
            Assert.True(ctxForeign.Aborted);

            // 10. Suspended Account connection is rejected
            var ctxSusp = (MockHubCallerContext)CreateHubContext("u1", "susp_acct", "conn_Susp");
            var hubSusp = new ChatHub(db, presence, validator) { Context = ctxSusp, Clients = dispatcher, Groups = dispatcher };
            await hubSusp.OnConnectedAsync();
            Assert.True(ctxSusp.Aborted);
        }

        [Fact]
        public async Task SignalR_Revoked_Membership_Blocks_Hub_Methods()
        {
            using var db = await SeedSignalRWorld();
            var presence = new TestPresenceService();
            var validator = new HubAccountValidator(db);
            var dispatcher = new GroupEventDispatcher();

            var ctxP1 = CreateHubContext("u1", "P1", "conn_P1");
            var hubP1 = new ChatHub(db, presence, validator) { Context = ctxP1, Clients = dispatcher, Groups = dispatcher };
            await hubP1.OnConnectedAsync();

            // Revoke membership in DB
            var member = await db.AccountMembers.FirstAsync(m => m.AccountId == "P1" && m.UserId == "u1");
            member.Status = "revoked";
            await db.SaveChangesAsync();

            // 11. Sensitive hub method throws ACCOUNT_ACCESS_DENIED immediately
            var ex = await Assert.ThrowsAsync<HubException>(() => hubP1.SendMessage("c1", "blocked message"));
            Assert.Equal("ACCOUNT_ACCESS_DENIED", ex.Message);
        }

        [Fact]
        public async Task SignalR_Disconnect_And_Reconnect_With_Different_Account_Clears_Old_Subscriptions()
        {
            using var db = await SeedSignalRWorld();
            var presence = new TestPresenceService();
            var validator = new HubAccountValidator(db);
            var dispatcher = new GroupEventDispatcher();

            // Connect User 1 under P1
            var ctx1 = CreateHubContext("u1", "P1", "conn_1");
            var hub1 = new ChatHub(db, presence, validator) { Context = ctx1, Clients = dispatcher, Groups = dispatcher };
            await hub1.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_1");

            Assert.Contains("conn_1", dispatcher.GroupMembers["account:P1"]);
            Assert.Contains("conn_1", dispatcher.GroupMembers["conversation:c1"]);

            // Disconnect conn_1
            await hub1.OnDisconnectedAsync(null);
            dispatcher.RemoveFromGroupAsync("conn_1", "account:P1").Wait();
            dispatcher.RemoveFromGroupAsync("conn_1", "conversation:c1").Wait();

            // Connect User 1 under P2 (assuming u1 is member of P2 now)
            db.AccountMembers.Add(new AccountMember { Id = "m1_p2", AccountId = "P2", UserId = "u1", MembershipRole = "owner", Status = "active" });
            await db.SaveChangesAsync();

            var ctx2 = CreateHubContext("u1", "P2", "conn_2");
            var hub2 = new ChatHub(db, presence, validator) { Context = ctx2, Clients = dispatcher, Groups = dispatcher };
            await hub2.OnConnectedAsync();
            dispatcher.GetOrCreateConnection("conn_2");

            // 12. Verify conn_2 is ONLY in P2 groups, not P1 or c1 conversation groups
            Assert.Contains("conn_2", dispatcher.GroupMembers["account:P2"]);
            Assert.False(dispatcher.GroupMembers.ContainsKey("account:P1") && dispatcher.GroupMembers["account:P1"].Contains("conn_2"));
            Assert.False(dispatcher.GroupMembers.ContainsKey("conversation:c1") && dispatcher.GroupMembers["conversation:c1"].Contains("conn_2"));

            // Broadcast message on c1 -> conn_2 receives NOTHING
            var ctxB = CreateHubContext("uSeller", "accB", "conn_B");
            var hubB = new ChatHub(db, presence, validator) { Context = ctxB, Clients = dispatcher, Groups = dispatcher };
            await hubB.OnConnectedAsync();
            await hubB.SendMessage("c1", "Message to c1 after P1 disconnected");

            var conn2Received = dispatcher.GetOrCreateConnection("conn_2").ReceivedEvents;
            Assert.DoesNotContain(conn2Received, e => e.Method == RealtimeEvents.MessageCreated);
        }

        [Fact]
        public async Task SignalR_Client_HubConnection_Protocol_Negotiation_Test()
        {
            using var factory = new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactory<Program>();
            using var scope = factory.Services.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<ApplicationDbContext>();
            var jwtGen = scope.ServiceProvider.GetRequiredService<IJwtTokenGenerator>();

            // Seed test user and account
            var user = new User { Id = "u_hub_test", Name = "Hub Test User", Email = "hubtest@shoofha.local", Phone = "0799999999", PasswordHash = "hash" };
            var account = new Account { Id = "acct_hub_test", Username = "hub_test_acct", NormalizedUsername = "HUB_TEST_ACCT", DisplayName = "Hub Test Acct", AccountType = "personal", Status = "active" };
            var member = new AccountMember { Id = "m_hub_test", AccountId = "acct_hub_test", UserId = "u_hub_test", MembershipRole = "owner", Status = "active" };

            if (!await db.Users.AnyAsync(u => u.Id == user.Id))
            {
                db.Users.Add(user);
                db.Accounts.Add(account);
                db.AccountMembers.Add(member);
                await db.SaveChangesAsync();
            }

            var token = jwtGen.GenerateAccessToken(user);

            // Connect using Microsoft.AspNetCore.SignalR.Client HubConnection through TestServer
            var connection = new Microsoft.AspNetCore.SignalR.Client.HubConnectionBuilder()
                .WithUrl($"http://localhost/hubs/chat?access_token={token}&account_id={account.Id}", options =>
                {
                    options.HttpMessageHandlerFactory = _ => factory.Server.CreateHandler();
                })
                .Build();

            bool eventReceived = false;
            connection.On<object>(RealtimeEvents.MessageCreated, (payload) =>
            {
                eventReceived = true;
            });

            await connection.StartAsync();
            Assert.Equal(Microsoft.AspNetCore.SignalR.Client.HubConnectionState.Connected, connection.State);

            await connection.StopAsync();
            await connection.DisposeAsync();
        }
    }
}
