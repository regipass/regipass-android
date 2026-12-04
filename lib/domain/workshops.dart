/// İP-M1 (Mobil 1): atölye seçimi — saf kurallar.
/// Web karşılığı: js/modules/workshops/workshop-rules.js (participantView, offerState,
/// windowState, workshopsAllowed, offerLeftText, workshopErrorKey). Asıl denetim
/// sunucuda (functions/workshops.js); burası yalnız ekranda doğru düğmeyi göstermek için.
library;

/// functions/plans.js#NEW_FEATURE_DEFAULTS ile aynı: atölye seçimi bu paketlerde açık.
const List<String> kWorkshopTiers = <String>['pro', 'campus', 'event_plus', 'event_premium', 'event_kongre'];

/// Etkinliğin paketi atölye seçimine izin veriyor mu (damga → paket; damgasız açık).
bool workshopsAllowed(Map<String, dynamic>? event) {
  final Object? pf = event?['planFeatures'];
  if (pf is Map && pf['workshops'] is bool) return pf['workshops'] as bool;
  final Object? tier = event?['planTier'];
  if (tier == null || '$tier'.isEmpty) return true;
  return kWorkshopTiers.contains('$tier');
}

/// Seçim penceresi: 'open' | 'not-open' | 'closed'.
String windowState(Map<String, dynamic>? settings, int nowMs) {
  final int? opens = _int(settings?['opensAtMs']);
  final int? closes = _int(settings?['closesAtMs']);
  if (opens != null && opens > 0 && nowMs < opens) return 'not-open';
  if (closes != null && closes > 0 && nowMs >= closes) return 'closed';
  return 'open';
}

int? _int(Object? v) => v is num ? v.toInt() : null;
Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? <Map<String, dynamic>>[for (final Object? x in v) if (x is Map) Map<String, dynamic>.from(x)] : <Map<String, dynamic>>[];

bool _overlaps(Map<String, dynamic>? a, Map<String, dynamic>? b) {
  if (a == null || b == null || a['id'] == b['id']) return false;
  final int? as = _int(a['startMs']), ae = _int(a['endMs']), bs = _int(b['startMs']), be = _int(b['endMs']);
  if (as == null || bs == null || ae == null || be == null) return false;
  return as < be && bs < ae;
}

/// Kişinin bir atölyedeki süreli hakkı (bekleme listesinden yer ayrıldı).
class WorkshopOffer {
  const WorkshopOffer({
    required this.expiresAtMs,
    required this.leftMs,
    required this.expired,
    required this.swapFrom,
    required this.swapFromTitle,
    required this.needsSwap,
    required this.canSwap,
    required this.clash,
  });
  final int expiresAtMs;
  final int leftMs;
  final bool expired;
  final String? swapFrom;
  final String swapFromTitle;
  final bool needsSwap;
  final bool canSwap;
  final Map<String, dynamic>? clash;
}

/// Ekrandaki atölye kartı.
class WorkshopCard {
  const WorkshopCard({
    required this.id,
    required this.title,
    required this.capacity,
    required this.startMs,
    required this.endMs,
    required this.place,
    required this.instructor,
    required this.description,
    required this.taken,
    required this.waiting,
    required this.left,
    required this.picked,
    required this.isWaiting,
    required this.position,
    required this.offer,
    required this.attended,
    required this.swapFrom,
    required this.swapFromTitle,
    required this.clashTitle,
    required this.action,
  });
  final String id;
  final String title;
  final int capacity;
  final int? startMs;
  final int? endMs;
  final String place;
  final String instructor;
  final String description;
  final int taken;
  final int waiting;
  final int left;
  final bool picked;
  final bool isWaiting;
  final int? position;
  final WorkshopOffer? offer;
  final bool attended;
  final String? swapFrom;
  final String swapFromTitle;
  final String? clashTitle;

  /// 'select' | 'swap' | 'wait' | 'waitSwap' | 'waitLimit' | 'release' | 'leave'
  /// | 'claim' | 'claimSwap' | 'full' | 'none'
  final String action;

  bool get isFull => left <= 0;
}

class WorkshopView {
  const WorkshopView({
    required this.maxPicks,
    required this.used,
    required this.left,
    required this.unlimited,
    required this.full,
    required this.window,
    required this.opensAtMs,
    required this.closesAtMs,
    required this.cards,
    required this.pickedIds,
    required this.swappableIds,
    required this.hasOffer,
    this.offerMinutes = 15,
  });
  final int? maxPicks;
  /// Süreli hakkın dakikası (0 → otomatik yerleşme; boş → 15).
  final int offerMinutes;
  final int used;
  final int? left;
  final bool unlimited;
  final bool full;
  final String window;
  final int? opensAtMs;
  final int? closesAtMs;
  final List<WorkshopCard> cards;
  final List<String> pickedIds;
  final List<String> swappableIds;
  final bool hasOffer;

  WorkshopCard? byId(String id) {
    for (final WorkshopCard c in cards) {
      if (c.id == id) return c;
    }
    return null;
  }
}

WorkshopOffer? _offerState(
  Map<String, dynamic>? o, {
  required Map<String, dynamic> picks,
  required List<String> pickedIds,
  required Map<String, dynamic> attended,
  required int? maxPicks,
  required bool unlimited,
  required List<Map<String, dynamic>> workshops,
  required Map<String, dynamic> settings,
  required Map<String, dynamic> w,
  required int nowMs,
}) {
  final int? expires = _int(o?['expiresAtMs']);
  if (o == null || expires == null || expires == 0) return null;
  Map<String, dynamic>? byId(String id) {
    for (final Map<String, dynamic> x in workshops) {
      if (x['id'] == id) return x;
    }
    return null;
  }

  final String? rawFrom = o['swapFrom'] is String ? o['swapFrom'] as String : null;
  final String? swapFrom = rawFrom != null && picks[rawFrom] != null && attended[rawFrom] == null ? rawFrom : null;
  final List<String> kept = pickedIds.where((String id) => id != swapFrom).toList();
  Map<String, dynamic>? clash;
  if (settings['blockOverlap'] != false) {
    for (final String id in kept) {
      if (_overlaps(w, byId(id))) {
        clash = byId(id);
        break;
      }
    }
  }
  final bool needsSwap = (!unlimited && kept.length >= (maxPicks ?? 0)) || clash != null;
  return WorkshopOffer(
    expiresAtMs: expires,
    leftMs: expires - nowMs < 0 ? 0 : expires - nowMs,
    expired: expires <= nowMs,
    swapFrom: swapFrom,
    swapFromTitle: swapFrom != null ? '${byId(swapFrom)?['title'] ?? ''}' : '',
    needsSwap: needsSwap,
    canSwap: pickedIds.any((String id) => attended[id] == null),
    clash: clash,
  );
}

/// Katılımcı ekranı için durum (web participantView ile aynı karar).
/// [config]: event_workshops/{eventId}; [live]: { wsId: { taken, waiting, offered, seqs|tokens } };
/// [mine]: workshop_picks/{eventId}_{uid} (yoksa null).
WorkshopView participantView(
  Map<String, dynamic>? config,
  Map<String, Map<String, dynamic>> live,
  Map<String, dynamic>? mine,
  int nowMs,
) {
  final Map<String, dynamic> s = _map(config?['settings']);
  final Map<String, dynamic> picks = _map(mine?['picks']);
  final Map<String, dynamic> waits = _map(mine?['waits']);
  final Map<String, dynamic> attended = _map(mine?['attended']);
  final Map<String, dynamic> offers = _map(mine?['offers']);
  final List<String> pickedIds = picks.keys.toList();
  final int? maxPicks = _int(s['maxPicks']);
  final bool unlimited = maxPicks == null;
  final int used = pickedIds.length;
  final bool full = !unlimited && used >= maxPicks;
  final String win = windowState(s, nowMs);
  final bool closedWait = config?['waitlistClosed'] == true || _int(_map(config?['jobs'])['closedAtMs']) != null;
  final List<Map<String, dynamic>> workshops = _maps(config?['workshops']);
  Map<String, dynamic>? byId(String id) {
    for (final Map<String, dynamic> x in workshops) {
      if (x['id'] == id) return x;
    }
    return null;
  }

  final int waitCount = waits.length;
  final int maxWaits = _int(s['maxWaits']) ?? 2;
  final List<String> swappable = pickedIds.where((String id) => attended[id] == null).toList();

  final List<WorkshopCard> cards = <WorkshopCard>[];
  for (final Map<String, dynamic> w in workshops) {
    final String id = '${w['id'] ?? ''}';
    final Map<String, dynamic> l = live[id] ?? const <String, dynamic>{};
    final int capacity = _int(w['capacity']) ?? 0;
    final int taken = (_int(l['taken']) ?? 0).clamp(0, 1 << 30);
    final int waiting = (_int(l['waiting']) ?? 0).clamp(0, 1 << 30);
    final int offered = (_int(l['offered']) ?? 0).clamp(0, 1 << 30);
    final int left = (capacity - taken - offered).clamp(0, 1 << 30);
    final bool picked = picks[id] != null;
    final Map<String, dynamic>? myWait = waits[id] is Map ? Map<String, dynamic>.from(waits[id] as Map) : null;
    int? position;
    if (myWait != null) {
      int i = -1;
      if (myWait['seq'] != null && l['seqs'] is List) {
        i = (l['seqs'] as List).indexOf(myWait['seq']);
      } else if (l['tokens'] is List) {
        i = (l['tokens'] as List).indexOf(myWait['token']);
      }
      position = i >= 0 ? i + 1 : null;
    }
    final WorkshopOffer? offer = _offerState(
      offers[id] is Map ? Map<String, dynamic>.from(offers[id] as Map) : null,
      picks: picks,
      pickedIds: pickedIds,
      attended: attended,
      maxPicks: maxPicks,
      unlimited: unlimited,
      workshops: workshops,
      settings: s,
      w: w,
      nowMs: nowMs,
    );
    Map<String, dynamic>? clash;
    if (s['blockOverlap'] != false && !picked) {
      for (final String pid in pickedIds) {
        if (_overlaps(w, byId(pid))) {
          clash = byId(pid);
          break;
        }
      }
    }
    String action = 'none';
    if (offer != null) {
      action = offer.expired ? 'none' : offer.needsSwap ? (offer.canSwap ? 'claimSwap' : 'none') : 'claim';
    } else if (win == 'open') {
      if (picked) {
        action = attended[id] != null ? 'none' : 'release';
      } else if (myWait != null) {
        action = 'leave';
      } else if ((full || clash != null) && swappable.isEmpty) {
        action = 'none';
      } else if (clash != null && attended[clash['id']] != null) {
        action = 'none';
      } else if (left > 0 && waiting == 0) {
        action = full || clash != null ? 'swap' : 'select';
      } else if (s['waitlist'] != false && !closedWait) {
        action = waitCount >= maxWaits ? 'waitLimit' : (full || clash != null ? 'waitSwap' : 'wait');
      } else {
        action = 'full';
      }
    }
    final String? swapFrom = myWait?['swapFrom'] is String ? myWait!['swapFrom'] as String : null;
    cards.add(WorkshopCard(
      id: id,
      title: '${w['title'] ?? ''}',
      capacity: capacity,
      startMs: _int(w['startMs']),
      endMs: _int(w['endMs']),
      place: '${w['place'] ?? ''}',
      instructor: '${w['instructor'] ?? ''}',
      description: '${w['description'] ?? ''}',
      taken: taken,
      waiting: waiting,
      left: left,
      picked: picked,
      isWaiting: myWait != null,
      position: position,
      offer: offer,
      attended: attended[id] != null,
      swapFrom: swapFrom,
      swapFromTitle: swapFrom != null ? '${byId(swapFrom)?['title'] ?? ''}' : '',
      clashTitle: clash != null ? '${clash['title'] ?? ''}' : null,
      action: action,
    ));
  }
  return WorkshopView(
    maxPicks: maxPicks,
    used: used,
    left: unlimited ? null : (maxPicks - used).clamp(0, 1 << 30),
    unlimited: unlimited,
    full: full,
    window: win,
    opensAtMs: _int(s['opensAtMs']),
    closesAtMs: _int(s['closesAtMs']),
    cards: cards,
    pickedIds: pickedIds,
    swappableIds: swappable,
    hasOffer: cards.any((WorkshopCard c) => c.offer != null && !c.offer!.expired),
    offerMinutes: _int(s['offerMinutes']) == 0 ? 0 : (_int(s['offerMinutes']) ?? 15),
  );
}

/// Kalan süre "12:05" (dakika:saniye).
String offerLeftText(int ms) {
  final int s = (ms / 1000).ceil().clamp(0, 1 << 30);
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

const List<String> _kErrors = <String>[
  'workshops-off', 'no-workshops', 'workshop-not-found', 'not-open', 'closed', 'not-registered', 'payment-pending',
  'limit', 'overlap', 'full', 'swap-required', 'wait-limit', 'waitlist-off', 'queue-full', 'workshops-required',
  'workshop-title-required', 'workshop-capacity-required', 'workshop-time-invalid', 'max-picks-invalid',
  'max-waits-invalid', 'window-invalid', 'workshop-not-empty', 'not-in-workshop', 'already', 'plan-feature',
  'event-cancelled', 'not-owner', 'not-allowed', 'cert-min-invalid', 'too-many-workshops', 'already-attended',
  'waitlist-closed', 'nudge-too-soon', 'ticket-not-found', 'no-offer', 'offer-expired', 'offer-minutes-invalid', 'queue-timeout',
];

/// Sunucu hata nedeni → çeviri anahtarı (web ws.err.*).
String workshopErrorKey(String? reason) => _kErrors.contains(reason ?? '') ? 'ws.err.$reason' : 'ws.err.generic';

/// Sunucu sonucu → başarı metni anahtarı (web workshop-participant.js#run ile aynı).
String workshopOkKey(String action, String? result) {
  switch (result) {
    case 'waiting':
      return action == 'select' ? 'ws.ok.waitingAuto' : 'ws.ok.waiting';
    case 'already-waiting':
      return 'ws.ok.waiting';
    case 'swapped':
      return 'ws.ok.swapped';
    case 'claimed':
      return 'ws.ok.claimed';
    case 'declined':
      return 'ws.ok.declined';
  }
  return switch (action) {
    'select' => 'ws.ok.selected',
    'wait' => 'ws.ok.waiting',
    'release' => 'ws.ok.released',
    'leave' => 'ws.ok.left',
    _ => 'ws.ok.selected',
  };
}
