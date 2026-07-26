/**
 * Firebase Storage security rules tests — P0-SEC-003.
 *
 * Baseline behaviour these tests lock out: every write path was gated on
 * `isSignedIn()` plus a MIME/size check and no ownership predicate, so any
 * signed-in party could overwrite any store's logo, any product's images and
 * any merchant's reel video. `chat/**` had no content-type restriction at all.
 *
 * Current posture: ALL writes are CONTAINED (denied outright) — stores/,
 * products/, reels/, chat/ AND avatars/. Path ids are backend UUIDs, and the
 * project has no trustworthy server-managed document binding them to
 * `request.auth.uid`, so ownership cannot be proven. (Storage Rules *can* read
 * Firestore via firestore.get()/exists(); what is missing is a trusted mapping
 * to read, not the capability.)
 *
 * `avatars/**` is denied too, decided in the Phase 1 review. It is NOT an
 * ownership check: the avatar feature does not use Firebase Storage at all.
 * `avatar_url` is a backend-owned Postgres column served by
 * AccountsController/UsersController; Flutter only reads it and renders it, and
 * there is no client upload to `avatars/`. Any future avatar upload must go
 * through a backend-owned endpoint so the server performs the ownership check.
 *
 * Reads: `stores/`, `products/`, `reels/` and `avatars/` stay publicly readable
 * so objects already in the bucket keep rendering. Only `chat/` reads are
 * denied, being private content.
 */
import { afterAll, beforeAll, describe, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { ref, uploadBytes, getDownloadURL, deleteObject } from 'firebase/storage';

import {
  makeTestEnv,
  FIREBASE_UID_ALICE,
  FIREBASE_UID_MALLORY,
  BACKEND_STORE_UUID,
  OTHER_STORE_UUID,
  CHAT_ID,
  bytesOfSize,
  JPEG,
  PNG,
  SVG,
  MP4,
  HTML,
  MB,
} from './helpers.js';

let testEnv;

beforeAll(async () => {
  testEnv = await makeTestEnv();
  await testEnv.clearStorage();
});

afterAll(async () => {
  await testEnv?.cleanup();
});

const anon = () => testEnv.unauthenticatedContext().storage();
const alice = () => testEnv.authenticatedContext(FIREBASE_UID_ALICE).storage();
const mallory = () => testEnv.authenticatedContext(FIREBASE_UID_MALLORY).storage();

const small = bytesOfSize(1024);

describe('store assets — writes contained', () => {
  test('unauthenticated upload denied', async () => {
    await assertFails(
      uploadBytes(ref(anon(), `stores/${BACKEND_STORE_UUID}/cover.jpg`), small, JPEG),
    );
  });

  test('authenticated non-owner store upload denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `stores/${OTHER_STORE_UUID}/cover.jpg`), small, JPEG),
    );
  });

  test('even a valid small JPEG from a signed-in user is denied (containment)', async () => {
    await assertFails(
      uploadBytes(ref(alice(), `stores/${BACKEND_STORE_UUID}/logo.jpg`), small, JPEG),
    );
  });

  test('oversized store image denied', async () => {
    await assertFails(
      uploadBytes(
        ref(mallory(), `stores/${BACKEND_STORE_UUID}/huge.jpg`),
        bytesOfSize(11 * MB),
        JPEG,
      ),
    );
  });
});

describe('product images — writes contained', () => {
  test('authenticated non-owner product upload denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), 'products/product-uuid-1/img_0.jpg'), small, JPEG),
    );
  });

  test('invalid MIME (text/html) denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), 'products/product-uuid-1/x.html'), small, HTML),
    );
  });

  test('script-bearing SVG denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), 'products/product-uuid-1/x.svg'), small, SVG),
    );
  });
});

describe('reels — writes contained', () => {
  test('non-owner reel video upload denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `reels/${OTHER_STORE_UUID}/1234.mp4`), small, MP4),
    );
  });

  test('oversized video denied', async () => {
    await assertFails(
      uploadBytes(
        ref(mallory(), `reels/${BACKEND_STORE_UUID}/big.mp4`),
        bytesOfSize(81 * MB),
        MP4,
      ),
    );
  });

  test('reel thumbnail upload denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `reels/${BACKEND_STORE_UUID}/1234_thumb.jpg`), small, JPEG),
    );
  });
});

describe('chat attachments — fully contained', () => {
  test('unauthorized chat attachment upload denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `chat/${CHAT_ID}/1234.jpg`), small, JPEG),
    );
  });

  test('arbitrary content type in chat denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `chat/${CHAT_ID}/payload.html`), small, HTML),
    );
  });

  test('chat attachment read denied', async () => {
    await assertFails(getDownloadURL(ref(mallory(), `chat/${CHAT_ID}/1234.jpg`)));
  });
});

describe('avatars — contained (Option B, decided in Phase 1 review)', () => {
  // The avatar feature does not use Firebase Storage: `avatar_url` is a
  // backend-owned string column served by AccountsController/UsersController,
  // and nothing in the app writes to this path. The earlier create-only rule
  // was rejected in review as a dead end (upload once, never update or
  // delete), so writes are denied outright. Reads stay public so any objects
  // already in the bucket keep rendering.
  //
  // Note both create AND update are asserted below. Storage distinguishes
  // them by whether the object already exists, and a `write: if false` rule
  // must cover both — a create-only rule would have let the first upload
  // through, which is exactly what this decision reverses.

  test('owner create denied', async () => {
    await assertFails(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/me.jpg`), small, JPEG),
    );
  });

  test('owner create denied for PNG too (not a MIME issue)', async () => {
    await assertFails(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/me.png`), small, PNG),
    );
  });

  test('non-owner create denied', async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `avatars/${FIREBASE_UID_ALICE}/evil.jpg`), small, JPEG),
    );
  });

  test('unauthenticated create denied', async () => {
    await assertFails(
      uploadBytes(ref(anon(), `avatars/${FIREBASE_UID_ALICE}/x.jpg`), small, JPEG),
    );
  });

  test('owner update denied (object seeded behind the rules)', async () => {
    // Seed with rules disabled so this exercises the UPDATE path — an object
    // already exists at the destination.
    const path = `avatars/${FIREBASE_UID_ALICE}/existing.jpg`;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), path), small, JPEG);
    });
    await assertFails(uploadBytes(ref(alice(), path), small, JPEG));
  });

  test('non-owner update denied', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/existing2.jpg`;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), path), small, JPEG);
    });
    await assertFails(uploadBytes(ref(mallory(), path), small, JPEG));
  });

  test('owner delete denied', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/todelete.jpg`;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), path), small, JPEG);
    });
    await assertFails(deleteObject(ref(alice(), path)));
  });

  test('non-owner delete denied', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/todelete2.jpg`;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), path), small, JPEG);
    });
    await assertFails(deleteObject(ref(mallory(), path)));
  });

  test('SVG denied', async () => {
    await assertFails(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/x.svg`), small, SVG),
    );
  });

  test('oversized file denied', async () => {
    await assertFails(
      uploadBytes(
        ref(alice(), `avatars/${FIREBASE_UID_ALICE}/huge.jpg`),
        bytesOfSize(6 * MB),
        JPEG,
      ),
    );
  });

  test('existing avatar objects remain publicly readable', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/public.jpg`;
    await testEnv.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), path), small, JPEG);
    });
    await assertSucceeds(getDownloadURL(ref(anon(), path)));
  });
});

describe('unknown paths — default deny', () => {
  test('upload to an unknown top-level path denied', async () => {
    await assertFails(uploadBytes(ref(mallory(), 'random/thing.jpg'), small, JPEG));
  });

  test('read from an unknown top-level path denied', async () => {
    await assertFails(getDownloadURL(ref(mallory(), 'random/thing.jpg')));
  });

  test('upload to bucket root denied', async () => {
    await assertFails(uploadBytes(ref(mallory(), 'rootfile.jpg'), small, JPEG));
  });
});
