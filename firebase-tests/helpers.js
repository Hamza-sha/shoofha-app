import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = resolve(here, '..');

/**
 * Identities used across the suites.
 *
 * NOTE the distinction that the whole Phase 1 containment decision rests on:
 * `FIREBASE_UID_*` are Firebase Auth UIDs (what `request.auth.uid` returns),
 * while `BACKEND_*_UUID` are PostgreSQL UUIDs issued by the .NET API (what the
 * chat documents actually store in `participants`). They are different
 * namespaces with no mapping between them.
 */
export const FIREBASE_UID_ALICE = 'firebase-uid-alice';
export const FIREBASE_UID_MALLORY = 'firebase-uid-mallory';

export const BACKEND_UUID_ALICE = '11111111-1111-4111-8111-111111111111';
export const BACKEND_UUID_MALLORY = '22222222-2222-4222-8222-222222222222';
export const BACKEND_STORE_UUID = '33333333-3333-4333-8333-333333333333';
export const OTHER_STORE_UUID = '44444444-4444-4444-8444-444444444444';

export const CHAT_ID = 'chat-alice-store';

export async function makeTestEnv() {
  return initializeTestEnvironment({
    projectId: 'shoofha-test',
    firestore: {
      rules: readFileSync(resolve(repoRoot, 'firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8181,
    },
    storage: {
      rules: readFileSync(resolve(repoRoot, 'storage.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 9199,
    },
  });
}

/** A byte payload of an exact size, for size-limit assertions. */
export function bytesOfSize(totalBytes) {
  return new Uint8Array(totalBytes);
}

export const JPEG = { contentType: 'image/jpeg' };
export const PNG = { contentType: 'image/png' };
export const SVG = { contentType: 'image/svg+xml' };
export const MP4 = { contentType: 'video/mp4' };
export const HTML = { contentType: 'text/html' };

export const MB = 1024 * 1024;
