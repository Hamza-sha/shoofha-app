namespace Shoofha.Application.DTOs
{
    /// <summary>
    /// Response for a successful upload.
    ///
    /// `Url` keeps the wire name `url`, which is what the existing Flutter client
    /// already reads (`lib/core/api/upload_api.dart` → `json['url']`), so the
    /// migration to this endpoint does not change the client's success contract.
    ///
    /// `ObjectKey` is returned so the client can later request a delete or a
    /// replace without having to parse the key back out of the URL.
    /// </summary>
    public class UploadResponseDto
    {
        public string Url { get; set; } = null!;
        public string ObjectKey { get; set; } = null!;

        /// <summary>The SERVER-DETECTED content type, not what the client claimed.</summary>
        public string ContentType { get; set; } = null!;

        public long Size { get; set; }
        public string Purpose { get; set; } = null!;
    }

    public class UploadDeleteRequestDto
    {
        public string ObjectKey { get; set; } = null!;
    }
}
