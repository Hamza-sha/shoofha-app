using System;
using System.IO;
using System.Threading;
using System.Threading.Tasks;
using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    /// <summary>
    /// Cloudflare R2 (S3-compatible) storage. The S3 client is created lazily so
    /// that a controller which merely *injects* this service (e.g. StoresController)
    /// never fails to construct when R2 credentials are absent — previously the
    /// constructor threw "Value for ServiceURL is not a valid URL" and 500'd every
    /// StoresController request in local/dev environments. Uploads themselves fail
    /// loudly (StorageNotConfiguredException) when credentials are missing, so we
    /// never pretend an upload succeeded.
    /// </summary>
    public class CloudflareR2StorageService : IStorageService
    {
        private readonly string _accountId;
        private readonly string _accessKey;
        private readonly string _secretKey;
        private readonly string _bucketName;
        private readonly string _publicUrl;
        private readonly ILogger<CloudflareR2StorageService> _logger;
        private readonly Lazy<IAmazonS3> _s3Client;

        public CloudflareR2StorageService(IConfiguration config, ILogger<CloudflareR2StorageService> logger)
        {
            _accountId = config["CloudflareR2:AccountId"] ?? "";
            _accessKey = config["CloudflareR2:AccessKey"] ?? "";
            _secretKey = config["CloudflareR2:SecretKey"] ?? "";
            _bucketName = config["CloudflareR2:BucketName"] ?? "shoofha-bucket";
            _publicUrl = config["CloudflareR2:PublicUrl"] ?? "https://cdn.shoofha.com";
            _logger = logger;

            _s3Client = new Lazy<IAmazonS3>(() =>
            {
                if (!IsConfigured)
                    throw new StorageNotConfiguredException(
                        "Cloudflare R2 is not configured (missing AccountId/AccessKey/SecretKey).");

                var s3Config = new AmazonS3Config
                {
                    ServiceURL = $"https://{_accountId}.r2.cloudflarestorage.com",
                    ForcePathStyle = true
                };
                return new AmazonS3Client(_accessKey, _secretKey, s3Config);
            });
        }

        public bool IsConfigured =>
            !string.IsNullOrEmpty(_accountId) &&
            !string.IsNullOrEmpty(_accessKey) &&
            !string.IsNullOrEmpty(_secretKey);

        public async Task<string> UploadFileAsync(Stream fileStream, string fileName, string contentType)
        {
            var uniqueFileName = $"{Guid.NewGuid()}_{fileName}";
            var request = new PutObjectRequest
            {
                BucketName = _bucketName,
                Key = uniqueFileName,
                InputStream = fileStream,
                ContentType = contentType,
                DisablePayloadSigning = true // Critical for Cloudflare R2 compatibility
            };

            await _s3Client.Value.PutObjectAsync(request);
            return $"{_publicUrl.TrimEnd('/')}/{uniqueFileName}";
        }

        public async Task DeleteFileAsync(string fileUrl)
        {
            if (string.IsNullOrEmpty(fileUrl)) return;
            if (!IsConfigured)
            {
                _logger.LogWarning("DeleteFileAsync skipped: R2 not configured.");
                return;
            }

            var uri = new Uri(fileUrl);
            var key = uri.AbsolutePath.TrimStart('/');
            await _s3Client.Value.DeleteObjectAsync(new DeleteObjectRequest
            {
                BucketName = _bucketName,
                Key = key
            });
        }

        public string PublicUrlFor(string objectKey) =>
            $"{_publicUrl.TrimEnd('/')}/{objectKey.TrimStart('/')}";

        public async Task<string> UploadObjectAsync(
            Stream content,
            string objectKey,
            string contentType,
            CancellationToken cancellationToken = default)
        {
            var request = new PutObjectRequest
            {
                BucketName = _bucketName,
                Key = objectKey,
                InputStream = content,
                ContentType = contentType,
                DisablePayloadSigning = true // Critical for Cloudflare R2 compatibility
            };

            await _s3Client.Value.PutObjectAsync(request, cancellationToken);
            return PublicUrlFor(objectKey);
        }

        public async Task DeleteObjectAsync(
            string objectKey,
            CancellationToken cancellationToken = default)
        {
            if (string.IsNullOrWhiteSpace(objectKey)) return;
            if (!IsConfigured)
            {
                // Deliberately not an exception: this is the rollback path, and
                // throwing here would mask the original failure being rolled back.
                _logger.LogWarning("DeleteObjectAsync skipped: R2 not configured.");
                return;
            }

            await _s3Client.Value.DeleteObjectAsync(new DeleteObjectRequest
            {
                BucketName = _bucketName,
                Key = objectKey
            }, cancellationToken);
        }
    }

    public class StorageNotConfiguredException : Exception
    {
        public StorageNotConfiguredException(string message) : base(message) { }
    }
}
