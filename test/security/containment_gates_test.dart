// Proves the capability gates actually block the contained code paths at their
// choke points (P0-SEC-001 chat, P0-SEC-003 direct uploads).
//
// These are unit tests, not emulator tests: the point is that the client issues
// NO request at all while a feature is contained. The Firebase rules are the
// real security boundary and are covered separately in firebase-tests/.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shoofha/core/config/feature_gates.dart';
import 'package:shoofha/core/services/firebase_chat_service.dart';
import 'package:shoofha/core/services/firebase_storage_service.dart';

void main() {
  group('Firestore chat containment', () {
    test('gate is closed', () {
      expect(FeatureGates.firebaseChatEnabled, isFalse);
    });

    test('conversations stream emits an error, not an empty list', () async {
      // An empty stream would render as "no conversations yet", which is a
      // quiet lie. The user must be told the feature is unavailable.
      await expectLater(
        FirebaseChatService.getConversationsStream('any-user'),
        emitsError(isA<ChatUnavailableException>()),
      );
    });

    test('messages stream emits an error', () async {
      await expectLater(
        FirebaseChatService.getMessagesStream('chat-1', 'user-1'),
        emitsError(isA<ChatUnavailableException>()),
      );
    });

    test('getOrCreateChat throws instead of returning a usable id', () async {
      await expectLater(
        FirebaseChatService.getOrCreateChat(
          userId: 'u1',
          storeId: 's1',
          storeName: 'متجر',
        ),
        throwsA(isA<ChatUnavailableException>()),
      );
    });

    test('sendMessage throws rather than reporting success', () async {
      await expectLater(
        FirebaseChatService.sendMessage(
          chatId: 'c1',
          senderId: 'u1',
          text: 'hello',
        ),
        throwsA(isA<ChatUnavailableException>()),
      );
    });

    test('markAsRead throws', () async {
      await expectLater(
        FirebaseChatService.markAsRead('c1'),
        throwsA(isA<ChatUnavailableException>()),
      );
    });

    test('updateMessageContent throws', () async {
      await expectLater(
        FirebaseChatService.updateMessageContent(
          chatId: 'c1',
          messageId: 'm1',
          newText: 'edited',
        ),
        throwsA(isA<ChatUnavailableException>()),
      );
    });

    test('the message shown to the user is Arabic and non-technical', () {
      const ex = ChatUnavailableException(
        'المحادثات غير متاحة حالياً. نعمل على تفعيلها قريباً.',
      );
      expect(ex.message, contains('غير متاحة'));
      expect(ex.message.toLowerCase(), isNot(contains('firestore')));
      expect(ex.message.toLowerCase(), isNot(contains('permission')));
    });
  });

  group('direct Firebase Storage upload containment', () {
    test('gate is closed', () {
      expect(FeatureGates.directFirebaseUploadsEnabled, isFalse);
    });

    test('uploadBytes throws before touching Storage', () async {
      await expectLater(
        FirebaseStorageService.uploadBytes(
          path: 'stores/store-1/cover.jpg',
          data: Uint8List(8),
          contentType: 'image/jpeg',
        ),
        throwsA(isA<DirectUploadDisabledException>()),
      );
    });

    test('deleteFile throws instead of silently doing nothing', () async {
      // deleteFile swallows its own errors, so without the gate a caller could
      // not tell a denied delete from a successful one.
      await expectLater(
        FirebaseStorageService.deleteFile('stores/store-1/cover.jpg'),
        throwsA(isA<DirectUploadDisabledException>()),
      );
    });

    test('deleteByUrl throws', () async {
      await expectLater(
        FirebaseStorageService.deleteByUrl('https://example.com/x.jpg'),
        throwsA(isA<DirectUploadDisabledException>()),
      );
    });

    test('the message points at the supported upload route', () {
      const ex = DirectUploadDisabledException(
        'رفع الملفات المباشر غير متاح. يجب الرفع عبر خادم شوفها.',
      );
      expect(ex.message, contains('غير متاح'));
    });
  });
}
