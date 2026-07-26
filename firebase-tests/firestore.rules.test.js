/**
 * Firestore security rules tests — P0-SEC-001.
 *
 * Baseline behaviour these tests lock out:
 *   `allow read, write: if request.auth != null;` on chats/**,
 *   conversations/** and notifications/**, plus `allow read: if isSignedIn()`
 *   on every users/** document. Combined with the (now removed) anonymous
 *   startup sign-in, that was effectively public read/write of all private
 *   messaging data.
 *
 * Current posture is FAIL-CLOSED containment, so the assertions below prove
 * the contained paths are denied for EVERYONE — including a user who is a
 * genuine participant of the conversation. That is intentional, not a bug:
 * see the header of firestore.rules for why a participant-scoped rule cannot
 * be written honestly today.
 */
import { afterAll, beforeAll, beforeEach, describe, expect, test } from 'vitest';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, deleteDoc, collection, getDocs } from 'firebase/firestore';

import {
  makeTestEnv,
  FIREBASE_UID_ALICE,
  FIREBASE_UID_MALLORY,
  BACKEND_UUID_ALICE,
  BACKEND_STORE_UUID,
  CHAT_ID,
} from './helpers.js';

let testEnv;

beforeAll(async () => {
  testEnv = await makeTestEnv();
});

afterAll(async () => {
  await testEnv?.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();

  // Seed a realistic chat exactly as firebase_chat_service.dart writes it:
  // participants hold BACKEND UUIDs, never Firebase UIDs.
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'chats', CHAT_ID), {
      participants: [BACKEND_UUID_ALICE, BACKEND_STORE_UUID],
      storeId: BACKEND_STORE_UUID,
      customerId: BACKEND_UUID_ALICE,
      lastMessage: 'مرحبا',
    });
    await setDoc(doc(db, 'chats', CHAT_ID, 'messages', 'msg-1'), {
      senderId: BACKEND_UUID_ALICE,
      text: 'سؤال عن المنتج',
    });
    await setDoc(doc(db, 'conversations', 'legacy-convo'), {
      participants: [BACKEND_UUID_ALICE, BACKEND_STORE_UUID],
    });
    await setDoc(doc(db, 'conversations', 'legacy-convo', 'messages', 'msg-1'), {
      senderId: BACKEND_UUID_ALICE,
      text: 'legacy',
    });
    await setDoc(doc(db, 'notifications', 'notif-alice'), {
      userId: BACKEND_UUID_ALICE,
      title: 'طلبك في الطريق',
    });
    await setDoc(doc(db, 'users', FIREBASE_UID_ALICE), { name: 'Alice' });
  });
});

const anon = () => testEnv.unauthenticatedContext().firestore();
const alice = () => testEnv.authenticatedContext(FIREBASE_UID_ALICE).firestore();
const mallory = () => testEnv.authenticatedContext(FIREBASE_UID_MALLORY).firestore();

describe('chats — contained', () => {
  test('unauthenticated user cannot read a chat', async () => {
    await assertFails(getDoc(doc(anon(), 'chats', CHAT_ID)));
  });

  test('unauthenticated user cannot list chats', async () => {
    await assertFails(getDocs(collection(anon(), 'chats')));
  });

  test('authenticated non-participant cannot read a chat', async () => {
    await assertFails(getDoc(doc(mallory(), 'chats', CHAT_ID)));
  });

  test('authenticated non-participant cannot list all chats', async () => {
    await assertFails(getDocs(collection(mallory(), 'chats')));
  });

  test('a signed-in user cannot read a chat they are a participant of either', async () => {
    // Alice IS a participant by backend UUID, but her Firebase UID cannot be
    // tied to that UUID, so containment denies her too. This test documents
    // the accepted functional cost of Phase 1 — if it ever starts passing
    // without a deliberate rules change, containment has been silently lifted.
    await assertFails(getDoc(doc(alice(), 'chats', CHAT_ID)));
  });

  test('non-participant cannot overwrite the chat document', async () => {
    await assertFails(
      setDoc(doc(mallory(), 'chats', CHAT_ID), { participants: ['x'] }),
    );
  });

  test('a user cannot add himself to participants', async () => {
    await assertFails(
      updateDoc(doc(mallory(), 'chats', CHAT_ID), {
        participants: [BACKEND_UUID_ALICE, BACKEND_STORE_UUID, FIREBASE_UID_MALLORY],
      }),
    );
  });

  test('a user cannot create a chat granting himself membership', async () => {
    await assertFails(
      setDoc(doc(mallory(), 'chats', 'chat-forged'), {
        participants: [FIREBASE_UID_MALLORY, BACKEND_STORE_UUID],
      }),
    );
  });

  test('non-participant cannot delete a chat', async () => {
    await assertFails(deleteDoc(doc(mallory(), 'chats', CHAT_ID)));
  });
});

describe('chat messages — contained', () => {
  test('unauthenticated user cannot read messages', async () => {
    await assertFails(getDocs(collection(anon(), 'chats', CHAT_ID, 'messages')));
  });

  test('authenticated non-participant cannot read messages', async () => {
    await assertFails(getDocs(collection(mallory(), 'chats', CHAT_ID, 'messages')));
  });

  test('authenticated non-participant cannot create a message', async () => {
    await assertFails(
      setDoc(doc(mallory(), 'chats', CHAT_ID, 'messages', 'msg-injected'), {
        senderId: FIREBASE_UID_MALLORY,
        text: 'injected',
      }),
    );
  });

  test('non-participant cannot tamper with an existing message', async () => {
    await assertFails(
      updateDoc(doc(mallory(), 'chats', CHAT_ID, 'messages', 'msg-1'), {
        text: 'tampered',
      }),
    );
  });

  test('non-participant cannot delete a message', async () => {
    await assertFails(deleteDoc(doc(mallory(), 'chats', CHAT_ID, 'messages', 'msg-1')));
  });
});

describe('legacy conversations collection — contained', () => {
  test('legacy conversation read is denied', async () => {
    await assertFails(getDoc(doc(mallory(), 'conversations', 'legacy-convo')));
  });

  test('legacy conversation write is denied', async () => {
    await assertFails(
      setDoc(doc(mallory(), 'conversations', 'legacy-convo'), { participants: [] }),
    );
  });

  test('legacy conversation messages are denied', async () => {
    await assertFails(
      getDocs(collection(mallory(), 'conversations', 'legacy-convo', 'messages')),
    );
  });
});

describe('notifications — contained', () => {
  test("a user cannot read another user's notification", async () => {
    await assertFails(getDoc(doc(mallory(), 'notifications', 'notif-alice')));
  });

  test('unauthenticated user cannot read notifications', async () => {
    await assertFails(getDoc(doc(anon(), 'notifications', 'notif-alice')));
  });

  test('a user cannot forge a notification', async () => {
    await assertFails(
      setDoc(doc(mallory(), 'notifications', 'notif-forged'), {
        userId: BACKEND_UUID_ALICE,
        title: 'phishing',
      }),
    );
  });
});

describe('users — self-access only', () => {
  test('a user can read his own profile', async () => {
    await assertSucceeds(getDoc(doc(alice(), 'users', FIREBASE_UID_ALICE)));
  });

  test('a user can write his own profile', async () => {
    await assertSucceeds(
      setDoc(doc(alice(), 'users', FIREBASE_UID_ALICE), { name: 'Alice Updated' }),
    );
  });

  test("a user cannot read another user's profile (was open at baseline)", async () => {
    await assertFails(getDoc(doc(mallory(), 'users', FIREBASE_UID_ALICE)));
  });

  test("a user cannot write another user's profile", async () => {
    await assertFails(
      setDoc(doc(mallory(), 'users', FIREBASE_UID_ALICE), { name: 'hacked' }),
    );
  });

  test('unauthenticated user cannot read a profile', async () => {
    await assertFails(getDoc(doc(anon(), 'users', FIREBASE_UID_ALICE)));
  });
});

describe('unknown collections — default deny', () => {
  test('an arbitrary unknown collection is denied', async () => {
    await assertFails(getDoc(doc(mallory(), 'anything_else', 'doc-1')));
    await assertFails(setDoc(doc(mallory(), 'anything_else', 'doc-1'), { a: 1 }));
  });
});
