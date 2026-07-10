using System;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Produces URL-safe slugs. Latin text is lower-cased and dash-joined;
    /// Arabic (or any non-ASCII) input that would otherwise yield a slug with
    /// no ASCII alphanumerics falls back to a stable random "store-xxxxxxxx"
    /// so every store gets a usable, unique-able slug base.
    /// </summary>
    public static class SlugGenerator
    {
        public static string Generate(string? text)
        {
            text ??= "";
            var lowered = text.ToLowerInvariant().Trim();

            // Strip everything except word chars, whitespace and dashes.
            var cleaned = Regex.Replace(lowered, @"[^\w\s-]", "", RegexOptions.None);
            cleaned = Regex.Replace(cleaned, @"[\s_]+", "-");
            cleaned = Regex.Replace(cleaned, @"-+", "-").Trim('-');

            // If nothing ASCII-alphanumeric survived (e.g. a fully-Arabic name),
            // fall back so URLs and uniqueness checks stay predictable.
            if (!Regex.IsMatch(cleaned, "[a-z0-9]"))
            {
                return "store-" + Guid.NewGuid().ToString("N").Substring(0, 8);
            }

            return cleaned;
        }
    }
}
