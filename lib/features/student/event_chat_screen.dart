/// İP-SOH-2 (mobil): etkinlik sohbet grubu — katılımcı için yalnız okunur.
///
/// Organizatör web'den yazar (sohbet.html); burada kayıtlı katılımcı okur.
/// Anahtar: app_config/features.chat (okunamazsa kapalı).
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../domain/event_chat.dart';
import '../../l10n/app_strings.dart';
import '../../services/firebase_refs.dart';

class EventChatService {
  const EventChatService({this.db});
  final FirebaseFirestore? db;
  FirebaseFirestore get _db => db ?? fbDb;

  Future<bool> chatOn() async {
    try {
      final Snap s = await _db.collection('app_config').doc('features').get();
      return s.data()?['chat'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Son 100 mesaj, eskiden yeniye.
  Stream<List<ChatMessage>> watch(String eventId) => _db
      .collection('event_chat_messages')
      .where('eventId', isEqualTo: eventId)
      .orderBy('createdAtMs', descending: true)
      .limit(100)
      .snapshots()
      .map((QuerySnapshot<Map<String, dynamic>> s) => <ChatMessage>[
            for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs.reversed) ChatMessage.fromMap(d.id, d.data()),
          ]);
}

/// Etkinlik ayrıntısındaki "Sohbet grubu" satırı (anahtar kapalıysa görünmez).
class EventChatEntry extends StatefulWidget {
  const EventChatEntry({super.key, required this.eventId, required this.eventTitle, required this.clubName, this.service, this.debugOn});
  final String eventId;
  final String eventTitle;
  final String clubName;
  final EventChatService? service;
  final bool? debugOn;

  @override
  State<EventChatEntry> createState() => _EventChatEntryState();
}

class _EventChatEntryState extends State<EventChatEntry> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    if (widget.debugOn != null) {
      _on = widget.debugOn!;
    } else {
      (widget.service ?? const EventChatService()).chatOn().then((bool v) {
        if (mounted) setState(() => _on = v);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_on) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          key: const Key('chatEntry'),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: context.hairline)),
          leading: const Icon(Icons.forum_outlined, color: BrandColors.red),
          title: Text(context.t('chat.open'), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(context.t('chat.openHint')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => EventChatScreen(eventId: widget.eventId, eventTitle: widget.eventTitle, clubName: widget.clubName, service: widget.service),
          )),
        ),
      ),
    );
  }
}

class EventChatScreen extends StatelessWidget {
  const EventChatScreen({super.key, required this.eventId, required this.eventTitle, required this.clubName, this.service, this.debugMessages});
  final String eventId;
  final String eventTitle;
  final String clubName;
  final EventChatService? service;
  final List<ChatMessage>? debugMessages;

  @override
  Widget build(BuildContext context) {
    final Stream<List<ChatMessage>> stream = debugMessages != null
        ? Stream<List<ChatMessage>>.value(debugMessages!)
        : (service ?? const EventChatService()).watch(eventId);
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(eventTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (clubName.isNotEmpty) Text(clubName, style: TextStyle(fontSize: 13, color: context.inkMuted)),
        ]),
      ),
      body: StreamBuilder<List<ChatMessage>>(
        stream: stream,
        initialData: debugMessages,
        builder: (BuildContext context, AsyncSnapshot<List<ChatMessage>> snap) {
          if (snap.hasError) {
            return _Center(text: context.t('chat.notRegistered'));
          }
          final List<ChatMessage>? list = snap.data;
          if (list == null) return const Center(child: CircularProgressIndicator());
          if (list.isEmpty) return _Center(text: context.t('chat.empty'));
          return ListView.separated(
            key: const Key('chatList'),
            reverse: true,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (BuildContext context, int i) => _Bubble(m: list[list.length - 1 - i], fallbackName: clubName),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: Text(context.t('chat.readOnlyNote'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
        ),
      ),
    );
  }
}

class _Center extends StatelessWidget {
  const _Center({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.inkMuted, height: 1.4)),
        ),
      );
}

String _when(int ms) {
  final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
  final DateTime n = DateTime.now();
  final String hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (d.year == n.year && d.month == n.month && d.day == n.day) return hm;
  return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')} $hm';
}

Future<void> _open(String url) async {
  final Uri? u = Uri.tryParse(url);
  if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.m, required this.fallbackName});
  final ChatMessage m;
  final String fallbackName;

  @override
  Widget build(BuildContext context) {
    if (m.deleted) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: context.hairline)),
          child: Text(context.t(m.deletedByAdmin ? 'chat.deletedByAdmin' : 'chat.deleted'),
              style: TextStyle(fontStyle: FontStyle.italic, color: context.inkMuted)),
        ),
      );
    }
    final double maxW = MediaQuery.sizeOf(context).width * 0.84;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Container(
          key: Key('chatMsg-${m.id}'),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(color: context.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.hairline)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(m.byName.isEmpty ? fallbackName : m.byName,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BrandColors.red)),
            for (final ChatMedia x in m.media)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: x.isVideo
                    ? OutlinedButton.icon(
                        onPressed: () => _open(x.url),
                        icon: const Icon(Icons.play_circle_outline),
                        label: Text(context.t('chat.openVideo')),
                      )
                    : GestureDetector(
                        onTap: () => _open(x.url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CachedNetworkImage(
                            imageUrl: x.url,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => AspectRatio(
                              aspectRatio: x.w > 0 && x.h > 0 ? x.w / x.h : 4 / 3,
                              child: ColoredBox(color: context.hairline),
                            ),
                            errorWidget: (_, _, _) => const SizedBox(height: 60, child: Icon(Icons.broken_image_outlined)),
                          ),
                        ),
                      ),
              ),
            if (m.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text.rich(TextSpan(children: <InlineSpan>[
                  for (final ({String text, bool link}) p in splitLinks(m.text))
                    p.link
                        ? TextSpan(
                            text: p.text,
                            style: const TextStyle(color: BrandColors.red, decoration: TextDecoration.underline),
                            recognizer: TapGestureRecognizer()..onTap = () => _open(p.text),
                          )
                        : TextSpan(text: p.text),
                ]), style: const TextStyle(fontSize: 15.5, height: 1.4)),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${m.edited ? '${context.t('chat.edited')}  ' : ''}${_when(m.createdAtMs)}',
                  style: TextStyle(fontSize: 12, color: context.inkMuted),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
