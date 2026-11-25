/// İP-OP (Oturum 4b): organizatör profili (Instagram tarzı).
///
/// Web: organizator.html (js/pages/organizer-profile.js). Taslak:
/// https://claude.ai/artifact/Naw83FRnZVtNqJjiqKLZFi#artboard-OrgMobil
/// Veri: club_directory (sunucu yazar) + organizatörün etkinlikleri.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../domain/discover_search.dart';
import '../../domain/org_profile.dart';
import '../../domain/routing.dart';
import '../../l10n/app_strings.dart';
import '../../models/event.dart';
import '../../state/providers.dart';
import '../shared/club_follow_button.dart';
import '../shared/common_widgets.dart';

// ignore: always_specify_types
final organizerProvider = FutureProvider.family<OrgDirectory?, String>(
  (Ref ref, String clubId) =>
      ref.watch(eventRepositoryProvider).fetchOrganizer(clubId),
);

class OrganizerProfileScreen extends ConsumerStatefulWidget {
  const OrganizerProfileScreen({required this.clubId, super.key});

  final String clubId;

  @override
  ConsumerState<OrganizerProfileScreen> createState() =>
      _OrganizerProfileScreenState();
}

class _OrganizerProfileScreenState
    extends ConsumerState<OrganizerProfileScreen> {
  bool _past = false;
  int _show = discoverPageSize;
  int _seq = 0;
  bool _loading = true;
  bool _error = false;
  PageSlice<AppEvent> _events = const PageSlice<AppEvent>(<AppEvent>[], false);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final int seq = ++_seq;
    if (!more) {
      setState(() {
        _loading = true;
        _error = false;
      });
    }
    try {
      final PageSlice<AppEvent> res = await ref
          .read(eventRepositoryProvider)
          .organizerEvents(widget.clubId, past: _past, show: _show);
      if (!mounted || seq != _seq) return;
      setState(() {
        _events = res;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  void _selectTab(bool past) {
    if (past == _past) return;
    setState(() {
      _past = past;
      _show = discoverPageSize;
      _events = const PageSlice<AppEvent>(<AppEvent>[], false);
    });
    _load();
  }

  Future<void> _share(OrgDirectory org) async {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: '${org.clubName} · ${orgProfileUrl(org)}',
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  void _openEvent(AppEvent event) {
    // Etkinlik penceresi (kayıt düğmesiyle) Keşfet ekranında açılır.
    context.go(
      '${Routes.studentHome}?openEventId=${Uri.encodeComponent(event.id)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<OrgDirectory?> org = ref.watch(
      organizerProvider(widget.clubId),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(
          org.value?.handle.isNotEmpty == true
              ? '@${org.value!.handle}'
              : (org.value?.clubName ?? ''),
        ),
      ),
      body: org.when(
        loading: () => const LoadingView(),
        error: (Object _, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.t('org.notFound')),
          ),
        ),
        data: (OrgDirectory? o) {
          if (o == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(context.t('org.notFound')),
              ),
            );
          }
          return CustomScrollView(
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: _Header(org: o, onShare: () => _share(o)),
              ),
              SliverToBoxAdapter(
                child: _Tabs(past: _past, onChanged: _selectTab),
              ),
              if (_loading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (_error || _events.items.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
                    child: Text(
                      context.t(
                        _error
                            ? 'org.error'
                            : (_past ? 'org.empty.past' : 'org.empty.upcoming'),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 12,
                          // Afiş (4:5) + altında 3 satır yazı.
                          childAspectRatio: 0.56,
                        ),
                    delegate: SliverChildBuilderDelegate(
                      (BuildContext context, int i) => _Poster(
                        event: _events.items[i],
                        org: o,
                        onTap: () => _openEvent(_events.items[i]),
                      ),
                      childCount: _events.items.length,
                    ),
                  ),
                ),
              if (!_loading && _events.hasMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: OutlinedButton(
                        key: const ValueKey<String>('org-more'),
                        onPressed: () {
                          _show += discoverPageSize;
                          _load(more: true);
                        },
                        child: Text(context.t('discover.more')),
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.org, required this.onShare});

  final OrgDirectory org;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    final String lang = context.lang;
    final TextTheme tt = Theme.of(context).textTheme;
    final String ig = instagramUrl(org.instagram);
    final String kind = context.t(
      org.organizerType == 'company' ? 'org.type.company' : 'org.type.club',
    );
    Widget count(int n, String key) => Expanded(
      child: Column(
        children: <Widget>[
          Text(
            formatCount(n, lang: lang),
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(context.t(key), style: tt.bodySmall),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: BrandColors.red, width: 2.5),
                ),
                child: CircleAvatar(
                  radius: 40,
                  backgroundColor: Color(autoCoverColor(org.clubId)),
                  foregroundImage: org.logoUrl.isEmpty
                      ? null
                      : NetworkImage(org.logoUrl),
                  child: Text(
                    org.clubName.trim().isEmpty
                        ? '?'
                        : org.clubName.trim().substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              count(org.eventCount, 'org.count.events'),
              count(org.followerCount, 'org.count.followers'),
              if (org.attendanceCount > 0)
                count(org.attendanceCount, 'org.count.attendance'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  org.clubName,
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: context.t('org.verified'),
                child: const Icon(
                  Icons.verified,
                  size: 18,
                  color: Color(0xFF1F4E79),
                ),
              ),
            ],
          ),
          Text(
            org.university.isEmpty ? kind : '$kind · ${org.university}',
            style: tt.bodySmall,
          ),
          if (org.bio.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(org.bio),
          ],
          if (ig.isNotEmpty)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                alignment: Alignment.centerLeft,
              ),
              onPressed: () => launchUrl(
                Uri.parse(ig),
                mode: LaunchMode.externalApplication,
              ),
              child: Text('instagram.com/${org.instagram}'),
            ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(child: ClubFollowButton(clubId: org.clubId)),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey<String>('org-share'),
                  onPressed: onShare,
                  child: Text(context.t('org.share')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.past, required this.onChanged});

  final bool past;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tab(bool value, String key) {
      final bool on = value == past;
      return Expanded(
        child: InkWell(
          onTap: () => onChanged(value),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: on
                      ? Theme.of(context).colorScheme.onSurface
                      : context.hairline,
                  width: on ? 2 : 1,
                ),
              ),
            ),
            child: Text(
              context.t(key),
              style: TextStyle(
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: <Widget>[
        tab(false, 'org.tab.upcoming'),
        tab(true, 'org.tab.past'),
      ],
    );
  }
}

/// Etkinlik kartı: afiş (4:5; yoksa organizatör rengi + başlıkla otomatik
/// kapak) ve altında başlık, tarih · saat, yer.
class _Poster extends StatelessWidget {
  const _Poster({required this.event, required this.org, required this.onTap});

  final AppEvent event;
  final OrgDirectory org;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final int? ms = event.eventDateAtMs;
    final DateTime? d = ms == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(ms);
    const List<String> monTr = <String>[
      'OCA',
      'ŞUB',
      'MAR',
      'NİS',
      'MAY',
      'HAZ',
      'TEM',
      'AĞU',
      'EYL',
      'EKİ',
      'KAS',
      'ARA',
    ];
    const List<String> monEn = <String>[
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final String mon = d == null
        ? ''
        : (context.lang == 'en' ? monEn : monTr)[d.month - 1];
    final String time = d == null || (d.hour == 0 && d.minute == 0)
        ? ''
        : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final String when = d == null
        ? ''
        : '${d.day} ${mon.substring(0, 1)}${mon.substring(1).toLowerCase()}${time.isEmpty ? '' : ' · $time'}';
    final String image = event.displayImageUrl;
    final TextTheme tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: event.title,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            AspectRatio(
              aspectRatio: 4 / 5,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (image.isNotEmpty)
                      FittedBox(
                        fit: BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: 300,
                          height: 375,
                          child: EventImage(url: image, height: 375),
                        ),
                      )
                    else
                      Container(
                        color: Color(autoCoverColor(org.clubId)),
                        padding: const EdgeInsets.all(12),
                        alignment: Alignment.bottomLeft,
                        child: Text(
                          event.title,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            height: 1.15,
                          ),
                        ),
                      ),
                    if (d != null)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            children: <Widget>[
                              Text(
                                d.day.toString().padLeft(2, '0'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  height: 1,
                                  color: Color(0xFF161A1D),
                                ),
                              ),
                              Text(
                                mon,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 10,
                                  color: Color(0xFFB3262A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: tt.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              <String>[
                when,
                event.locationName,
              ].where((String x) => x.isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tt.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
