using System;
using System.Collections.Generic;
using System.Text;

namespace Shoofha.Infrastructure.Services
{
    public enum UploadKind
    {
        Image,
        Video
    }

    /// <summary>What the bytes actually are, as determined by file signature.
    /// The extension here is server-derived and is the ONLY extension ever used
    /// to build an object key — the client's filename is never trusted.</summary>
    public sealed record DetectedMedia(string ContentType, string Extension, UploadKind Kind);

    public sealed record InspectionResult(
        bool Ok,
        string? Code,
        string? Message,
        DetectedMedia? Media)
    {
        public static InspectionResult Pass(DetectedMedia media) =>
            new(true, null, null, media);

        public static InspectionResult Fail(string code, string message) =>
            new(false, code, message, null);
    }

    /// <summary>
    /// Determines media type from the leading bytes of an upload.
    ///
    /// WHY SIGNATURE SNIFFING AND NOT THE DECLARED CONTENT TYPE:
    /// both `Content-Type` on the multipart part and the filename extension are
    /// attacker-controlled. The Python implementation this replaces derived the
    /// stored extension from `file.content_type` via `mimetypes.guess_extension`,
    /// so a caller could send HTML/SVG bytes labelled `image/png` and have them
    /// stored with a `.png` extension. When such an object is served from a
    /// trusted bucket domain, a browser that sniffs it renders attacker markup on
    /// the project's own origin. Deciding from the bytes closes that path.
    ///
    /// The allowlist is deliberately narrow and positive: anything not explicitly
    /// recognised is rejected. There is no "unknown → default to jpg" branch,
    /// which is how the previous implementation admitted arbitrary content.
    /// </summary>
    public static class UploadContentInspector
    {
        /// <summary>Bytes needed to identify every supported format. ISO-BMFF
        /// (mp4/mov) needs 12: 4 size + "ftyp" + 4 brand.</summary>
        public const int HeaderBytes = 32;

        public const long MaxImageBytes = 8L * 1024 * 1024;   // 8 MB
        public const long MaxVideoBytes = 50L * 1024 * 1024;  // 50 MB — matches the previous Python cap

        /// <summary>Allowed image content types. `image/svg+xml` is absent by
        /// design: SVG is an active document (it can carry &lt;script&gt; and
        /// event handlers), so it must never be accepted as an "image".
        /// `image/gif` is also absent — the supported set is jpeg/png/webp.</summary>
        public static readonly IReadOnlySet<string> AllowedImageTypes =
            new HashSet<string>(StringComparer.Ordinal) { "image/jpeg", "image/png", "image/webp" };

        public static readonly IReadOnlySet<string> AllowedVideoTypes =
            new HashSet<string>(StringComparer.Ordinal) { "video/mp4", "video/quicktime", "video/webm" };

        /// <summary>ISO base-media brands we accept. `qt  ` is QuickTime (.mov);
        /// the rest are mp4 flavours produced by phone cameras.</summary>
        private static readonly IReadOnlySet<string> Mp4Brands =
            new HashSet<string>(StringComparer.Ordinal)
            {
                "isom", "iso2", "iso4", "iso5", "iso6", "mp41", "mp42",
                "avc1", "mmp4", "M4V ", "M4A ", "dash", "3gp4", "3gp5"
            };

        private const string QuickTimeBrand = "qt  ";

        /// <summary>
        /// Identifies the media type of <paramref name="header"/>, or returns a
        /// failure with a user-presentable Arabic message.
        /// </summary>
        /// <param name="expected">Restricts the result to one kind. An image
        /// endpoint must not accept a video and vice versa, otherwise a caller
        /// could push a 50 MB video through the image size limit path.</param>
        public static InspectionResult Inspect(ReadOnlySpan<byte> header, UploadKind expected)
        {
            if (header.Length < 12)
                return InspectionResult.Fail("UPLOAD_EMPTY_OR_TRUNCATED",
                    "الملف غير صالح أو فارغ");

            // ── Explicit hostile-format rejections, checked FIRST ──────────
            // These produce a specific message instead of a generic
            // "unsupported", so a merchant who exports an SVG logo learns why.
            if (LooksLikeXmlOrSvg(header))
                return InspectionResult.Fail("UPLOAD_SVG_REJECTED",
                    "صيغة SVG غير مدعومة. يرجى استخدام صورة JPEG أو PNG أو WEBP");

            if (LooksLikeScriptOrExecutable(header))
                return InspectionResult.Fail("UPLOAD_TYPE_NOT_ALLOWED",
                    "نوع الملف غير مسموح");

            var detected = DetectFormat(header);

            if (detected == null)
                return InspectionResult.Fail("UPLOAD_TYPE_NOT_ALLOWED",
                    "نوع الملف غير مسموح. الصور: JPEG أو PNG أو WEBP، الفيديو: MP4 أو MOV أو WEBM");

            if (detected.Kind != expected)
            {
                return expected == UploadKind.Image
                    ? InspectionResult.Fail("UPLOAD_EXPECTED_IMAGE", "يجب اختيار صورة، لا فيديو")
                    : InspectionResult.Fail("UPLOAD_EXPECTED_VIDEO", "يجب اختيار فيديو، لا صورة");
            }

            return InspectionResult.Pass(detected);
        }

        public static long MaxBytesFor(UploadKind kind) =>
            kind == UploadKind.Image ? MaxImageBytes : MaxVideoBytes;

        /// <summary>Arabic size-limit message. Kept here so the number in the
        /// message and the number enforced can never drift apart.</summary>
        public static string TooLargeMessage(UploadKind kind)
        {
            var mb = MaxBytesFor(kind) / (1024 * 1024);
            return kind == UploadKind.Image
                ? $"حجم الصورة أكبر من {mb} ميجابايت"
                : $"حجم الفيديو أكبر من {mb} ميجابايت";
        }

        private static DetectedMedia? DetectFormat(ReadOnlySpan<byte> h)
        {
            // JPEG — FF D8 FF
            if (h.Length >= 3 && h[0] == 0xFF && h[1] == 0xD8 && h[2] == 0xFF)
                return new DetectedMedia("image/jpeg", "jpg", UploadKind.Image);

            // PNG — 89 50 4E 47 0D 0A 1A 0A
            if (h.Length >= 8 &&
                h[0] == 0x89 && h[1] == 0x50 && h[2] == 0x4E && h[3] == 0x47 &&
                h[4] == 0x0D && h[5] == 0x0A && h[6] == 0x1A && h[7] == 0x0A)
                return new DetectedMedia("image/png", "png", UploadKind.Image);

            // WEBP — "RIFF" .... "WEBP"
            if (h.Length >= 12 &&
                Ascii(h, 0, 4) == "RIFF" && Ascii(h, 8, 4) == "WEBP")
                return new DetectedMedia("image/webp", "webp", UploadKind.Image);

            // Matroska / WebM — EBML magic 1A 45 DF A3
            if (h.Length >= 4 &&
                h[0] == 0x1A && h[1] == 0x45 && h[2] == 0xDF && h[3] == 0xA3)
                return new DetectedMedia("video/webm", "webm", UploadKind.Video);

            // ISO base media (mp4 / mov) — "ftyp" at offset 4, brand at offset 8.
            if (h.Length >= 12 && Ascii(h, 4, 4) == "ftyp")
            {
                var brand = Ascii(h, 8, 4);
                if (brand == QuickTimeBrand)
                    return new DetectedMedia("video/quicktime", "mov", UploadKind.Video);
                if (Mp4Brands.Contains(brand))
                    return new DetectedMedia("video/mp4", "mp4", UploadKind.Video);

                // An ISO-BMFF container with a brand we do not recognise is
                // rejected rather than assumed to be mp4.
                return null;
            }

            return null;
        }

        /// <summary>
        /// Detects SVG and generic XML, including when preceded by a UTF-8 BOM,
        /// an XML declaration, a DOCTYPE, or leading whitespace/comments — the
        /// shapes a naive `startsWith("&lt;svg")` check misses.
        /// </summary>
        private static bool LooksLikeXmlOrSvg(ReadOnlySpan<byte> h)
        {
            // Skip a UTF-8 BOM at the BYTE level. Decoding as Latin1 turns the
            // three BOM bytes (EF BB BF) into three separate characters, so a
            // char-level `== '﻿'` test would never match here.
            if (h.Length >= 3 && h[0] == 0xEF && h[1] == 0xBB && h[2] == 0xBF)
                h = h.Slice(3);

            var text = LeadingText(h).TrimStart();

            if (text.StartsWith("<?xml", StringComparison.OrdinalIgnoreCase)) return true;
            if (text.StartsWith("<svg", StringComparison.OrdinalIgnoreCase)) return true;
            if (text.StartsWith("<!doctype", StringComparison.OrdinalIgnoreCase)) return true;
            if (text.StartsWith("<!--", StringComparison.Ordinal)) return true;
            if (text.StartsWith("<html", StringComparison.OrdinalIgnoreCase)) return true;

            return false;
        }

        private static bool LooksLikeScriptOrExecutable(ReadOnlySpan<byte> h)
        {
            // Windows PE ("MZ") and Linux ELF (0x7F "ELF").
            if (h.Length >= 2 && h[0] == 0x4D && h[1] == 0x5A) return true;
            if (h.Length >= 4 && h[0] == 0x7F && Ascii(h, 1, 3) == "ELF") return true;

            // Shebang scripts.
            if (h.Length >= 2 && h[0] == 0x23 && h[1] == 0x21) return true;

            // Java/Android/zip-family containers (also catches .jar/.apk).
            if (h.Length >= 4 && Ascii(h, 0, 2) == "PK" && (h[2] == 0x03 || h[2] == 0x05 || h[2] == 0x07))
                return true;

            var text = LeadingText(h).TrimStart();
            if (text.StartsWith("<script", StringComparison.OrdinalIgnoreCase)) return true;
            if (text.StartsWith("<?php", StringComparison.OrdinalIgnoreCase)) return true;

            return false;
        }

        private static string LeadingText(ReadOnlySpan<byte> h)
        {
            var take = Math.Min(h.Length, HeaderBytes);
            // Latin1 never throws on arbitrary bytes, unlike UTF8 with strict
            // decoding, so this is safe for binary input.
            return Encoding.Latin1.GetString(h.Slice(0, take));
        }

        private static string Ascii(ReadOnlySpan<byte> h, int offset, int length)
        {
            if (offset + length > h.Length) return string.Empty;
            return Encoding.ASCII.GetString(h.Slice(offset, length));
        }
    }
}
