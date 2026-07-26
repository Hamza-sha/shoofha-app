/**
 * Firebase Storage security rules tests — P0-SEC-003.
 *
 * Baseline behaviour these tests lock out: every write path was gated on
 * `isSignedIn()` plus a MIME/size check and no ownership predicate, so any
 * signed-in party could overwrite any store's logo, any product's images and
 * any merchant's reel video. `chat/**` had no content-type restriction at all.
 *
 * Current posture: writes to stores/products/reels/chat are CONTAINED (denied
 * outright), because path ids are backend UUIDs that Storage rules cannot tie
 * to `request.auth.uid`. `avatars/{uid}` is the one path where the id
 * namespaces genuinely match, so it keeps a real ownership check.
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

describe('avatars — real ownership check retained', () => {
  test('avatar upload allowed to its verified owner', async () => {
    await assertSucceeds(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/me.jpg`), small, JPEG),
    );
  });

  test('PNG avatar also allowed for the owner', async () => {
    await assertSucceeds(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/me.png`), small, PNG),
    );
  });

  test("a user cannot upload into another user's avatar folder", async () => {
    await assertFails(
      uploadBytes(ref(mallory(), `avatars/${FIREBASE_UID_ALICE}/evil.jpg`), small, JPEG),
    );
  });

  test('unauthenticated avatar upload denied', async () => {
    await assertFails(
      uploadBytes(ref(anon(), `avatars/${FIREBASE_UID_ALICE}/x.jpg`), small, JPEG),
    );
  });

  test('oversized avatar denied', async () => {
    await assertFails(
      uploadBytes(
        ref(alice(), `avatars/${FIREBASE_UID_ALICE}/huge.jpg`),
        bytesOfSize(6 * MB),
        JPEG,
      ),
    );
  });

  test('SVG avatar denied (MIME allowlist, not image/* wildcard)', async () => {
    await assertFails(
      uploadBytes(ref(alice(), `avatars/${FIREBASE_UID_ALICE}/x.svg`), small, SVG),
    );
  });

  test('overwriting an existing avatar object is denied (no clobber)', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/fixed.jpg`;
    await assertSucceeds(uploadBytes(ref(alice(), path), small, JPEG));
    // Second write to the SAME object must fail: create-only.
    await assertFails(uploadBytes(ref(alice(), path), small, JPEG));
  });

  test('avatar delete denied', async () => {
    const path = `avatars/${FIREBASE_UID_ALICE}/todelete.jpg`;
    await assertSucceeds(uploadBytes(ref(alice(), path), small, JPEG));
    await assertFails(deleteObject(ref(alice(), path)));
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
