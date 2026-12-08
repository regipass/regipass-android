import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/domain/event_chat.dart';
import 'package:regipass/features/student/event_chat_screen.dart';

void main() {
  group('İP-SOH-2 mesaj modeli', () {
    test('silinen mesaj metni ve medyayı göstermez', () {
      final ChatMessage m = ChatMessage.fromMap('a', <String, dynamic>{'text': 'x', 'deleted': true, 'deletedBy': 'admin', 'media': <Object>[<String, Object>{'url': 'https://a/b.jpg', 'kind': 'image'}]});
      expect(m.deleted, isTrue);
      expect(m.deletedByAdmin, isTrue);
      expect(m.text, '');
      expect(m.media, isEmpty);
    });
    test('https olmayan medya atılır, video tanınır', () {
      final ChatMessage m = ChatMessage.fromMap('a', <String, dynamic>{'text': 'hi', 'editedAtMs': 5, 'media': <Object>[
        <String, Object>{'url': 'http://x/y.jpg', 'kind': 'image'},
        <String, Object>{'url': 'https://x/v.mp4', 'kind': 'video'},
      ]});
      expect(m.media.length, 1);
      expect(m.media.single.isVideo, isTrue);
      expect(m.edited, isTrue);
    });
    test('bağlantılar ayrılır, sondaki nokta dışarıda kalır', () {
      final List<({String text, bool link})> p = splitLinks('Program: https://regipass.com/e/k. Görüşürüz');
      expect(p.map((e) => e.link).toList(), <bool>[false, true, false]);
      expect(p[1].text, 'https://regipass.com/e/k');
    });
  });

  testWidgets('ekran: düzenlendi ve silindi görünür, yazma kutusu yok', (WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: EventChatScreen(eventId: 'e1', eventTitle: 'Kariyer Günleri', clubName: 'Bilişim', debugMessages: <ChatMessage>[
        ChatMessage(id: 'm1', text: 'Merhaba', createdAtMs: DateTime(2026, 12, 7, 10).millisecondsSinceEpoch, editedAtMs: 1),
        const ChatMessage(id: 'm2', text: '', createdAtMs: 0, deleted: true),
      ]),
    ));
    await tester.pump();
    expect(find.text('Merhaba'), findsOneWidget);
    expect(find.textContaining('düzenlendi'), findsOneWidget);
    expect(find.text('Bu mesaj silindi.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('giriş satırı anahtar kapalıyken görünmez', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: EventChatEntry(eventId: 'e1', eventTitle: 't', clubName: 'c', debugOn: false))));
    expect(find.byKey(const Key('chatEntry')), findsNothing);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: EventChatEntry(key: Key('on'), eventId: 'e1', eventTitle: 't', clubName: 'c', debugOn: true))));
    expect(find.byKey(const Key('chatEntry')), findsOneWidget);
  });
}
