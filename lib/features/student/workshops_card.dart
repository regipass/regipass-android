/// İP-M1 (Mobil 1): bilet penceresinde "Atölyeler" — öğrenci atölye seçer, bırakır,
/// değiştirir (takas), bekleme listesine girer, süreli hakkını alır.
/// Web karşılığı: js/modules/workshops/workshop-participant.js (aynı kurallar, aynı metinler).
/// Anahtar app_config/features.workshops kapalıysa ya da etkinlikte atölye yoksa hiç görünmez.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../domain/workshops.dart';
import '../../l10n/app_strings.dart';
import '../../services/workshop_service.dart';

class WorkshopsCard extends StatefulWidget {
  const WorkshopsCard({
    super.key,
    required this.eventId,
    required this.uid,
    this.paymentPending = false,
    this.service,
    this.debugData,
    this.debugNowMs,
  });

  final String eventId;
  final String uid;
  final bool paymentPending;
  final WorkshopService? service;

  /// Yalnız test / ekran görüntüsü: canlı izleme yerine sabit veri.
  final WorkshopData? debugData;
  final int? debugNowMs;

  @override
  State<WorkshopsCard> createState() => _WorkshopsCardState();
}

class _WorkshopsCardState extends State<WorkshopsCard> {
  late final WorkshopService _service = widget.service ?? WorkshopService();
  StreamSubscription<WorkshopData>? _sub;
  Timer? _tick;
  WorkshopData? _data;
  String _busy = '';
  bool _queued = false;
  ({String text, String tone})? _message;

  /// Açık takas seçici: { wsId, mode: swap | waitSwap | claimSwap }.
  ({String wsId, String mode})? _chooser;
  String? _swapPick;

  int get _now => widget.debugNowMs ?? DateTime.now().millisecondsSinceEpoch;

  @override
  void initState() {
    super.initState();
    if (widget.debugData != null) {
      _data = widget.debugData;
    } else {
      _start();
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final WorkshopView? v = _view;
      if (mounted && v != null && (v.window == 'not-open' || v.hasOffer)) setState(() {});
    });
  }

  Future<void> _start() async {
    if (!await _service.flag() || !mounted) return;
    _sub = _service.watch(widget.eventId, widget.uid).listen((WorkshopData d) {
      if (mounted) setState(() => _data = d);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  WorkshopView? get _view => _data?.config == null ? null : participantView(_data!.config, _data!.live, _data!.mine, _now);

  String _hm(int ms) {
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _when(int ms) => DateFormat('d MMMM HH:mm', context.lang == 'en' ? 'en_GB' : 'tr_TR')
      .format(DateTime.fromMillisecondsSinceEpoch(ms));

  String _countdown(int target) {
    int s = ((target - _now) / 1000).floor();
    if (s < 0) s = 0;
    final int d = s ~/ 86400, hh = (s % 86400) ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    String p(int n) => n.toString().padLeft(2, '0');
    return d > 0 ? '$d ${context.t('ws.day')} ${p(hh)}:${p(m)}:${p(sec)}' : '${p(hh)}:${p(m)}:${p(sec)}';
  }

  Future<void> _run(String wsId, String action, {String? swapFrom, String okKey = 'ws.ok.selected'}) async {
    if (_busy.isNotEmpty) return;
    final Map<String, dynamic>? cfg = _data?.config;
    setState(() {
      _busy = wsId;
      _queued = true;
      _message = (text: context.t('ws.p.queuedMsg'), tone: 'queue');
    });
    try {
      final bool waitIfFull = action == 'select' && (cfg?['settings'] is Map ? (cfg!['settings'] as Map)['waitlist'] != false : true);
      final Map<String, dynamic> res = await _service.request(
        widget.eventId,
        widget.uid,
        action,
        wsId,
        swapFrom: swapFrom,
        waitIfFull: waitIfFull,
      );
      if (!mounted) return;
      final String title = _view?.byId(wsId)?.title ?? '';
      final String? result = res['result'] is String ? res['result'] as String : null;
      final String key = result == null ? okKey : workshopOkKey(action, result);
      setState(() {
        _message = (text: context.t(key, <String, Object?>{'title': title, 'n': '${res['position'] ?? ''}'}), tone: 'ok');
        _chooser = null;
      });
    } on WorkshopRequestError catch (e) {
      if (!mounted) return;
      final bool waitOn = cfg?['settings'] is Map ? (cfg!['settings'] as Map)['waitlist'] != false : true;
      String text;
      if (e.reason == 'full' && e.details['wait'] != null) {
        text = context.t('ws.err.fullNoWait');
      } else if (e.reason == 'full' && waitOn) {
        text = context.t('ws.err.fullTryWait');
      } else {
        text = context.t(workshopErrorKey(e.reason), <String, Object?>{'max': '${e.details['max'] ?? ''}', 'title': '${e.details['title'] ?? ''}'});
      }
      setState(() => _message = (text: text, tone: e.reason == 'full' ? 'warn' : 'error'));
    } catch (_) {
      if (mounted) setState(() => _message = (text: context.t('ws.err.generic'), tone: 'error'));
    } finally {
      if (mounted) {
        setState(() {
          _busy = '';
          _queued = false;
        });
      }
    }
  }

  void _openChooser(WorkshopCard c, String mode, WorkshopView v) {
    final Map<String, dynamic>? clash = mode == 'claimSwap' ? c.offer?.clash : null;
    String? pre;
    if (clash != null) {
      pre = '${clash['id']}';
    } else if (c.clashTitle != null) {
      for (final String id in v.swappableIds) {
        if (v.byId(id)?.title == c.clashTitle) pre = id;
      }
    }
    setState(() {
      _chooser = (wsId: c.id, mode: mode);
      _swapPick = pre ?? (v.swappableIds.isNotEmpty ? v.swappableIds.first : null);
      _message = null;
    });
  }

  // ── Parçalar ─────────────────────────────────────────────────────────────
  Color get _green => const Color(0xFF1F7A45);
  Color get _amber => const Color(0xFF8A5300);

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
      );

  Widget _summary(WorkshopView v) {
    final String text = v.unlimited
        ? context.t('ws.p.unlimited', <String, Object?>{'used': '${v.used}'})
        : context.t('ws.p.summary', <String, Object?>{'max': '${v.maxPicks}', 'used': '${v.used}', 'left': '${v.left}'});
    return Row(children: <Widget>[
      if (!v.unlimited)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Row(children: <Widget>[
            for (int i = 0; i < (v.maxPicks ?? 0).clamp(0, 10); i++)
              Container(
                width: 9,
                height: 9,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < v.used ? BrandColors.red : context.inkMuted.withValues(alpha: 0.25),
                ),
              ),
          ]),
        ),
      Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w600, color: v.full ? _amber : null))),
    ]);
  }

  Widget? _window(WorkshopView v) {
    if (v.window == 'not-open' && v.opensAtMs != null) {
      return Text.rich(TextSpan(children: <InlineSpan>[
        TextSpan(text: '${context.t('ws.p.opensAt', <String, Object?>{'when': _when(v.opensAtMs!)})} '),
        TextSpan(text: _countdown(v.opensAtMs!), style: const TextStyle(fontWeight: FontWeight.w800, fontFeatures: <FontFeature>[FontFeature.tabularFigures()])),
      ]), style: TextStyle(color: _amber));
    }
    if (v.window == 'closed') return Text(context.t('ws.p.closed'), style: TextStyle(color: context.inkMuted));
    if (v.closesAtMs != null) return Text(context.t('ws.p.closesAt', <String, Object?>{'when': _when(v.closesAtMs!)}), style: TextStyle(fontSize: 13, color: context.inkMuted));
    return null;
  }

  Widget _meter(WorkshopCard c) {
    final double pct = c.capacity > 0 ? (c.taken / c.capacity).clamp(0, 1).toDouble() : 0;
    final bool low = !c.isFull && c.left <= (c.capacity * 0.2).ceil().clamp(1, 1 << 30);
    final Color color = c.isFull ? BrandColors.red : low ? _amber : _green;
    final String label = c.isFull
        ? '${context.t('ws.p.full')}${c.waiting > 0 ? ' · ${context.t('ws.p.waitingCount', <String, Object?>{'n': '${c.waiting}'})}' : ''}'
        : context.t('ws.p.left', <String, Object?>{'cap': '${c.capacity}', 'left': '${c.left}'});
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: <Widget>[
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(value: pct, minHeight: 6, color: color, backgroundColor: color.withValues(alpha: 0.15)),
          ),
        ),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }

  Widget _actions(WorkshopCard c, WorkshopView v) {
    final bool busyHere = _busy == c.id;
    final bool disabled = _busy.isNotEmpty || widget.paymentPending;
    Widget btn(String label, VoidCallback onTap, {bool primary = true, bool soft = false}) {
      final String text = busyHere ? context.t(_queued ? 'ws.p.queued' : 'ws.p.working') : label;
      if (primary && !soft) return FilledButton(onPressed: disabled ? null : onTap, child: Text(text));
      return OutlinedButton(onPressed: disabled ? null : onTap, child: Text(text));
    }

    final List<Widget> out = <Widget>[];
    switch (c.action) {
      case 'claim':
        out.add(btn(context.t('ws.p.claim'), () => _run(c.id, 'claim', okKey: 'ws.ok.claimed')));
        if (!busyHere) out.add(btn(context.t('ws.p.decline'), () => _run(c.id, 'decline', okKey: 'ws.ok.declined'), primary: false));
      case 'claimSwap':
        out.add(btn(context.t('ws.p.claim'), () => _openChooser(c, 'claimSwap', v)));
        if (!busyHere) out.add(btn(context.t('ws.p.decline'), () => _run(c.id, 'decline', okKey: 'ws.ok.declined'), primary: false));
      case 'select':
        out.add(btn(context.t('ws.p.select'), () => _run(c.id, 'select', okKey: 'ws.ok.selected')));
      case 'swap':
        out.add(btn(context.t('ws.p.swap'), () => _openChooser(c, 'swap', v)));
      case 'wait':
        out.add(btn(context.t('ws.p.joinWait'), () => _run(c.id, 'wait', okKey: 'ws.ok.waiting'), soft: true));
      case 'waitSwap':
        out.add(btn(context.t('ws.p.joinWait'), () => _openChooser(c, 'waitSwap', v), soft: true));
      case 'release':
        out.add(btn(context.t('ws.p.release'), () => _run(c.id, 'release', okKey: 'ws.ok.released'), primary: false));
      case 'leave':
        out.add(btn(context.t('ws.p.leaveWait'), () => _run(c.id, 'leave', okKey: 'ws.ok.left'), primary: false));
      case 'waitLimit':
        out.add(Text(context.t('ws.p.waitLimit'), style: TextStyle(fontSize: 13, color: context.inkMuted)));
      case 'full':
        out.add(Text(context.t('ws.p.full'), style: TextStyle(fontSize: 13, color: context.inkMuted)));
    }
    if (out.isEmpty) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 8, runSpacing: 8, children: out));
  }

  Widget _chooserBox(WorkshopCard c, WorkshopView v) {
    final String mode = _chooser!.mode;
    final String q = mode == 'waitSwap'
        ? context.t('ws.p.swapLaterQ', <String, Object?>{'title': c.title})
        : context.t('ws.p.swapNowQ', <String, Object?>{'title': c.title});
    final String go = mode == 'swap' ? context.t('ws.p.swapNow') : mode == 'waitSwap' ? context.t('ws.p.joinWait') : context.t('ws.p.claim');
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: context.subtleFill, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Text(q, style: const TextStyle(fontWeight: FontWeight.w600)),
        RadioGroup<String>(
          groupValue: _swapPick,
          onChanged: (String? id) => setState(() => _swapPick = id),
          child: Column(children: <Widget>[
            for (final String id in v.swappableIds)
              if (v.byId(id) != null)
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: id,
                  title: Text(v.byId(id)!.title),
                  subtitle: v.byId(id)!.startMs != null ? Text(_hm(v.byId(id)!.startMs!)) : null,
                ),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: <Widget>[
          TextButton(onPressed: () => setState(() => _chooser = null), child: Text(context.t('common.cancel'))),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: _swapPick == null || _busy.isNotEmpty
                ? null
                : () => _run(c.id, mode == 'claimSwap' ? 'claim' : 'wait', swapFrom: _swapPick, okKey: 'ws.ok.swapped'),
            child: Text(_busy == c.id ? context.t(_queued ? 'ws.p.queued' : 'ws.p.working') : go),
          ),
        ]),
      ]),
    );
  }

  Widget _item(WorkshopCard c, WorkshopView v) {
    Widget? tag;
    String note = '';
    Widget? offerBox;
    if (c.offer != null) {
      tag = _pill('⏰ ${context.t('ws.p.offerTag')}', BrandColors.red);
      final WorkshopOffer o = c.offer!;
      if (o.expired) {
        offerBox = Padding(padding: const EdgeInsets.only(top: 8), child: Text(context.t('ws.p.offerExpired'), style: TextStyle(fontWeight: FontWeight.w700, color: context.inkMuted)));
      } else {
        final int left = (o.expiresAtMs - _now).clamp(0, 1 << 31);
        final double ratio = v.offerMinutes > 0 ? (left / (v.offerMinutes * 60000)).clamp(0, 1).toDouble() : 0;
        offerBox = Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: BrandColors.red.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
            Row(children: <Widget>[
              Expanded(child: Text(context.t('ws.p.offerTitle'), style: const TextStyle(fontWeight: FontWeight.w700))),
              Text('${context.t('ws.p.offerLeft')} ', style: TextStyle(fontSize: 12, color: context.inkMuted)),
              Text(offerLeftText(left), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, fontFeatures: <FontFeature>[FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: ratio, minHeight: 4, color: BrandColors.red, backgroundColor: BrandColors.red.withValues(alpha: 0.15)),
            const SizedBox(height: 6),
            Text(
              o.swapFromTitle.isNotEmpty
                  ? context.t('ws.p.offerSwap', <String, Object?>{'title': o.swapFromTitle})
                  : context.t('ws.p.offerHelp', <String, Object?>{'time': _hm(o.expiresAtMs)}),
              style: TextStyle(fontSize: 12.5, color: context.inkMuted),
            ),
          ]),
        );
      }
    } else if (c.picked) {
      tag = _pill('✓ ${context.t(c.attended ? 'ws.p.attended' : 'ws.p.picked')}', _green);
    } else if (c.isWaiting) {
      tag = _pill('⏳ ${c.position != null ? context.t('ws.p.position', <String, Object?>{'n': '${c.position}'}) : context.t('ws.p.inWait')}', _amber);
      if (c.swapFromTitle.isNotEmpty) note = context.t('ws.p.swapNote', <String, Object?>{'title': c.swapFromTitle});
    } else if (c.clashTitle != null && c.action != 'none') {
      note = context.t('ws.p.clash', <String, Object?>{'title': c.clashTitle});
    }
    final List<(IconData, String)> meta = <(IconData, String)>[
      if (c.startMs != null && c.endMs != null) (Icons.schedule, '${_hm(c.startMs!)}–${_hm(c.endMs!)}'),
      if (c.place.isNotEmpty) (Icons.place_outlined, c.place),
      if (c.instructor.isNotEmpty) (Icons.person_outline, c.instructor),
    ];
    final bool highlight = c.picked || (c.offer != null && !c.offer!.expired);
    return Container(
      key: Key('ws-${c.id}'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlight ? (c.picked ? _green : BrandColors.red).withValues(alpha: 0.5) : context.inkMuted.withValues(alpha: 0.2)),
        color: c.picked ? _green.withValues(alpha: 0.04) : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Expanded(child: Text(c.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
          if (tag != null) ...<Widget>[const SizedBox(width: 8), tag],
        ]),
        if (meta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(spacing: 10, runSpacing: 2, children: <Widget>[
              for (final (IconData, String) m in meta)
                Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
                  Icon(m.$1, size: 14, color: context.inkMuted),
                  const SizedBox(width: 3),
                  Text(m.$2, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
                ]),
            ]),
          ),
        if (c.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(c.description, style: const TextStyle(fontSize: 13.5))),
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note, style: TextStyle(fontSize: 12.5, color: _amber))),
        ?offerBox,
        _meter(c),
        if (_chooser != null && _chooser!.wsId == c.id) _chooserBox(c, v) else _actions(c, v),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final WorkshopView? v = _view;
    if (v == null || v.cards.isEmpty) return const SizedBox.shrink();
    final Map<String, dynamic> settings = _data!.config!['settings'] is Map ? Map<String, dynamic>.from(_data!.config!['settings'] as Map) : <String, dynamic>{};
    final bool waitOff = settings['waitlist'] == false;
    final Widget? win = _window(v);
    final ({String text, String tone})? m = _message;
    final Color msgColor = switch (m?.tone) { 'ok' => _green, 'warn' => _amber, 'error' => BrandColors.red, _ => context.inkMuted };
    return Container(
      key: const Key('workshopsCard'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: context.inkMuted.withValues(alpha: 0.25))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Text(context.t('ws.title'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (widget.paymentPending) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(context.t('ws.err.payment-pending'), style: TextStyle(color: _amber))),
        _summary(v),
        if (win != null) Padding(padding: const EdgeInsets.only(top: 6), child: win),
        if (m != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: <Widget>[
              if (m.tone == 'queue') const Padding(padding: EdgeInsets.only(right: 8), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))),
              Expanded(child: Text(m.text, key: const Key('wsMessage'), style: TextStyle(fontWeight: FontWeight.w600, color: msgColor))),
            ]),
          ),
        for (final WorkshopCard c in v.cards) _item(c, v),
        const SizedBox(height: 10),
        Text(
          '${waitOff ? context.t('ws.p.hintNoWait') : v.offerMinutes > 0 ? context.t('ws.p.hintOffer', <String, Object?>{'n': '${v.offerMinutes}'}) : context.t('ws.p.hint')}'
          '${waitOff ? '' : ' ${context.t('ws.p.hintCutoff')}'}',
          style: TextStyle(fontSize: 12.5, color: context.inkMuted),
        ),
      ]),
    );
  }
}
