using System;

namespace Shoofha.WebApi.Filters
{
    /// <summary>
    /// Marks an action as covered by request-level idempotency.
    ///
    /// WHY THIS IS A PLAIN MARKER AND NOT A FILTER. It used to be a
    /// <c>TypeFilterAttribute</c> that instantiated an <c>IAsyncActionFilter</c>.
    /// An action filter runs AFTER MVC model binding, and model binding has
    /// already read the request body to completion by then. Calling
    /// <c>EnableBuffering()</c> at that point is too late: buffering only captures
    /// what is read AFTER it is enabled, so the body the filter hashed was empty
    /// on a real HTTP request. Unit tests built on <c>DefaultHttpContext</c> never
    /// caught it, because nothing had consumed the stream in those tests.
    ///
    /// The work now happens in
    /// <see cref="Shoofha.WebApi.Middleware.IdempotencyMiddleware"/>, which runs
    /// before the endpoint delegate — and therefore before model binding. Middleware
    /// cannot read MVC filter attributes, but it CAN read endpoint metadata, and
    /// MVC copies every attribute on the action and its controller into
    /// <c>Endpoint.Metadata</c>. So this type exists purely to be found there.
    /// </summary>
    [AttributeUsage(AttributeTargets.Method | AttributeTargets.Class, AllowMultiple = false)]
    public sealed class IdempotentAttribute : Attribute
    {
    }
}
