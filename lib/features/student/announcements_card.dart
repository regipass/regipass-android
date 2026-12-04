/// İP-M2 (Mobil 2): Randevularım › etkinlik detayında "Duyurular".
/// Web: js/modules/announcements/announcement-feed.js + announcement-view.js.
/// Yalnız kayıtlı katılımcı görür (kurallar). Okur, emoji tepkisi verir (kişi
/// başı tek, değiştirilebilir, aynısına basınca geri alınır). Kart açılınca okundu sayılır.
/// Duyuru YAZMAK mobilde yok (organizatör işi, web'de).
library;

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../domain/announcements.dart';
import '../../l10n/app_strings.dart';
import '../../services/event_announcement_service.dart';

/// Emoji yazı tipi yedeği (cihazda sistem emojisi zaten var; testte Noto).
const List<String> kEmojiFallback = <String>['NotoColorEmoji', 'Apple Color Emoji'];

class AnnouncementsCard extends StatefulWidget {
  const AnnouncementsCard({
    super.key,
    required this.eventId,
    required this.uid,
    this.eventEndMs = 0,
    this.service,
    this.onUnreadChanged,
    this.debugItems,
    this.debugMine = const <String, String>{},
    this.debugLastRead = 0,
  });

  final String eventId;
  final String uid;
  final int eventEndMs;
  final EventAnnouncementService? service;
  final ValueChanged<int>? onUnreadChanged;

  /// Yalnız test / ekran görüntüsü.
  final List<EventAnnouncement>? debugItems;
  final Map<String, String> debugMine;
  final int debugLastRead;

  @override
  State<AnnouncementsCard> createState() => _AnnouncementsCardState();
}

class _AnnouncementsCardState extends State<AnnouncementsCard> {
  late final EventAnnouncementService _service = widget.service ?? EventAnnouncementService();
  StreamSubscription<List<EventAnnouncement>>? _sub;
  List<EventAnnouncement>? _items;
  final Map<String, String?> _mine = <String, String?>{};
  final Map<String, List<Map<String, Object?>>> _shards = <String, List<Map<String, Object?>>>{};
  final Map<String, Map<String, int>> _totals = <String, Map<String, int>>{};
  bool _sharded = false;
  int _lastRead = 0;
  int _markedAt = 0;
  bool _first = true;
  String? _busy;
  String _error = '';

  @override
  void initState() {
    super.initState();
    if (widget.debugItems != null) {
      _items = widget.debugItems;
      _mine.addAll(widget.debugMine);
      _lastRead = widget.debugLastRead;
    } else {
      _start();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final ({bool on, bool sharded}) f = await _service.flags();
    if (!f.on || !mounted) return;
    _sharded = f.sharded;
    _lastRead = await _service.myLastRead(widget.eventId, widget.uid);
    _sub = _service.watchPublished(widget.eventId).listen((List<EventAnnouncement> list) async {
      await Future.wait(<Future<void>>[
        for (final EventAnnouncement a in list.where((EventAnnouncement a) => !_mine.containsKey(a.id)))
          _service.myReaction(widget.eventId, a.id, widget.uid).then((String? r) => _mine[a.id] = r),
        if (_sharded)
          for (final EventAnnouncement a in list.where((EventAnnouncement a) => !_shards.containsKey(a.id) && !a.reactionsOff))
            _service.shards(widget.eventId, a.id).then((List<Map<String, Object?>> s) => _shards[a.id] = s),
      ]);
      if (!mounted) return;
      setState(() => _items = list);
      // Açık kartta gelen yeni duyuru da okunmuş sayılır; rozet ilk çizimden sonra söner.
      if (_first) {
        _first = false;
        Future<void>.delayed(const Duration(milliseconds: 1200), _markRead);
      } else {
        _markRead();
      }
    }, onError: (_) {
      if (mounted) setState(() => _items = null);
    });
  }

  Future<void> _markRead() async {
    final List<EventAnnouncement> items = _items ?? const <EventAnnouncement>[];
    final int newest = items.fold<int>(0, (int m, EventAnnouncement a) => a.publishedAtMs > m ? a.publishedAtMs : m);
    if (newest == 0 || newest <= _markedAt) return;
    _markedAt = newest;
    try {
      await _service.markRead(widget.eventId);
      widget.onUnreadChanged?.call(0);
    } catch (_) {
      // yoksay
    }
  }

  EventAnnouncement _withCounts(EventAnnouncement a) {
    final Map<String, int>? total = _totals[a.id];
    if (total != null) return a.withCounts(total);
    final List<Map<String, Object?>>? sh = _shards[a.id];
    if (sh != null) return a.withCounts(mergeReactionCounts(a.reactionCounts, sh));
    return a;
  }

  Future<void> _react(EventAnnouncement a, String r) async {
    if (_busy != null || widget.debugItems != null) return;
    final String? next = _mine[a.id] == r ? null : r;
    setState(() {
      _busy = a.id;
      _error = '';
    });
    try {
      final ({String? reaction, Map<String, int>? counts}) res = await _service.react(widget.eventId, a.id, next);
      _mine[a.id] = res.reaction;
      if (res.counts != null) _totals[a.id] = res.counts!;
    } on AnnouncementCallError catch (e) {
      if (e.reason != 'too-fast' && mounted) setState(() => _error = context.t(announcementErrorKey(e.reason)));
    } catch (_) {
      if (mounted) setState(() => _error = context.t('ann.err.generic'));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _open(String url) async {
    final Uri? u = Uri.tryParse(url);
    if (u == null || !(u.scheme == 'https' || u.scheme == 'http')) return;
    await launchUrl(u, mode: LaunchMode.externalApplication);
  }

  String _when(int ms) {
    if (ms <= 0) return '';
    return DateFormat('d MMM HH:mm', context.lang == 'en' ? 'en_GB' : 'tr_TR').format(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  @override
  Widget build(BuildContext context) {
    final List<EventAnnouncement>? raw = _items;
    if (raw == null) return const SizedBox.shrink();
    final List<EventAnnouncement> list = sortAnnouncementFeed(raw).map(_withCounts).toList();
    final int unread = announcementUnreadCount(list, _lastRead);
    final bool canReact = announcementCanReact(widget.eventEndMs, DateTime.now().millisecondsSinceEpoch);
    return Container(
      key: const Key('announcementsCard'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: context.inkMuted.withValues(alpha: 0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Row(children: <Widget>[
          Expanded(child: Text(context.t('ann.title'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
          if (unread > 0) _pill(context.t('ann.badge.new', <String, Object?>{'n': '$unread'}), BrandColors.red),
        ]),
        if (list.isEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(context.t('ann.empty.participant'), style: TextStyle(color: context.inkMuted, height: 1.4))),
        for (final EventAnnouncement a in list) _card(a, unread: a.publishedAtMs > _lastRead, canReact: canReact),
        if (_error.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error, style: const TextStyle(color: BrandColors.danger, fontWeight: FontWeight.w600))),
        if (!canReact)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(context.t('ann.readOnly'), style: TextStyle(fontSize: 12.5, color: context.inkMuted))),
      ]),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      );

  static const Map<String, IconData> _kindIcons = <String, IconData>{
    'text': Icons.chat_bubble_outline,
    'image': Icons.image_outlined,
    'file': Icons.picture_as_pdf_outlined,
    'location': Icons.place_outlined,
    'schedule': Icons.update,
  };

  Widget _card(EventAnnouncement a, {required bool unread, required bool canReact}) {
    final String mine = _mine[a.id] ?? '';
    return Container(
      key: Key('ann-${a.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: a.kind == 'schedule' ? const Color(0xFFFFF7E6) : (unread ? BrandColors.red.withValues(alpha: 0.03) : null),
        border: Border.all(color: unread ? BrandColors.red.withValues(alpha: 0.45) : context.inkMuted.withValues(alpha: 0.2)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          CircleAvatar(
            radius: 16,
            backgroundColor: BrandColors.red.withValues(alpha: 0.1),
            child: Icon(_kindIcons[a.kind] ?? Icons.campaign_outlined, size: 17, color: BrandColors.red),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
              Text(a.clubName.isEmpty ? context.t('ann.organizer') : a.clubName, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                '${_when(a.publishedAtMs)}${a.editedAtMs > 0 ? ' · ${context.t('ann.edited')}' : ''}',
                style: TextStyle(fontSize: 12, color: context.inkMuted),
              ),
            ]),
          ),
          if (a.pinned)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                const Icon(Icons.push_pin, size: 14, color: Color(0xFF8A5300)),
                const SizedBox(width: 3),
                Text(context.t('ann.pinned'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF8A5300))),
              ]),
            ),
          if (unread) Padding(padding: const EdgeInsets.only(left: 6, top: 4), child: Container(width: 9, height: 9, decoration: const BoxDecoration(color: BrandColors.red, shape: BoxShape.circle))),
        ]),
        const SizedBox(height: 8),
        ..._body(a),
        if (!a.reactionsOff) ...<Widget>[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
            for (final ({String id, String emoji}) r in kAnnouncementReactions) _reaction(a, r, mine == r.id, canReact),
          ]),
        ],
      ]),
    );
  }

  Widget _reaction(EventAnnouncement a, ({String id, String emoji}) r, bool selected, bool canReact) {
    final int n = a.reactionCounts[r.id] ?? 0;
    return Semantics(
      button: true,
      selected: selected,
      label: context.t('ann.react.${r.id}'),
      child: InkWell(
        key: Key('react-${a.id}-${r.id}'),
        borderRadius: BorderRadius.circular(99),
        onTap: canReact && _busy == null ? () => _react(a, r.id) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            color: selected ? BrandColors.red.withValues(alpha: 0.12) : null,
            border: Border.all(color: selected ? BrandColors.red : context.inkMuted.withValues(alpha: 0.25)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Text(r.emoji, style: const TextStyle(fontSize: 15, fontFamilyFallback: kEmojiFallback)),
            if (n > 0) ...<Widget>[
              const SizedBox(width: 4),
              Text('$n', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: selected ? BrandColors.red : context.inkMuted)),
            ],
          ]),
        ),
      ),
    );
  }

  List<Widget> _body(EventAnnouncement a) {
    final List<Widget> out = <Widget>[];
    if (a.kind == 'schedule' && a.after != null) {
      final String before = a.before?.line ?? '';
      out.add(Container(
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(context.t('ann.change.title'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF8A5300))),
          const SizedBox(height: 4),
          if (before.isNotEmpty)
            Text.rich(TextSpan(children: <InlineSpan>[
              TextSpan(text: '${context.t('ann.change.old')}: ', style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
              TextSpan(text: before, style: TextStyle(fontSize: 13, color: context.inkMuted, decoration: TextDecoration.lineThrough)),
            ])),
          Text.rich(TextSpan(children: <InlineSpan>[
            TextSpan(text: '${context.t('ann.change.new')}: ', style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
            TextSpan(text: a.after!.line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          ])),
        ]),
      ));
    }
    if (a.text.isNotEmpty) out.add(_linkText(a.text));
    if (a.kind == 'image' && a.imageUrl.isNotEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: GestureDetector(
          onTap: () => _open(a.imageUrl),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: AspectRatio(
              aspectRatio: a.imageWidth > 0 && a.imageHeight > 0 ? a.imageWidth / a.imageHeight : 4 / 3,
              child: CachedNetworkImage(imageUrl: a.imageUrl, fit: BoxFit.cover, errorWidget: (_, _, _) => ColoredBox(color: context.inkMuted.withValues(alpha: 0.1))),
            ),
          ),
        ),
      ));
    }
    if (a.kind == 'file' && a.fileUrl.isNotEmpty) {
      out.add(_linkRow(
        icon: Icons.picture_as_pdf_outlined,
        title: a.fileName.isEmpty ? 'dosya.pdf' : a.fileName,
        subtitle: '${a.fileSizeText} · ${context.t('ann.file.open')}',
        onTap: () => _open(a.fileUrl),
      ));
    }
    if (a.kind == 'location' && a.address.isNotEmpty) {
      out.add(_linkRow(icon: Icons.place_outlined, title: a.address, subtitle: context.t('ann.location.open'), onTap: () => _open(a.mapUrl)));
    }
    return out;
  }

  Widget _linkRow({required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: context.inkMuted.withValues(alpha: 0.25))),
            child: Row(children: <Widget>[
              Icon(icon, color: BrandColors.red),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: context.inkMuted)),
                ]),
              ),
              Icon(Icons.open_in_new, size: 16, color: context.inkMuted),
            ]),
          ),
        ),
      );

  Widget _linkText(String text) {
    final List<({int start, int end})> links = announcementLinks(text);
    if (links.isEmpty) return Text(text, style: const TextStyle(fontSize: 14.5, height: 1.45));
    final List<InlineSpan> spans = <InlineSpan>[];
    int i = 0;
    for (final ({int start, int end}) l in links) {
      if (l.start > i) spans.add(TextSpan(text: text.substring(i, l.start)));
      final String url = text.substring(l.start, l.end);
      spans.add(TextSpan(
        text: url,
        style: const TextStyle(color: BrandColors.info, decoration: TextDecoration.underline),
        recognizer: TapGestureRecognizer()..onTap = () => _open(url),
      ));
      i = l.end;
    }
    if (i < text.length) spans.add(TextSpan(text: text.substring(i)));
    return Text.rich(TextSpan(style: const TextStyle(fontSize: 14.5, height: 1.45), children: spans));
  }
}
