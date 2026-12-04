// İP-M1 (Mobil 1): atölye seçimi kuralları — web workshop-rules.js ile aynı kararlar.
import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/domain/workshops.dart';

const int now = 1796400000000;
const int h = 3600000;

Map<String, dynamic> cfg({int? maxPicks = 2, bool waitlist = true, bool blockOverlap = true, int? opens, int? closes}) => <String, dynamic>{
      'settings': <String, dynamic>{
        'maxPicks': maxPicks,
        'waitlist': waitlist,
        'blockOverlap': blockOverlap,
        'maxWaits': 2,
        'opensAtMs': opens,
        'closesAtMs': closes,
      },
      'workshops': <Map<String, dynamic>>[
        <String, dynamic>{'id': 'a', 'title': 'Kodlama', 'capacity': 10, 'startMs': now + h, 'endMs': now + 2 * h},
        <String, dynamic>{'id': 'b', 'title': 'Tasarım', 'capacity': 5, 'startMs': now + h, 'endMs': now + 2 * h},
        <String, dynamic>{'id': 'c', 'title': 'Pazarlama', 'capacity': 3, 'startMs': now + 3 * h, 'endMs': now + 4 * h},
      ],
    };

void main() {
  test('paket izni: damga varsa damga, yoksa paket listesi, paketsiz açık', () {
    expect(workshopsAllowed(<String, dynamic>{'planFeatures': <String, dynamic>{'workshops': false}, 'planTier': 'pro'}), isFalse);
    expect(workshopsAllowed(<String, dynamic>{'planTier': 'starter'}), isFalse);
    expect(workshopsAllowed(<String, dynamic>{'planTier': 'event_plus'}), isTrue);
    expect(workshopsAllowed(<String, dynamic>{}), isTrue);
  });

  test('seçim penceresi', () {
    expect(windowState(<String, dynamic>{'opensAtMs': now + 1}, now), 'not-open');
    expect(windowState(<String, dynamic>{'closesAtMs': now}, now), 'closed');
    expect(windowState(<String, dynamic>{}, now), 'open');
  });

  test('boş seçim: her atölyede Seç; özet hakkı gösterir', () {
    final WorkshopView v = participantView(cfg(), <String, Map<String, dynamic>>{}, null, now);
    expect(v.cards.map((WorkshopCard c) => c.action).toList(), <String>['select', 'select', 'select']);
    expect(<Object?>[v.maxPicks, v.used, v.left, v.unlimited], <Object?>[2, 0, 2, false]);
  });

  test('seçilen atölye: Bırak; saati çakışan: Değiştir (takas); dolu: Bekleme listesi', () {
    final WorkshopView v = participantView(
      cfg(),
      <String, Map<String, dynamic>>{'c': <String, dynamic>{'taken': 3}},
      <String, dynamic>{'picks': <String, dynamic>{'a': <String, dynamic>{'atMs': 1}}},
      now,
    );
    expect(v.byId('a')!.action, 'release');
    expect(v.byId('b')!.action, 'swap');
    expect(v.byId('b')!.clashTitle, 'Kodlama');
    expect(v.byId('c')!.action, 'wait');
    expect(v.byId('c')!.isFull, isTrue);
  });

  test('hak doluysa yeni atölye takasla; bekleme hakkı biterse waitLimit', () {
    final WorkshopView full = participantView(
      cfg(maxPicks: 1),
      <String, Map<String, dynamic>>{},
      <String, dynamic>{'picks': <String, dynamic>{'c': <String, dynamic>{}}},
      now,
    );
    expect(full.byId('a')!.action, 'swap');
    final WorkshopView waits = participantView(
      cfg(),
      <String, Map<String, dynamic>>{
        'a': <String, dynamic>{'taken': 10},
        'b': <String, dynamic>{'taken': 5, 'seqs': <int>[7, 9]},
        'c': <String, dynamic>{'taken': 3},
      },
      <String, dynamic>{
        'waits': <String, dynamic>{
          'a': <String, dynamic>{'seq': 1},
          'b': <String, dynamic>{'seq': 9},
        },
      },
      now,
    );
    expect(waits.byId('b')!.action, 'leave');
    expect(waits.byId('b')!.position, 2);
    expect(waits.byId('c')!.action, 'waitLimit');
  });

  test('yoklaması alınmış atölye bırakılamaz; bekleme listesi kapalıysa Dolu', () {
    final WorkshopView v = participantView(
      cfg(waitlist: false),
      <String, Map<String, dynamic>>{'c': <String, dynamic>{'taken': 3}},
      <String, dynamic>{
        'picks': <String, dynamic>{'a': <String, dynamic>{}},
        'attended': <String, dynamic>{'a': <String, dynamic>{'atMs': 1}},
      },
      now,
    );
    expect(v.byId('a')!.action, 'none');
    expect(v.byId('a')!.attended, isTrue);
    expect(v.byId('c')!.action, 'full');
  });

  test('süreli hak: claim; hak doluysa claimSwap; süresi geçince none', () {
    final Map<String, dynamic> mine = <String, dynamic>{
      'offers': <String, dynamic>{'c': <String, dynamic>{'expiresAtMs': now + 5 * 60000}},
    };
    final WorkshopView v = participantView(cfg(), <String, Map<String, dynamic>>{}, mine, now);
    expect(v.byId('c')!.action, 'claim');
    expect(v.hasOffer, isTrue);
    expect(offerLeftText(v.byId('c')!.offer!.leftMs), '5:00');
    final WorkshopView swap = participantView(
      cfg(maxPicks: 1),
      <String, Map<String, dynamic>>{},
      <String, dynamic>{...mine, 'picks': <String, dynamic>{'a': <String, dynamic>{}}},
      now,
    );
    expect(swap.byId('c')!.action, 'claimSwap');
    final WorkshopView expired = participantView(cfg(), <String, Map<String, dynamic>>{}, mine, now + 6 * 60000);
    expect(expired.byId('c')!.action, 'none');
    expect(expired.byId('c')!.offer!.expired, isTrue);
  });

  test('pencere açılmadıysa ya da kapandıysa eylem yok', () {
    expect(participantView(cfg(opens: now + h), <String, Map<String, dynamic>>{}, null, now).cards.every((WorkshopCard c) => c.action == 'none'), isTrue);
    expect(participantView(cfg(closes: now - 1), <String, Map<String, dynamic>>{}, null, now).window, 'closed');
  });

  test('hata ve başarı anahtarları', () {
    expect(workshopErrorKey('limit'), 'ws.err.limit');
    expect(workshopErrorKey('x'), 'ws.err.generic');
    expect(workshopOkKey('select', 'waiting'), 'ws.ok.waitingAuto');
    expect(workshopOkKey('release', null), 'ws.ok.released');
    expect(workshopOkKey('wait', 'swapped'), 'ws.ok.swapped');
  });
}
