using System;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.Extensions.DependencyInjection;
using Shoofha.Infrastructure.Services;

namespace Shoofha.WebApi.Filters
{
    /// <summary>
    /// Resolves + validates the active account before the action runs, populating the
    /// request-scoped IAccountContext. Short-circuits with the standardized account
    /// error envelope on any failure. Apply to account-scoped endpoints only — never
    /// to auth/public routes. Resolution logic lives in AccountContextResolver so it
    /// is not repeated per controller.
    /// </summary>
    [AttributeUsage(AttributeTargets.Class | AttributeTargets.Method)]
    public sealed class RequireAccountContextAttribute : Attribute, IAsyncActionFilter
    {
        public async Task OnActionExecutionAsync(ActionExecutingContext context, ActionExecutionDelegate next)
        {
            var resolver = context.HttpContext.RequestServices.GetRequiredService<AccountContextResolver>();
            var result = await resolver.ResolveAsync(context.HttpContext);

            if (!result.Ok)
            {
                context.Result = new ObjectResult(new
                {
                    code = result.Code,
                    message = result.Message,
                    detail = result.Message,
                    errors = new { }
                })
                { StatusCode = result.StatusCode };
                return;
            }

            await next();
        }
    }
}
