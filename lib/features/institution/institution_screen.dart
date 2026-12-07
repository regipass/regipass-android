/// İP-SKS-M (Mobil): kurum (SKS) paneli — genel bakış + lisans, etkinlik
/// onayları, kulüp başvuruları, kuruma gelen bildirimler.
///
/// Web karşılığı: kurum.html (institution-panel.js, institution-kr2b.js).
/// Raporlar, toplu kulüp ekleme, kampüs sayfası ve duyuru yazma web'de kalır.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../domain/event_utils.dart';
import '../../domain/institution_panel.dart';
import '../../domain/routing.dart';
import '../../l10n/app_strings.dart';
import '../../models/inbox_entry.dart';
import '../../services/event_link_service.dart' show kEventLinkSite;
import '../../services/institution_service.dart';
import '../../state/providers.dart';
import '../auth/auth_actions.dart';
import '../shared/common_widgets.dart';

final Provider<InstitutionService> institutionServiceProvider =
    Provider<InstitutionService>((Ref ref) => const InstitutionService());

/// Kullanıcının yönettiği / ekibinde olduğu kurumlar (boşsa giriş kartı görünmez).
final FutureProvider<List<InstOption>> myInstitutionsProvider =
    FutureProvider.autoDispose<List<InstOption>>((Ref ref) async {
  if (ref.watch(currentUidProvider) == null) return const <InstOption>[];
  try {
    return await ref.watch(institutionServiceProvider).myInstitutions();
  } catch (_) {
    return const <InstOption>[];
  }
});

final instOverviewProvider =
    FutureProvider.autoDispose.family<InstOverview, String>((Ref ref, String id) => ref.watch(institutionServiceProvider).overview(id));

final instApplicationsProvider =
    FutureProvider.autoDispose.family<ClubApplications, String>((Ref ref, String id) => ref.watch(institutionServiceProvider).clubApplications(id));

/// Kuruma ait bildirimler (kişisel gelen kutusundan süzülür).
final StreamProvider<List<InboxEntry>> instInboxProvider = StreamProvider.autoDispose<List<InboxEntry>>((Ref ref) {
  final String? uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream<List<InboxEntry>>.value(const <InboxEntry>[]);
  return ref
      .watch(inboxRepositoryProvider)
      .watch(uid)
      .map((List<InboxEntry> all) => all.where((InboxEntry e) => isInstitutionInboxKind(e.kind)).toList());
});

Future<void> _openWeb(String section) =>
    launchUrl(Uri.parse(instWebUrl(kEventLinkSite, section)), mode: LaunchMode.externalApplication);

String _errText(BuildContext context, Object error) =>
    context.t(error is InstError ? instErrorKey(error.reason) : 'inst.error');

void _toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? BrandColors.danger : null));
}

// ─────────────────────────────────────────────────────────────────────────────
// Giriş kartı (Hesabım ekranlarında): yalnız kurum yetkisi olan hesapta görünür.
// ─────────────────────────────────────────────────────────────────────────────

class InstitutionEntryCard extends ConsumerWidget {
  const InstitutionEntryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<InstOption> rows = ref.watch(myInstitutionsProvider).value ?? const <InstOption>[];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: context.brandTint,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const Key('instEntry'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push(Routes.institutionHome),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(children: <Widget>[
              Icon(Icons.account_balance_outlined, color: context.brandInk),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Text(context.t('inst.page.heading'), style: TextStyle(fontWeight: FontWeight.w700, color: context.ink)),
                  Text(rows.map((InstOption o) => o.name).join(' · '),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
                ]),
              ),
              Icon(Icons.chevron_right, color: context.inkMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Panel
// ─────────────────────────────────────────────────────────────────────────────

class InstitutionHomeScreen extends ConsumerStatefulWidget {
  const InstitutionHomeScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<InstitutionHomeScreen> createState() => _InstitutionHomeScreenState();
}

class _InstitutionHomeScreenState extends ConsumerState<InstitutionHomeScreen> {
  String? _instId;

  @override
  Widget build(BuildContext context) {
    final bool managed = ref.watch(sessionProvider).staff.managed;
    final AsyncValue<List<InstOption>> insts = ref.watch(myInstitutionsProvider);
    final List<InstOption> rows = insts.value ?? const <InstOption>[];
    final InstOption? current = rows.isEmpty
        ? null
        : rows.firstWhere((InstOption o) => o.id == _instId, orElse: () => rows.first);
    final int pendingCount = current == null ? 0 : (ref.watch(instOverviewProvider(current.id)).value?.pending.length ?? 0);

    final List<Widget> actions = <Widget>[
      if (rows.length > 1)
        PopupMenuButton<String>(
          key: const Key('instSwitch'),
          tooltip: context.t('sks.switch'),
          icon: const Icon(Icons.swap_horiz),
          onSelected: (String id) => setState(() => _instId = id),
          itemBuilder: (_) => <PopupMenuEntry<String>>[
            for (final InstOption o in rows) CheckedPopupMenuItem<String>(value: o.id, checked: o.id == current?.id, child: Text(o.name)),
          ],
        ),
      if (managed)
        IconButton(
          key: const Key('instSignOut'),
          tooltip: context.t('common.logout'),
          onPressed: () => logout(ref),
          icon: const Icon(Icons.logout, color: BrandColors.danger),
        ),
    ];

    Widget body;
    if (insts.isLoading && rows.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (current == null) {
      body = _Note(icon: Icons.account_balance_outlined, text: context.t('inst.notManager'));
    } else {
      body = TabBarView(children: <Widget>[
        _OverviewTab(instId: current.id),
        _EventsTab(instId: current.id),
        _ClubsTab(instId: current.id),
        const _InboxTab(),
      ]);
    }

    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab.clamp(0, 3),
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: !managed,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
            Text(context.t('inst.page.heading'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (current != null)
              Text(current.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
          ]),
          actions: actions,
          bottom: current == null
              ? null
              : TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: <Widget>[
                    Tab(text: context.t('sks.tab.overview')),
                    Tab(child: _TabLabel(text: context.t('sks.tab.events'), count: pendingCount)),
                    Tab(text: context.t('sks.tab.clubs')),
                    Tab(text: context.t('sks.tab.inbox')),
                  ],
                ),
        ),
        body: SafeArea(top: false, child: body),
      ),
    );
  }
}

class _TabLabel extends StatelessWidget {
  const _TabLabel({required this.text, required this.count});
  final String text;
  final int count;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
        Text(text),
        if (count > 0) ...<Widget>[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: BrandColors.red, borderRadius: BorderRadius.circular(10)),
            child: Text('$count', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ],
      ]);
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.onRetry});
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: <Widget>[
            Icon(icon, size: 40, color: context.inkMuted),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.inkMuted, height: 1.4)),
            if (onRetry != null) ...<Widget>[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: onRetry, child: Text(context.t('sks.retry'))),
            ],
          ]),
        ),
      );
}

// ── Genel bakış ──────────────────────────────────────────────────────────────

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.instId});
  final String instId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<InstOverview> data = ref.watch(instOverviewProvider(instId));
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) => _Note(icon: Icons.cloud_off_outlined, text: _errText(context, e), onRetry: () => ref.invalidate(instOverviewProvider(instId))),
      data: (InstOverview o) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(instOverviewProvider(instId)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: <Widget>[
            _LicenseCard(o: o),
            const SizedBox(height: 14),
            _StatGrid(o: o),
            if (o.pending.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              _PendingBanner(count: o.pending.length),
            ],
            const SizedBox(height: 18),
            const _WebCard(),
          ],
        ),
      ),
    );
  }
}

class _LicenseCard extends StatelessWidget {
  const _LicenseCard({required this.o});
  final InstOverview o;

  @override
  Widget build(BuildContext context) {
    final String lang = context.lang;
    final int? days = o.daysLeft(DateTime.now().millisecondsSinceEpoch);
    final InstLicense? lic = o.license;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: context.cardDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Expanded(child: Text(context.t('sks.license'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
          StatusPill(
            label: context.t(o.active ? 'sks.license.active' : 'sks.license.inactive'),
            tone: o.active ? (days != null && days <= 30 ? FeedbackTone.warning : FeedbackTone.success) : FeedbackTone.error,
          ),
        ]),
        if (o.university.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(o.university, style: TextStyle(color: context.inkMuted, fontSize: 13)),
        ],
        const SizedBox(height: 10),
        if (o.endsAtMs > 0)
          _line(context, Icons.event_available_outlined,
              '${context.t('inst.licenseUntil', <String, Object?>{'date': formatDeadline(o.endsAtMs, locale: lang)})}${days != null && days >= 0 ? ' · ${context.t('sks.daysLeft', <String, Object?>{'n': days})}' : ''}'),
        _line(context, o.approvalRequired ? Icons.fact_check_outlined : Icons.do_not_disturb_on_outlined,
            context.t(o.approvalRequired ? 'inst.approvalOn' : 'inst.approvalOff')),
        if (lic != null && lic.maxClubs > 0) ...<Widget>[
          const SizedBox(height: 8),
          Text(context.t('sks.seats', <String, Object?>{'used': lic.seatsUsed ?? '–', 'max': lic.maxClubs}),
              style: TextStyle(fontSize: 13, color: context.inkBody)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: lic.usage ?? 0,
              backgroundColor: context.subtleFill,
              color: lic.full ? BrandColors.danger : BrandColors.success,
            ),
          ),
          if (lic.full) ...<Widget>[
            const SizedBox(height: 6),
            Text(context.t('sks.seatsFull'), style: const TextStyle(fontSize: 12.5, color: BrandColors.danger)),
          ],
        ],
      ]),
    );
  }

  Widget _line(BuildContext context, IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: <Widget>[
          Icon(icon, size: 16, color: context.inkMuted),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: context.inkBody))),
        ]),
      );
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.o});
  final InstOverview o;

  @override
  Widget build(BuildContext context) {
    final List<({String label, String value, String? sub})> items = <({String label, String value, String? sub})>[
      (label: context.t('inst.card.clubs'), value: '${o.clubs}', sub: context.t('inst.card.activeClubs', <String, Object?>{'n': o.activeClubs})),
      (label: context.t('inst.card.events'), value: '${o.liveEvents.length}', sub: context.t('sks.last6')),
      (label: context.t('inst.card.registered'), value: '${o.registered}', sub: null),
      (label: context.t('inst.card.checkedIn'), value: '${o.checkedIn}', sub: o.rate == null ? null : context.t('inst.card.rate', <String, Object?>{'n': o.rate})),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.7,
      children: <Widget>[
        for (final ({String label, String value, String? sub}) s in items)
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            decoration: context.cardDecoration(),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              Text(s.label, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
              const SizedBox(height: 2),
              Text(s.value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: context.ink)),
              if (s.sub != null) Text(s.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: context.inkMuted)),
            ]),
          ),
      ],
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => Material(
        color: BrandColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => DefaultTabController.of(context).animateTo(1),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: <Widget>[
              const Icon(Icons.hourglass_top_rounded, color: BrandColors.warning),
              const SizedBox(width: 10),
              Expanded(child: Text(context.t('inst.pendingTitle', <String, Object?>{'n': count}), style: const TextStyle(fontWeight: FontWeight.w600))),
              Icon(Icons.chevron_right, color: context.inkMuted),
            ]),
          ),
        ),
      );
}

class _WebCard extends StatelessWidget {
  const _WebCard();

  @override
  Widget build(BuildContext context) {
    const List<(String, IconData)> items = <(String, IconData)>[
      ('reports', Icons.insert_chart_outlined),
      ('bulk', Icons.group_add_outlined),
      ('campus', Icons.public),
      ('announcements', Icons.campaign_outlined),
    ];
    return Container(
      decoration: context.cardDecoration(),
      child: Material(type: MaterialType.transparency, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
          child: Text(context.t('sks.web.title'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(context.t('sks.web.help'), style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
        ),
        for (final (String key, IconData icon) in items)
          ListTile(
            key: Key('instWeb-$key'),
            dense: true,
            leading: Icon(icon, color: context.inkBody),
            title: Text(context.t('sks.web.$key')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: <Widget>[
              Text(context.t('sks.web.open'), style: TextStyle(fontSize: 12.5, color: context.brandInk, fontWeight: FontWeight.w600)),
              const SizedBox(width: 4),
              Icon(Icons.open_in_new, size: 16, color: context.brandInk),
            ]),
            onTap: () => _openWeb(key),
          ),
        const SizedBox(height: 6),
      ])),
    );
  }
}

// ── Etkinlik onayları ────────────────────────────────────────────────────────

class _EventsTab extends ConsumerWidget {
  const _EventsTab({required this.instId});
  final String instId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<InstOverview> data = ref.watch(instOverviewProvider(instId));
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) => _Note(icon: Icons.cloud_off_outlined, text: _errText(context, e), onRetry: () => ref.invalidate(instOverviewProvider(instId))),
      data: (InstOverview o) {
        final List<InstEvent> list = o.pending;
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(instOverviewProvider(instId)),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
            children: <Widget>[
              if (!o.approvalRequired && list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FeedbackBanner(message: context.t('sks.ev.approvalOff'), tone: FeedbackTone.info),
                ),
              if (list.isEmpty)
                EmptyState(icon: Icons.task_alt, message: context.t('sks.ev.empty'))
              else
                for (final InstEvent e in list)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: _EventReviewCard(key: ValueKey<String>('ev-${e.id}'), instId: instId, event: e)),
            ],
          ),
        );
      },
    );
  }
}

class _EventReviewCard extends ConsumerStatefulWidget {
  const _EventReviewCard({super.key, required this.instId, required this.event});
  final String instId;
  final InstEvent event;

  @override
  ConsumerState<_EventReviewCard> createState() => _EventReviewCardState();
}

class _EventReviewCardState extends ConsumerState<_EventReviewCard> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(bool approve) async {
    final String reason = _reason.text.trim();
    if (!approve && reason.isEmpty) {
      _toast(context, context.t('inst.reasonRequired'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(institutionServiceProvider).reviewEvent(widget.instId, widget.event.id, approve: approve, reason: reason);
      if (!mounted) return;
      _toast(context, context.t(approve ? 'inst.approved' : 'inst.rejected'));
      ref.invalidate(instOverviewProvider(widget.instId));
    } catch (e) {
      if (!mounted) return;
      _toast(context, _errText(context, e), error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final InstEvent e = widget.event;
    final String lang = context.lang;
    final bool rejected = e.approval == 'rejected';
    final String blocked = e.blockedKey;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: context.cardDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Expanded(child: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))),
          const SizedBox(width: 8),
          StatusPill(label: context.t(rejected ? 'inst.status.rejected' : 'inst.status.pending'), tone: rejected ? FeedbackTone.error : FeedbackTone.warning),
        ]),
        const SizedBox(height: 6),
        Text(e.clubName, style: TextStyle(color: context.inkBody, fontSize: 13.5)),
        const SizedBox(height: 2),
        Text(
          <String>[
            formatDateTime(e.dateMs, locale: lang),
            context.t('sks.ev.format.${e.eventFormat == 'online' ? 'online' : (e.eventFormat == 'hybrid' ? 'hybrid' : 'inPerson')}'),
            if (e.quota > 0) context.t('sks.ev.quota', <String, Object?>{'n': e.quota}),
          ].join(' · '),
          style: TextStyle(color: context.inkMuted, fontSize: 12.5),
        ),
        if (rejected && e.rejectReason.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(context.t('inst.rejectedNote', <String, Object?>{'reason': e.rejectReason}), style: TextStyle(fontSize: 12.5, color: context.inkBody)),
        ],
        if (blocked.isNotEmpty) ...<Widget>[
          const SizedBox(height: 10),
          FeedbackBanner(message: context.t(blocked), tone: FeedbackTone.info),
        ] else if (e.canDecide) ...<Widget>[
          const SizedBox(height: 10),
          TextField(
            key: Key('evReason-${e.id}'),
            controller: _reason,
            enabled: !_busy,
            maxLength: 300,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(hintText: context.t('sks.reasonHint'), isDense: true, counterText: ''),
          ),
          const SizedBox(height: 8),
          Row(children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                key: Key('evReject-${e.id}'),
                onPressed: _busy ? null : () => _decide(false),
                icon: const Icon(Icons.close, size: 18),
                label: Text(context.t('inst.reject')),
                style: OutlinedButton.styleFrom(foregroundColor: BrandColors.danger),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                key: Key('evApprove-${e.id}'),
                onPressed: _busy ? null : () => _decide(true),
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check, size: 18),
                label: Text(context.t('inst.approve')),
                style: FilledButton.styleFrom(backgroundColor: BrandColors.success),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}

// ── Kulüp başvuruları ────────────────────────────────────────────────────────

class _ClubsTab extends ConsumerWidget {
  const _ClubsTab({required this.instId});
  final String instId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ClubApplications> data = ref.watch(instApplicationsProvider(instId));
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object e, _) {
        final bool off = e is InstError && (e.reason == 'feature-off' || e.reason == 'institution-inactive');
        return _Note(
          icon: off ? Icons.toggle_off_outlined : Icons.cloud_off_outlined,
          text: off ? context.t(e.reason == 'feature-off' ? 'sks.club.off' : 'sks.err.inactive') : _errText(context, e),
          onRetry: off ? null : () => ref.invalidate(instApplicationsProvider(instId)),
        );
      },
      data: (ClubApplications a) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(instApplicationsProvider(instId)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: <Widget>[
            Text(context.t('sks.club.pendingTitle', <String, Object?>{'n': a.pending.length}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 10),
            if (a.pending.isEmpty)
              EmptyState(icon: Icons.groups_outlined, message: context.t('sks.club.empty'))
            else
              for (final ClubApplication c in a.pending)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ClubReviewCard(key: ValueKey<String>('club-${c.id}'), instId: instId, app: c, terms: a.terms),
                ),
            if (a.decided.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Text(context.t('sks.club.decidedTitle'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 8),
              Container(
                decoration: context.cardDecoration(),
                child: Material(type: MaterialType.transparency, child: Column(children: <Widget>[
                  for (final ClubApplication c in a.decided.take(10))
                    ListTile(
                      dense: true,
                      title: Text(c.clubName, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: c.rejectReason.isEmpty ? null : Text(c.rejectReason, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: StatusPill(
                        label: context.t('sks.club.status.${c.approval == 'approved' ? 'approved' : (c.approval == 'revoked' ? 'revoked' : 'rejected')}'),
                        tone: c.approval == 'approved' ? FeedbackTone.success : FeedbackTone.error,
                      ),
                    ),
                ])),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ClubReviewCard extends ConsumerStatefulWidget {
  const _ClubReviewCard({super.key, required this.instId, required this.app, required this.terms});
  final String instId;
  final ClubApplication app;
  final InstTerms terms;

  @override
  ConsumerState<_ClubReviewCard> createState() => _ClubReviewCardState();
}

class _ClubReviewCardState extends ConsumerState<_ClubReviewCard> {
  final TextEditingController _reason = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _decide(bool approve) async {
    final String reason = _reason.text.trim();
    if (!approve && reason.isEmpty) {
      _toast(context, context.t('inst.reasonRequired'), error: true);
      return;
    }
    if (approve) {
      final bool ok = await showTermsSheet(context, club: widget.app.clubName, terms: widget.terms);
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(institutionServiceProvider).reviewClub(widget.instId, widget.app.id, approve: approve, reason: reason, termsVersion: widget.terms.version);
      if (!mounted) return;
      _toast(context, context.t(approve ? 'sks.club.approved' : 'sks.club.rejected', <String, Object?>{'club': widget.app.clubName}));
      ref.invalidate(instApplicationsProvider(widget.instId));
      ref.invalidate(instOverviewProvider(widget.instId));
    } catch (e) {
      if (!mounted) return;
      _toast(context, _errText(context, e), error: true);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ClubApplication c = widget.app;
    final String lang = context.lang;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: context.cardDecoration(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Text(c.clubName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
        const SizedBox(height: 4),
        Text(
          <String>[if (c.faculty.isNotEmpty) c.faculty, ...c.fields.take(3)].join(' · '),
          style: TextStyle(color: context.inkMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        if (c.presidentName.isNotEmpty) _kv(context, context.t('sks.club.president'), '${c.presidentName}${c.emailMasked.isEmpty ? '' : ' · ${c.emailMasked}'}'),
        if (c.submittedAtMs > 0) _kv(context, context.t('sks.club.submitted'), formatDeadline(c.submittedAtMs, locale: lang)),
        if (c.purpose.isNotEmpty) ...<Widget>[
          const SizedBox(height: 4),
          Text(c.purpose, maxLines: 4, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: context.inkBody, height: 1.35)),
        ],
        if (c.documents > 0) ...<Widget>[
          const SizedBox(height: 6),
          Text(context.t('sks.club.docsOnWeb', <String, Object?>{'n': c.documents}), style: TextStyle(fontSize: 12, color: context.inkMuted)),
        ],
        if (!c.canReview) ...<Widget>[
          const SizedBox(height: 10),
          FeedbackBanner(message: context.t('sks.club.viewOnly'), tone: FeedbackTone.info),
        ] else ...<Widget>[
          const SizedBox(height: 10),
          TextField(
            key: Key('clubReason-${c.id}'),
            controller: _reason,
            enabled: !_busy,
            maxLength: 300,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(hintText: context.t('sks.reasonHint'), isDense: true, counterText: ''),
          ),
          const SizedBox(height: 8),
          Row(children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                key: Key('clubReject-${c.id}'),
                onPressed: _busy ? null : () => _decide(false),
                icon: const Icon(Icons.close, size: 18),
                label: Text(context.t('inst.reject')),
                style: OutlinedButton.styleFrom(foregroundColor: BrandColors.danger),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                key: Key('clubApprove-${c.id}'),
                onPressed: _busy ? null : () => _decide(true),
                icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.check, size: 18),
                label: Text(context.t('inst.approve')),
                style: FilledButton.styleFrom(backgroundColor: BrandColors.success),
              ),
            ),
          ]),
        ],
      ]),
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Text.rich(TextSpan(children: <InlineSpan>[
          TextSpan(text: '$k: ', style: TextStyle(color: context.inkMuted, fontSize: 12.5)),
          TextSpan(text: v, style: TextStyle(color: context.inkBody, fontSize: 12.5)),
        ])),
      );
}

/// Kulüp onayından önce kurum taahhüdü (web askTerms karşılığı). Onaylanırsa true.
Future<bool> showTermsSheet(BuildContext context, {required String club, required InstTerms terms}) async {
  final String lang = context.lang;
  final bool? ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (BuildContext ctx) => _TermsSheet(club: club, terms: terms, lang: lang),
  );
  return ok == true;
}

class _TermsSheet extends StatefulWidget {
  const _TermsSheet({required this.club, required this.terms, required this.lang});
  final String club;
  final InstTerms terms;
  final String lang;

  @override
  State<_TermsSheet> createState() => _TermsSheetState();
}

class _TermsSheetState extends State<_TermsSheet> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) {
    final String text = widget.terms.textIn(widget.lang);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Text(context.t('sks.terms.title', <String, Object?>{'club': widget.club}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
          const SizedBox(height: 8),
          Text(context.t('sks.terms.lead'), style: TextStyle(color: context.inkMuted, fontSize: 13)),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.35),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: context.subtleFill, borderRadius: BorderRadius.circular(10)),
              child: SingleChildScrollView(child: Text(text, style: TextStyle(fontSize: 13, height: 1.45, color: context.inkBody))),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${context.t('sks.terms.version', <String, Object?>{'v': widget.terms.version})}${widget.terms.draft ? ' · ${context.t('sks.terms.draft')}' : ''}',
            style: TextStyle(fontSize: 11.5, color: context.inkMuted),
          ),
          CheckboxListTile(
            key: const Key('termsCheck'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _checked,
            onChanged: (bool? v) => setState(() => _checked = v == true),
            title: Text(context.t('sks.terms.check'), style: const TextStyle(fontSize: 13.5)),
          ),
          const SizedBox(height: 4),
          Row(children: <Widget>[
            Expanded(child: TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.t('sks.cancel')))),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                key: const Key('termsConfirm'),
                onPressed: _checked && widget.terms.version.isNotEmpty ? () => Navigator.of(context).pop(true) : null,
                child: Text(context.t('inst.approve')),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ── Bildirimler ──────────────────────────────────────────────────────────────

class _InboxTab extends ConsumerStatefulWidget {
  const _InboxTab();

  @override
  ConsumerState<_InboxTab> createState() => _InboxTabState();
}

class _InboxTabState extends ConsumerState<_InboxTab> {
  bool _marked = false;

  void _markRead(List<InboxEntry> rows) {
    if (_marked) return;
    _marked = true;
    final String? uid = ref.read(currentUidProvider);
    final List<String> ids = rows.where((InboxEntry e) => !e.isRead).map((InboxEntry e) => e.id).toList();
    if (uid == null || ids.isEmpty) return;
    ref.read(inboxRepositoryProvider).markRead(uid, ids).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final String lang = context.lang;
    final AsyncValue<List<InboxEntry>> data = ref.watch(instInboxProvider);
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => _Note(icon: Icons.cloud_off_outlined, text: context.t('inst.error')),
      data: (List<InboxEntry> rows) {
        if (rows.isEmpty) return _Note(icon: Icons.notifications_none, text: context.t('sks.inbox.empty'));
        WidgetsBinding.instance.addPostFrameCallback((_) => _markRead(rows));
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (BuildContext context, int i) {
            final InboxEntry e = rows[i];
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: context.cardDecoration(),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 5, right: 10),
                  child: Icon(Icons.circle, size: 9, color: e.isRead ? Colors.transparent : BrandColors.red),
                ),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    Text(e.titleIn(lang), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(e.bodyIn(lang), style: TextStyle(fontSize: 13, color: context.inkBody, height: 1.35)),
                    const SizedBox(height: 4),
                    Text(formatDateTime(e.createdAtMs, locale: lang), style: TextStyle(fontSize: 11.5, color: context.inkMuted)),
                  ]),
                ),
              ]),
            );
          },
        );
      },
    );
  }
}
