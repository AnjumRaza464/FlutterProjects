// Tests for the merged AI Assistant: Crop Doctor and Ask Cassia as one
// chat, driven by fake services (so no camera, no OpenAI and no live
// Firebase are needed — sign-in state comes from firebase_auth_mocks).

import 'dart:convert';

import 'package:cassia_grower/data/local_store.dart';
import 'package:cassia_grower/data/scan_history.dart';
import 'package:cassia_grower/l10n/app_strings.dart';
import 'package:cassia_grower/main.dart';
import 'package:cassia_grower/models/chat_message.dart';
import 'package:cassia_grower/models/crop_diagnosis.dart';
import 'package:cassia_grower/models/crop_photo.dart';
import 'package:cassia_grower/models/product.dart';
import 'package:cassia_grower/screens/ai_assistant_screen.dart';
import 'package:cassia_grower/services/ai_failure.dart';
import 'package:cassia_grower/services/ask_cassia_service.dart';
import 'package:cassia_grower/services/crop_doctor_service.dart';
import 'package:cassia_grower/state/app_settings.dart';
import 'package:cassia_grower/state/cart_controller.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

/// A 1×1 PNG, standing in for a photo the farmer takes.
final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==');

const _blight = CropDiagnosis(
  isPlant: true,
  cropGuess: 'Tomato',
  observed: 'Brown rings on the lower leaves.',
  problem: 'Early blight',
  confidencePercent: 70,
  reason: 'Target-like spots are typical of it.',
  alternatives: ['Septoria leaf spot: smaller spots with pale centres.'],
  cause: 'A fungus that spreads in warm, wet weather.',
  treatment: ['Remove affected leaves', 'Ask a dealer for a fungicide'],
  prevention: ['Water at the base of the plant'],
  summary: 'Brown spots point to early blight.',
  imagesRemainingToday: 3,
);

const _notAvailable = Product(
  id: 'soon',
  name: 'Soon F1',
  crop: 'Tomato',
  cropKey: 'tomato',
  available: false,
);

MockFirebaseAuth _signedInFarmer() => MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(
          uid: 'farmer-1', email: '923001234567@farmer.cassiaseed.app'),
    );

/// Records what the screen asks Ask Cassia, and answers (or fails) on
/// demand.
class _FakeChat extends AskCassiaService {
  final List<List<ChatMessage>> histories = [];
  String? language;
  Product? product;
  AiFailure? failWith;

  @override
  Future<String> ask(
    List<ChatMessage> history, {
    String language = 'en',
    Product? product,
  }) async {
    histories.add(history);
    this.language = language;
    this.product = product;
    final failure = failWith;
    if (failure != null) throw failure;
    return 'Sow in early spring.';
  }
}

/// What one "send" with photos attached sent for diagnosis.
typedef _Request = ({int photos, String language, String notes});

/// "Takes" photos at once and records what is sent for diagnosis.
class _FakeDoctor extends CropDoctorService {
  _FakeDoctor({this.answer = _blight, this.failure});

  final CropDiagnosis answer;
  AiFailure? failure;

  final List<_Request> requests = [];
  final List<int> galleryLimits = [];

  @override
  Future<XFile?> pickImage(ImageSource source) async =>
      XFile.fromData(_png, name: 'leaf.png');

  @override
  Future<List<XFile>> pickFromGallery(int limit) async {
    galleryLimits.add(limit);
    return [
      for (var i = 0; i < limit; i++) XFile.fromData(_png, name: 'leaf$i.png'),
    ];
  }

  @override
  Future<CropDiagnosis> diagnose(
    List<CropPhoto> photos, {
    String language = 'en',
    String crop = '',
    String stage = '',
    String days = '',
    String notes = '',
  }) async {
    requests.add((photos: photos.length, language: language, notes: notes));
    if (failure != null) throw failure!;
    return answer;
  }
}

Future<void> _open(
  WidgetTester tester, {
  AskCassiaService? chat,
  CropDoctorService? doctor,
  MockFirebaseAuth? auth,
  Product? product,
  String? initialQuestion,
  bool embedded = false,
  AppLanguage language = AppLanguage.en,
}) async {
  await tester.binding.setSurfaceSize(const Size(480, 2800));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(CassiaApp(
    settings: AppSettings()..setLanguage(language),
    cart: CartController(),
    home: AiAssistantScreen(
      chatService: chat ?? _FakeChat(),
      cropService: doctor ?? _FakeDoctor(),
      auth: auth ?? _signedInFarmer(),
      product: product,
      initialQuestion: initialQuestion,
      embedded: embedded,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _ask(WidgetTester tester, String question) async {
  await tester.enterText(find.byType(TextField), question);
  await tester.tap(find.byIcon(Icons.send));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  group('Signed-out gate', () {
    testWidgets('a signed-out visitor sees a sign-in prompt, not the chat',
        (tester) async {
      await _open(tester, auth: MockFirebaseAuth());

      expect(find.text('Sign in to use the AI Assistant'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('Chat', () {
    testWidgets('a typed question and its answer both appear', (tester) async {
      final chat = _FakeChat();
      await _open(tester, chat: chat);

      await _ask(tester, 'When should I sow okra?');

      expect(find.text('When should I sow okra?'), findsOneWidget);
      expect(find.text('Sow in early spring.'), findsOneWidget);
      expect(chat.histories.single.single.text, 'When should I sow okra?');
      expect(chat.language, 'en');
    });

    testWidgets('a follow-up is sent with the earlier conversation',
        (tester) async {
      final chat = _FakeChat();
      await _open(tester, chat: chat);

      await _ask(tester, 'First question');
      await _ask(tester, 'Second question');

      expect(chat.histories.last.map((m) => m.text), [
        'First question',
        'Sow in early spring.',
        'Second question',
      ]);
    });

    testWidgets('opens with Cassia\'s greeting and the ready-made questions',
        (tester) async {
      await _open(tester, embedded: true);

      expect(find.textContaining('AI Assistant'), findsOneWidget);
      expect(find.text('Okra sowing time'), findsOneWidget);
      expect(
          find.text('Assalam o Alaikum! I am Cassia \u{1F331} Ask me anything '
              'about your crop.'),
          findsOneWidget);
    });

    testWidgets('tapping a suggestion asks its full question', (tester) async {
      final chat = _FakeChat();
      await _open(tester, chat: chat);

      await _tap(tester, 'Okra sowing time');

      expect(chat.histories.single.single.text,
          'Best sowing time for okra in Sindh?');
      expect(find.text('Sow in early spring.'), findsOneWidget);
    });

    testWidgets('a chat about a variety greets with its name', (tester) async {
      await _open(tester, product: _notAvailable);

      expect(
          find.text('Assalam o Alaikum! I am Cassia \u{1F331} Ask me anything '
              'about Soon F1.'),
          findsOneWidget);
      expect(find.text('Asking about Soon F1'), findsOneWidget);
      expect(find.text('Not available yet'), findsOneWidget);
    });

    testWidgets('a question asked straight away is sent once the chat opens',
        (tester) async {
      final chat = _FakeChat();
      await _open(tester, chat: chat, initialQuestion: 'Tell me about okra');

      expect(chat.histories.single.single.text, 'Tell me about okra');
      expect(find.text('Sow in early spring.'), findsOneWidget);
    });

    testWidgets('switching the app to Urdu asks for Urdu answers',
        (tester) async {
      final chat = _FakeChat();
      await tester.binding.setSurfaceSize(const Size(480, 2800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(CassiaApp(
        settings: AppSettings(),
        cart: CartController(),
        home: AiAssistantScreen(chatService: chat, auth: _signedInFarmer()),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اردو'));
      await tester.pumpAndSettle();

      await _ask(tester, 'کاشت کب کریں؟');

      expect(chat.language, 'ur');
    });

    testWidgets('a failure offers a retry that does not repeat the question',
        (tester) async {
      final chat = _FakeChat()
        ..failWith = const AiFailure(AiFailureKind.other,
            serverMessage: 'Server is busy.');
      await _open(tester, chat: chat);

      await _ask(tester, 'When should I sow okra?');

      expect(find.text('Could not get an answer'), findsOneWidget);
      expect(find.text('Server is busy.'), findsOneWidget);

      chat.failWith = null;
      await _tap(tester, 'Try again');

      expect(find.text('Server is busy.'), findsNothing);
      expect(find.text('Sow in early spring.'), findsOneWidget);
    });

    testWidgets('an undeployed backend is explained as not set up yet',
        (tester) async {
      final chat = _FakeChat()..failWith = const AiFailure(AiFailureKind.notSetUp);
      await _open(tester, chat: chat);

      await _ask(tester, 'Hello');

      expect(find.text('Ask Cassia not set up yet'), findsOneWidget);
    });

    testWidgets('being offline is explained as a connection problem',
        (tester) async {
      final chat = _FakeChat()..failWith = const AiFailure(AiFailureKind.offline);
      await _open(tester, chat: chat);

      await _ask(tester, 'Hello');

      expect(find.text('No connection'), findsOneWidget);
    });

    testWidgets('a quota or sign-out failure mid-chat is explained too',
        (tester) async {
      final chat = _FakeChat()
        ..failWith = const AiFailure(AiFailureKind.notLoggedIn);
      await _open(tester, chat: chat);

      await _ask(tester, 'Hello');

      expect(find.text('Sign in to use the AI Assistant'), findsOneWidget);
    });
  });

  group('Photo diagnosis in the same chat', () {
    testWidgets('a photo is staged, then sent and shown as a diagnosis',
        (tester) async {
      final doctor = _FakeDoctor();
      await _open(tester, doctor: doctor);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(doctor.requests.single.photos, 1);
      expect(find.text('👁️ What I see'), findsOneWidget);
      expect(find.text('Brown rings on the lower leaves.'), findsOneWidget);
      expect(
          find.text('Early blight\nConfidence: 70%\n'
              'Target-like spots are typical of it.'),
          findsOneWidget);
      expect(find.text('💊 Treatment steps'), findsOneWidget);
      expect(find.text('📷 Photos you can still send in 24 hours: 3'),
          findsOneWidget);
    });

    testWidgets('"Try again" sends the same photo and note again',
        (tester) async {
      final doctor =
          _FakeDoctor(failure: const AiFailure(AiFailureKind.offline));
      final chat = _FakeChat();
      await _open(tester, doctor: doctor, chat: chat);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await _ask(tester, 'tomato, flowering');
      expect(find.text('No connection'), findsOneWidget);

      doctor.failure = null;
      await _tap(tester, 'Try again');

      expect(doctor.requests, hasLength(2));
      expect(doctor.requests.last, doctor.requests.first);
      expect(chat.histories, isEmpty);
      expect(find.text('No connection'), findsNothing);
      expect(find.text('👁️ What I see'), findsOneWidget);
    });

    testWidgets('after a failed photo, "Try again" on a later question asks it',
        (tester) async {
      final doctor =
          _FakeDoctor(failure: const AiFailure(AiFailureKind.offline));
      final chat = _FakeChat()..failWith = const AiFailure(AiFailureKind.offline);
      await _open(tester, doctor: doctor, chat: chat);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
      await _ask(tester, 'When should I sow okra?');
      await _tap(tester, 'Try again');

      expect(doctor.requests, hasLength(1));
      expect(chat.histories, hasLength(2));
    });

    testWidgets('a typed note goes with the photo', (tester) async {
      final doctor = _FakeDoctor();
      await _open(tester, doctor: doctor);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await tester.enterText(find.byType(TextField), 'tomato, flowering');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(doctor.requests.single.notes, 'tomato, flowering');
    });

    testWidgets('at most three photos can be staged at once', (tester) async {
      final doctor = _FakeDoctor();
      await _open(tester, doctor: doctor);

      await _tap(tester, '📷');
      await _tap(tester, 'Choose from Gallery');
      expect(doctor.galleryLimits, [3]);

      await _tap(tester, '📷');
      expect(find.text('You can add up to 3 photos.'), findsOneWidget);
    });

    testWidgets('a follow-up question after a diagnosis keeps its context',
        (tester) async {
      final doctor = _FakeDoctor();
      final chat = _FakeChat();
      await _open(tester, doctor: doctor, chat: chat);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      await _ask(tester, 'Which spray should I use?');

      expect(chat.histories.single.any((m) => m.text.contains('Early blight')),
          isTrue);
      expect(chat.histories.single.last.text, 'Which spray should I use?');
    });

    testWidgets('a photo that is not a crop gets one card', (tester) async {
      const notACrop = CropDiagnosis(
        isPlant: false,
        summary: 'This looks like a bicycle, not a plant.',
      );
      final doctor = _FakeDoctor(answer: notACrop);
      await _open(tester, doctor: doctor);

      await _tap(tester, '📷');
      await _tap(tester, 'Take Photo');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('This looks like a bicycle, not a plant.'),
          findsOneWidget);
      expect(find.text('🎯 Most likely problem'), findsNothing);
    });

    for (final (language, title, body) in [
      (AppLanguage.en, AppStrings.en.imageLimitTitle, AppStrings.en.imageLimitBody),
      (AppLanguage.ur, AppStrings.ur.imageLimitTitle, AppStrings.ur.imageLimitBody),
    ]) {
      testWidgets('the photo limit is explained in ${language.label}',
          (tester) async {
        final doctor =
            _FakeDoctor(failure: const AiFailure(AiFailureKind.imageLimit));
        await _open(tester, doctor: doctor, language: language);

        await _tap(tester, '📷');
        await tester.tap(find.text('📷').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.send));
        await tester.pumpAndSettle();

        expect(find.text(title), findsOneWidget);
        expect(find.text(body), findsOneWidget);
      });
    }

    testWidgets('sending more photos than are left says how many are',
        (tester) async {
      final doctor = _FakeDoctor(
          failure: const AiFailure(AiFailureKind.imageLimit, imagesLeft: 1));
      await _open(tester, doctor: doctor);

      await _tap(tester, '📷');
      await _tap(tester, 'Choose from Gallery');
      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();

      expect(find.text('Photos you can still send in 24 hours: 1'),
          findsOneWidget);
    });
  });

  group('AiFailure.fromFunctions', () {
    test('tells the photo limit from other "too many requests" errors', () {
      final limit = AiFailure.fromFunctions(FirebaseFunctionsException(
        code: 'resource-exhausted',
        message: 'You have reached the photo limit for 24 hours. [429]',
        details: {'reason': 'image-limit', 'remaining': 1},
      ));
      expect(limit.kind, AiFailureKind.imageLimit);
      expect(limit.imagesLeft, 1);

      final busy = AiFailure.fromFunctions(FirebaseFunctionsException(
        code: 'resource-exhausted',
        message: 'Too many requests right now. [429]',
      ));
      expect(busy.kind, AiFailureKind.other);
      expect(busy.serverMessage, 'Too many requests right now.');
    });
  });

  group('AskCassiaService.buildPayload', () {
    test('sends each message with its role and text', () {
      final payload = AskCassiaService.buildPayload(const [
        ChatMessage.user('Hello'),
        ChatMessage.assistant('Hi'),
        ChatMessage.user('When to sow?'),
      ]);

      expect(payload['messages'], [
        {'role': 'user', 'text': 'Hello'},
        {'role': 'assistant', 'text': 'Hi'},
        {'role': 'user', 'text': 'When to sow?'},
      ]);
      expect(payload['language'], 'en');
      expect(payload.containsKey('product'), isFalse);
    });

    test('keeps only the most recent messages, ending with the latest', () {
      final history = [
        for (var i = 0; i < 30; i++) ChatMessage.user('q$i'),
      ];

      final messages =
          AskCassiaService.buildPayload(history)['messages'] as List;

      expect(messages, hasLength(AskCassiaService.maxHistory));
      expect((messages.last as Map)['text'], 'q29');
    });

    test('identifies the product but does not send its availability', () {
      final payload = AskCassiaService.buildPayload(
        const [ChatMessage.user('Tell me more')],
        language: 'ur',
        product: _notAvailable,
      );

      expect(payload['language'], 'ur');
      expect(payload['product'],
          {'id': 'soon', 'name': 'Soon F1', 'crop': 'Tomato'});
    });
  });

  group('ChatMessage.isRtl', () {
    test('Urdu is right-to-left, English is not', () {
      expect(const ChatMessage.user('کاشت کب کریں؟').isRtl, isTrue);
      expect(const ChatMessage.user('When should I sow?').isRtl, isFalse);
    });
  });

  group('CropDiagnosis.fromMap', () {
    test('reads every part of the server\'s answer, and an older one too',
        () {
      final d = CropDiagnosis.fromMap({
        'isPlant': true,
        'cropGuess': 'Okra',
        'observed': ' Yellow veins ',
        'problem': 'Yellow vein mosaic',
        'confidencePercent': 82.4,
        'alternatives': ['Iron deficiency', '', 'Mites', 'A third one'],
        'treatment': ['Remove infected plants'],
        'imagesRemainingToday': 3,
      });

      expect(d.isPlant, isTrue);
      expect(d.observed, 'Yellow veins');
      expect(d.confidencePercent, 82);
      expect(d.alternatives, ['Iron deficiency', 'Mites']); // two at most
      expect(d.imagesRemainingToday, 3);

      final old = CropDiagnosis.fromMap({'isPlant': true, 'confidence': 'high'});
      expect(old.confidencePercent, 85);
      expect(old.imagesRemainingToday, isNull);
    });
  });

  test('the request carries up to three photos and the details', () {
    final photo = CropPhoto(bytes: _png, mimeType: 'image/png');
    final payload = CropDoctorService.buildPayload(
      [photo, photo, photo, photo],
      language: 'ur',
      notes: 'Rain',
    );

    final images = payload['images'] as List;
    expect(images, hasLength(3));
    expect(images.first,
        {'base64': base64Encode(_png), 'mimeType': 'image/png'});
    expect(payload['language'], 'ur');
    expect(payload['notes'], 'Rain');
  });

  test('ScanHistory keeps only the last five, newest first', () async {
    final history = ScanHistory(store: MemoryStore());
    for (var i = 1; i <= 7; i++) {
      await history.add(crop: 'Okra', summary: 'Scan $i');
    }

    expect(history.recent.map((r) => r.summary),
        ['Scan 7', 'Scan 6', 'Scan 5', 'Scan 4', 'Scan 3']);
  });
}
