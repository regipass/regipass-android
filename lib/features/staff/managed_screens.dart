/// İP-M1 (Mobil 1): görevli girişi + görevli ekranları.
///   ManagedLoginScreen   — gorevli-giris.html: kullanıcı adı (anaad@altad) + şifre ya da giriş QR'ı
///   ManagedHomeScreen    — gorevli.html: görevli olduğum etkinlikler, role göre okutma düğmeleri
///   StaffEventCard       — öğrenci görevlinin Profilim bölümünde de kullanılır
///   StaffTicketScanScreen — pasaport-okut / salon-okut / atolye-okut: katılımcı biletini okut
/// Kurallar ve metinler web ile aynı (js/modules/staff/managed-rules.js, *-scan.js).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../app/theme.dart';
import '../../domain/managed_staff.dart';
import '../../domain/regipass_qr.dart';
import '../../domain/routing.dart';
import '../../l10n/app_strings.dart';
import '../../services/firebase_refs.dart';
import '../../services/managed_staff_service.dart';
import '../../services/participant_scan_service.dart';
import '../../services/staff_service.dart';
import '../../state/providers.dart';
import '../auth/auth_actions.dart';
import '../shared/qr_scanner_view.dart';

/// app_config/public.managedStaff (girişsiz okunur; okunamazsa kapalı).
final FutureProvider<bool> managedStaffFlagProvider = FutureProvider<bool>((Ref ref) async {
  try {
    final Snap s = await fbDb.collection('app_config').doc('public').get();
    return s.data()?['managedStaff'] == true;
  } catch (_) {
    return false;
  }
});

// ═════════════════════════════════════════════════════════════════════════
// Giriş
// ═════════════════════════════════════════════════════════════════════════

class ManagedLoginScreen extends ConsumerStatefulWidget {
  const ManagedLoginScreen({super.key, this.service, this.initialToken});
  final ManagedStaffService? service;

  /// Kameranın açtığı gorevli-giris.html?t=… bağlantısından gelen jeton.
  final String? initialToken;

  @override
  ConsumerState<ManagedLoginScreen> createState() => _ManagedLoginScreenState();
}

class _ManagedLoginScreenState extends ConsumerState<ManagedLoginScreen> {
  late final ManagedStaffService _service = widget.service ?? ManagedStaffService();
  final TextEditingController _user = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String _error = '';

  @override
  void initState() {
    super.initState();
    final String? t = widget.initialToken;
    if (t != null && t.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _qrSignIn(t));
  }

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  String _errText(Object e) {
    if (e is ManagedSignInError) {
      if (e.reason == 'login-locked') {
        final int at = (e.details['retryAtMs'] as num?)?.toInt() ?? 0;
        final int min = at > 0 ? ((at - DateTime.now().millisecondsSinceEpoch) / 60000).ceil().clamp(1, 600) : 15;
        return context.t('mg.err.login-locked', <String, Object?>{'m': '$min'});
      }
      return context.t(managedErrorKey(e.reason));
    }
    return context.t('mg.err.generic');
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (parseManagedUsername(_user.text) == null) {
      setState(() => _error = context.t('mg.err.username-format'));
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await _service.signIn(_user.text, _pass.text);
      // Yönlendirme router'da: oturum açılınca görevli ekranına düşer.
    } catch (e) {
      if (mounted) setState(() => _error = _errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _qrSignIn(String token) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await _service.signInWithQr(token);
    } catch (e) {
      if (mounted) setState(() => _error = _errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scanQr() async {
    final String? raw = await Navigator.of(context).push<String>(MaterialPageRoute<String>(
      builder: (_) => _SingleQrScanScreen(title: context.t('m1.mg.scanLoginQr')),
    ));
    if (raw == null || !mounted) return;
    final RegipassQr qr = classifyRegipassQr(raw);
    if (qr.kind != RegipassQrKind.managedLogin) {
      setState(() => _error = context.t('mg.err.token-invalid'));
      return;
    }
    await _qrSignIn(qr.token);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.t('mg.login.title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: <Widget>[
            Text(context.t('mg.login.help'), style: TextStyle(fontSize: 14, height: 1.45, color: context.inkMuted)),
            const SizedBox(height: 18),
            TextField(
              key: const Key('mgUsername'),
              controller: _user,
              enabled: !_busy,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.none,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(labelText: context.t('mg.login.username'), hintText: 'kulup@kapi1', prefixIcon: const Icon(Icons.badge_outlined)),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('mgPassword'),
              controller: _pass,
              enabled: !_busy,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: context.t('mg.login.password'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off), onPressed: () => setState(() => _obscure = !_obscure)),
              ),
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error, key: const Key('mgError'), style: const TextStyle(color: BrandColors.danger, fontWeight: FontWeight.w600)),
              ),
            const SizedBox(height: 18),
            FilledButton(
              key: const Key('mgSubmit'),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(context.t('mg.login.submit')),
            ),
            const SizedBox(height: 18),
            Row(children: <Widget>[
              const Expanded(child: Divider()),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(context.t('m1.mg.or'), style: TextStyle(color: context.inkMuted))),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('mgQr'),
              onPressed: _busy ? null : _scanQr,
              icon: const Icon(Icons.qr_code_scanner),
              label: Text(context.t('m1.mg.qrLogin')),
            ),
            const SizedBox(height: 8),
            Text(context.t('m1.mg.qrHelp'), style: TextStyle(fontSize: 12.5, height: 1.4, color: context.inkMuted)),
            const SizedBox(height: 20),
            Text(context.t('mg.login.foot'), style: TextStyle(fontSize: 12.5, height: 1.4, color: context.inkMuted)),
          ],
        ),
      ),
    );
  }
}

/// Tek QR okuyup değerini döndüren sade tarayıcı (giriş QR'ı için).
class _SingleQrScanScreen extends StatefulWidget {
  const _SingleQrScanScreen({required this.title});
  final String title;
  @override
  State<_SingleQrScanScreen> createState() => _SingleQrScanScreenState();
}

class _SingleQrScanScreenState extends State<_SingleQrScanScreen> {
  final MobileScannerController _c = MobileScannerController(formats: <BarcodeFormat>[BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool _done = false;
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: QrScannerView(
          controller: _c,
          onDetect: (BarcodeCapture cap) {
            final String? raw = cap.barcodes.firstOrNull?.rawValue;
            if (raw == null || _done) return;
            _done = true;
            Navigator.of(context).pop(raw);
          },
        ),
      );
}

// ═════════════════════════════════════════════════════════════════════════
// Görevli olduğum etkinlikler
// ═════════════════════════════════════════════════════════════════════════

final FutureProvider<({List<StaffEvent> events, String? error})> managedEventsProvider =
    FutureProvider.autoDispose<({List<StaffEvent> events, String? error})>((Ref ref) async {
  if (ref.watch(currentUidProvider) == null) return (events: const <StaffEvent>[], error: null);
  try {
    return (events: await const StaffService().myStaffEvents(), error: null);
  } catch (e) {
    final String text = '$e';
    final String reason = text.contains('account-expired')
        ? 'account-expired'
        : text.contains('account-disabled')
            ? 'account-disabled'
            : 'generic';
    return (events: const <StaffEvent>[], error: reason);
  }
});

class ManagedHomeScreen extends ConsumerWidget {
  const ManagedHomeScreen({super.key, this.debugEvents});

  /// Yalnız test / ekran görüntüsü.
  final List<StaffEvent>? debugEvents;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Session session = ref.watch(sessionProvider);
    final ({List<StaffEvent> events, String? error})? data =
        debugEvents != null ? (events: debugEvents!, error: null) : ref.watch(managedEventsProvider).value;
    final String handle = session.staff.managedHandle;
    Widget body;
    if (session.staff.managedElsewhere) {
      body = _note(context, context.t('m1.mg.webOnly'));
    } else if (data == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (data.error == 'account-expired' || data.error == 'account-disabled') {
      final bool exp = data.error == 'account-expired';
      body = _note(context, context.t(exp ? 'mg.staff.expiredBody' : 'mg.staff.disabledBody'), title: context.t(exp ? 'mg.staff.expiredTitle' : 'mg.staff.disabledTitle'));
    } else if (data.events.isEmpty) {
      body = _note(context, context.t(data.error != null ? 'staff.page.error' : 'staff.page.empty'));
    } else {
      body = RefreshIndicator(
        onRefresh: () async => ref.invalidate(managedEventsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            Text(context.t('staff.page.help'), style: TextStyle(fontSize: 13, height: 1.4, color: context.inkMuted)),
            const SizedBox(height: 10),
            for (final StaffEvent e in data.events) StaffEventCard(event: e, managed: true),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(context.t('staff.page.heading'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (handle.isNotEmpty) Text(handle, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
        ]),
        actions: <Widget>[
          TextButton.icon(
            key: const Key('mgSignOut'),
            onPressed: () => logout(ref),
            icon: const Icon(Icons.logout, size: 18),
            label: Text(context.t('mg.staff.signOut')),
          ),
        ],
      ),
      body: SafeArea(child: body),
    );
  }

  Widget _note(BuildContext context, String text, {String? title}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(Icons.badge_outlined, size: 40, color: context.inkMuted),
            const SizedBox(height: 10),
            if (title != null) Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.inkMuted, height: 1.4)),
          ]),
        ),
      );
}

/// Bir görev kartı: rol, etkinlik ve role göre okutma düğmeleri (web staff-events.js).
class StaffEventCard extends StatelessWidget {
  const StaffEventCard({super.key, required this.event, this.managed = false});
  final StaffEvent event;

  /// true: yönetilen hesap (görevli rotaları); false: öğrenci görevli (öğrenci rotaları).
  final bool managed;

  String _day(int ms) {
    if (ms <= 0) return '';
    final DateTime d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';
  }

  String _scanRoute(StaffScanMode mode) => Uri(
        path: managed ? Routes.managedTicketScan : Routes.studentTicketScan,
        queryParameters: <String, String>{'eventId': event.eventId, 'mode': mode.name, 'role': event.role},
      ).toString();

  @override
  Widget build(BuildContext context) {
    final StaffEvent e = event;
    final StaffLinks l = roleLinks(e.role);
    final List<Widget> buttons = <Widget>[];
    void add(String label, IconData icon, VoidCallback onTap, {bool primary = false, Key? key}) {
      buttons.add(primary
          ? FilledButton.icon(key: key, onPressed: onTap, icon: Icon(icon, size: 18), label: Text(label))
          : OutlinedButton.icon(key: key, onPressed: onTap, icon: Icon(icon, size: 18), label: Text(label)));
    }

    if (!e.online) {
      if (l.door) {
        add(context.t('staff.scan'), Icons.qr_code_scanner, () => context.push(
              '${managed ? Routes.managedDoorScan : Routes.studentStaffScan}?eventId=${Uri.encodeComponent(e.eventId)}&clubId=${Uri.encodeComponent(e.clubId)}',
            ), primary: true, key: Key('staffDoor-${e.eventId}'));
      }
      if (e.passport && (l.passportStamp || l.passportReward)) {
        add(e.role == 'prize' ? context.t('mg.staff.rewardDesk') : context.t('passport.scan'), Icons.verified_outlined,
            () => context.push(_scanRoute(StaffScanMode.passport)), primary: e.role == 'stand' || e.role == 'prize', key: Key('staffPassport-${e.eventId}'));
      }
      if (e.halls && l.halls) add(context.t('hall.scan'), Icons.meeting_room_outlined, () => context.push(_scanRoute(StaffScanMode.hall)), key: Key('staffHall-${e.eventId}'));
      if (e.workshops && l.workshops) {
        add(context.t('ws.scan'), Icons.groups_outlined, () => context.push(_scanRoute(StaffScanMode.workshop)), primary: e.role == 'trainer', key: Key('staffWorkshop-${e.eventId}'));
      }
      // İP-M3: fiş okutma artık uygulamada.
      if (e.vouchers && l.vouchers) {
        add(context.t('voucher.scan'), Icons.local_activity_outlined, () => context.push(_scanRoute(StaffScanMode.voucher)), primary: e.role == 'voucher', key: Key('staffVoucher-${e.eventId}'));
      }
    }
    final bool webOnly = !e.online && l.standScreen && e.role == 'stand';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Text(context.t('staff.role.${e.role}'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BrandColors.red)),
          const SizedBox(height: 2),
          Text(e.title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            <String>[
              e.clubName,
              _day(e.eventDateAtMs),
              if (e.eventStartTime.isNotEmpty) e.eventStartTime,
              if (e.online) 'Online' else if (e.locationName.isNotEmpty) e.locationName,
            ].where((String x) => x.isNotEmpty).join(' · '),
            style: TextStyle(fontSize: 13, color: context.inkMuted),
          ),
          if (buttons.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: buttons),
          ],
          if (webOnly)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(context.t('m1.mg.webTools'), style: TextStyle(fontSize: 12.5, height: 1.4, color: context.inkMuted)),
            ),
        ]),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// Bilet okut: stant mührü / ödül masası, salon, atölye yoklaması
// ═════════════════════════════════════════════════════════════════════════

class StaffTicketScanScreen extends ConsumerStatefulWidget {
  const StaffTicketScanScreen({super.key, required this.eventId, required this.mode, this.role = 'gate', this.service, this.debugTargets});
  final String eventId;
  final StaffScanMode mode;
  final String role;
  final ManagedStaffService? service;

  /// Yalnız test / ekran görüntüsü: Firestore yerine seçenekler.
  final List<({String id, String name})>? debugTargets;

  @override
  ConsumerState<StaffTicketScanScreen> createState() => _StaffTicketScanScreenState();
}

class _StaffTicketScanScreenState extends ConsumerState<StaffTicketScanScreen> {
  late final ManagedStaffService _service = widget.service ?? ManagedStaffService();
  final MobileScannerController _controller = MobileScannerController(formats: <BarcodeFormat>[BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  final TextEditingController _code = TextEditingController();
  List<({String id, String name})> _targets = <({String id, String name})>[];
  String? _selected;
  bool _loading = true;
  bool _busy = false;
  String _lastRaw = '';
  int _lastRawAt = 0;
  ({String tone, String text, String name})? _result;
  final List<String> _recent = <String>[];

  @override
  void initState() {
    super.initState();
    if (widget.debugTargets != null) {
      _targets = widget.debugTargets!;
      _selected = _targets.isEmpty ? null : _targets.first.id;
      _loading = false;
    } else {
      _loadTargets();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadTargets() async {
    final List<({String id, String name})> out = <({String id, String name})>[];
    try {
      final String col = switch (widget.mode) { StaffScanMode.passport => 'event_passport', StaffScanMode.hall => 'event_halls', StaffScanMode.workshop => 'event_workshops', StaffScanMode.voucher => 'event_vouchers' };
      final Snap s = await fbDb.collection(col).doc(widget.eventId).get();
      final Map<String, dynamic> d = s.data() ?? <String, dynamic>{};
      final String listKey = switch (widget.mode) { StaffScanMode.passport => 'stops', StaffScanMode.hall => 'halls', StaffScanMode.workshop => 'workshops', StaffScanMode.voucher => 'types' };
      final Object? list = d[listKey];
      final List<String> scope = await _scope();
      if (list is List) {
        for (final Object? x in list) {
          if (x is! Map) continue;
          final String id = '${x['id'] ?? ''}';
          if (id.isEmpty || (scope.isNotEmpty && !scope.contains(id))) continue;
          final String label = '${x['name'] ?? x['title'] ?? id}';
          out.add((id: id, name: widget.mode == StaffScanMode.voucher ? '${voucherIcon('${x['icon'] ?? ''}')} $label' : label));
        }
      }
      final StaffLinks l = roleLinks(widget.role);
      if (widget.mode == StaffScanMode.passport) {
        if (!l.passportStamp) out.clear();
        if (l.passportReward && mounted) out.add((id: kRewardTarget, name: context.t('mg.staff.rewardDesk')));
      }
    } on FirebaseException catch (_) {
      // okunamazsa liste boş kalır
    }
    if (!mounted) return;
    setState(() {
      _targets = out;
      _selected = out.isEmpty ? null : out.first.id;
      _loading = false;
    });
  }

  /// Stant görevlisi / eğitmen kapsamı (myStaffEvents'ten).
  Future<List<String>> _scope() async {
    if (widget.mode == StaffScanMode.hall || widget.mode == StaffScanMode.voucher) return const <String>[];
    try {
      final List<StaffEvent> list = await const StaffService().myStaffEvents();
      final StaffEvent? me = list.where((StaffEvent e) => e.eventId == widget.eventId).firstOrNull;
      if (me == null) return const <String>[];
      return widget.mode == StaffScanMode.passport ? me.stops : me.workshopIds;
    } catch (_) {
      return const <String>[];
    }
  }

  String get _title => switch (widget.mode) {
        StaffScanMode.passport => widget.role == 'prize' ? context.t('mg.staff.rewardDesk') : context.t('passport.scan'),
        StaffScanMode.hall => context.t('hall.scan'),
        StaffScanMode.workshop => context.t('ws.scan'),
        StaffScanMode.voucher => context.t('voucher.scan'),
      };

  String _resultKey(String? r) => switch (widget.mode) {
        StaffScanMode.passport => passportResultKey(r),
        StaffScanMode.hall => hallResultKey(r),
        StaffScanMode.workshop => workshopScanResultKey(r),
        StaffScanMode.voucher => voucherResultKey(r),
      };
  String _tone(String? r) => switch (widget.mode) {
        StaffScanMode.passport => passportResultTone(r),
        StaffScanMode.hall => hallResultTone(r),
        StaffScanMode.workshop => workshopScanTone(r),
        StaffScanMode.voucher => voucherResultTone(r),
      };

  void _showResult(String? result, {String name = '', String detail = ''}) {
    final String text = <String>[context.t(_resultKey(result)), if (detail.isNotEmpty) detail].join(' · ');
    setState(() => _result = (tone: _tone(result), text: text, name: name));
    final DateTime n = DateTime.now();
    final String target = _targets.where((({String id, String name}) t) => t.id == _selected).firstOrNull?.name ?? '';
    _recent.insert(0, '${n.hour.toString().padLeft(2, '0')}:${n.minute.toString().padLeft(2, '0')} · $target · ${name.isEmpty ? '-' : name} · ${context.t(_resultKey(result))}');
    if (_recent.length > 8) _recent.removeLast();
  }

  Future<void> _submit(Map<String, Object?> input) async {
    final String? target = _selected;
    if (target == null || _busy) return;
    setState(() => _busy = true);
    try {
      final ScanCallResult r = await _service.ticketScan(widget.mode, widget.eventId, target, input);
      if (!mounted) return;
      if (r.offline) {
        setState(() => _result = (tone: 'bad', text: context.t('m1.scan.offline'), name: ''));
        return;
      }
      if (r.reason != null) {
        final String prefix = switch (widget.mode) { StaffScanMode.passport => 'passport.err.', StaffScanMode.hall => 'hall.err.', StaffScanMode.workshop => 'ws.err.', StaffScanMode.voucher => 'voucher.err.' };
        final String k = '$prefix${r.reason}';
        final String msg = context.t(k);
        setState(() => _result = (tone: 'bad', text: msg == k ? context.t('voucher.err.generic') : msg, name: ''));
        return;
      }
      String detail = '';
      if (widget.mode == StaffScanMode.passport) {
        final String res = r.result ?? '';
        if (r.data['goal'] != null && r.data['count'] != null && !<String>['reward-already', 'invalid-ticket', 'not-registered', 'other-event', 'code-not-found'].contains(res)) {
          detail = context.t('passport.progress', <String, Object?>{'n': '${r.data['count']}', 'goal': '${r.data['goal']}'});
        }
        if (res == 'reward-given' && '${r.data['rewardName'] ?? ''}'.isNotEmpty) detail = '${r.data['rewardName']}';
      } else if (widget.mode == StaffScanMode.hall) {
        detail = '${r.data['slotTitle'] ?? ''}';
      } else if (widget.mode == StaffScanMode.voucher) {
        // İP-M3: kalan hak / son kullanım (web voucher-scan.js#showResult).
        final int per = (r.data['perPerson'] as num?)?.toInt() ?? 1;
        final bool perDay = r.data['perDay'] == true;
        if (r.result == 'ok') {
          detail = per > 1
              ? context.t(perDay ? 'voucher.remainingToday' : 'voucher.remaining', <String, Object?>{'n': '${r.data['remaining'] ?? 0}'})
              : (perDay ? context.t('voucher.todayDone') : '');
        } else if (r.result == 'used-up' && r.data['last'] is Map) {
          final Map<dynamic, dynamic> last = r.data['last'] as Map<dynamic, dynamic>;
          final DateTime at = DateTime.fromMillisecondsSinceEpoch((last['atMs'] as num?)?.toInt() ?? 0);
          detail = context.t('voucher.lastUse', <String, Object?>{
            'time': '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
            'by': '${last['byName'] ?? '-'}',
            'device': '${last['device'] ?? ''}'.isEmpty ? '' : ' · ${last['device']}',
          });
        }
      } else if (r.data['added'] == true) {
        detail = context.t('ws.scan.addedNote');
      }
      _showResult(r.result, name: '${r.data['name'] ?? ''}', detail: detail);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onDetect(BarcodeCapture cap) {
    final String? raw = cap.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final int now = DateTime.now().millisecondsSinceEpoch;
    if (raw == _lastRaw && now - _lastRawAt < 4000) return;
    _lastRaw = raw;
    _lastRawAt = now;
    final RegipassQr qr = classifyRegipassQr(raw);
    final ({Map<String, Object?>? ticket, String? error}) t = ticketFromPayload(qr.payload, widget.eventId);
    if (t.ticket == null) {
      _showResult(t.error);
      return;
    }
    _submit(<String, Object?>{'ticket': t.ticket});
  }

  void _submitCode() {
    final String code = _code.text.trim();
    if (code.isEmpty) return;
    _code.clear();
    _submit(<String, Object?>{'code': code});
  }

  @override
  Widget build(BuildContext context) {
    final ({String tone, String text, String name})? r = _result;
    final Color tone = switch (r?.tone) { 'ok' => BrandColors.success, 'warn' => BrandColors.warning, _ => BrandColors.danger };
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _targets.isEmpty
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(context.t('m1.mg.noTargets'), textAlign: TextAlign.center)))
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: DropdownButtonFormField<String>(
                        key: const Key('staffTarget'),
                        initialValue: _selected,
                        decoration: InputDecoration(labelText: context.t('m1.mg.target.${widget.mode.name}'), isDense: true),
                        items: <DropdownMenuItem<String>>[
                          for (final ({String id, String name}) t in _targets) DropdownMenuItem<String>(value: t.id, child: Text(t.name)),
                        ],
                        onChanged: (String? v) => setState(() => _selected = v),
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Stack(fit: StackFit.expand, children: <Widget>[
                            QrScannerView(controller: _controller, onDetect: _onDetect),
                            if (_busy) const ColoredBox(color: Color(0x55000000), child: Center(child: CircularProgressIndicator())),
                          ]),
                        ),
                      ),
                    ),
                    if (r != null)
                      Container(
                        key: const Key('staffScanResult'),
                        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: tone.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border(left: BorderSide(color: tone, width: 5)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                          Text(r.text, style: TextStyle(fontWeight: FontWeight.w700, color: tone)),
                          if (r.name.isNotEmpty) Text(r.name, style: const TextStyle(fontSize: 15)),
                        ]),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      child: Row(children: <Widget>[
                        Expanded(
                          child: TextField(
                            key: const Key('staffCode'),
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(hintText: context.t('m1.mg.codeHint'), isDense: true),
                            onSubmitted: (_) => _submitCode(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: _busy ? null : _submitCode, child: Text(context.t('m1.mg.codeSubmit'))),
                      ]),
                    ),
                    if (_recent.isNotEmpty)
                      SizedBox(
                        height: 70,
                        child: ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: <Widget>[for (final String x in _recent) Text(x, style: TextStyle(fontSize: 12, color: context.inkMuted))],
                        ),
                      ),
                    const SizedBox(height: 8),
                  ]),
      ),
    );
  }
}
