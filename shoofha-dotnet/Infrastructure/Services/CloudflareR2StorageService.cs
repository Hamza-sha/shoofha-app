using System;
using System.IO;
using System.Threading.Tasks;
using Amazon.S3;
using Amazon.S3.Model;
using Microsoft.Extensions.Configuration;
using Shoofha.Application.Interfaces;

namespace Shoofha.Infrastructure.Services
{
    public class CloudflareR2StorageService : IStorageService
    {
        private readonly IAmazonS3 _s3Client;
        private readonly string _bucketName;
        private readonly string _publicUrl;

        public CloudflareR2StorageService(IConfiguration config)
        {
            var accountId = config["CloudflareR2:AccountId"] ?? "";
            var accessKey = config["CloudflareR2:AccessKey"] ?? "";
            var secretKey = config["CloudflareR2:SecretKey"] ?? "";
            _bucketName = config["CloudflareR2:BucketName"] ?? "shoofha-bucket";
            _publicUrl = config["CloudflareR2:PublicUrl"] ?? "https://cdn.shoofha.com";

            var s3Config = new AmazonS3Config
            {
                ServiceURL = $"https://{accountId}.r2.cloudflarestorage.com",
                ForcePathStyle = true
            };

            _s3Client = new AmazonS3Client(accessKey, secretKey, s3Config);
        }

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

            await _s3Client.PutObjectAsync(request);

            return $"{_publicUrl.TrimEnd('/')}/{uniqueFileName}";
        }

        public async Task DeleteFileAsync(string fileUrl)
        {
            if (string.IsNullOrEmpty(fileUrl)) return;

            // Extract the Key from the full URL
            var uri = new Uri(fileUrl);
            var key = uri.AbsolutePath.TrimStart('/');

            var request = new DeleteObjectRequest
            {
                BucketName = _bucketName,
                Key = key
            };

            await _s3Client.DeleteObjectAsync(request);
        }
    }
}
