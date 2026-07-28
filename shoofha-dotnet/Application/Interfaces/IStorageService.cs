using System.IO;
using System.Threading;
using System.Threading.Tasks;

namespace Shoofha.Application.Interfaces
{
    public interface IStorageService
    {
        Task<string> UploadFileAsync(Stream fileStream, string fileName, string contentType);
        Task DeleteFileAsync(string fileUrl);

        /// <summary>
        /// Whether the backing storage has usable credentials. Callers must check
        /// this and fail closed rather than attempting an upload that will throw,
        /// so a misconfigured deployment never looks like a user error.
        /// </summary>
        bool IsConfigured { get; }

        /// <summary>
        /// Stores <paramref name="content"/> at an exact <paramref name="objectKey"/>
        /// and returns its public URL.
        ///
        /// Differs from <see cref="UploadFileAsync"/> in that the caller controls the
        /// full key. That matters for authorization: the upload endpoint encodes the
        /// owning account into the key (`{purpose}/{accountId}/{guid}.{ext}`), which
        /// is what later makes delete/replace ownership checkable without a second
        /// lookup. `UploadFileAsync` prepends its own GUID and flattens everything
        /// into the bucket root, which cannot express ownership.
        ///
        /// The key is always server-generated. No part of it comes from a
        /// client-supplied filename.
        /// </summary>
        Task<string> UploadObjectAsync(
            Stream content,
            string objectKey,
            string contentType,
            CancellationToken cancellationToken = default);

        /// <summary>Deletes by exact object key. Used for rollback and for the
        /// authorized delete endpoint.</summary>
        Task DeleteObjectAsync(string objectKey, CancellationToken cancellationToken = default);

        /// <summary>The public URL an <paramref name="objectKey"/> would resolve to.
        /// Centralised so URL shape is generated in exactly one place.</summary>
        string PublicUrlFor(string objectKey);
    }
}
