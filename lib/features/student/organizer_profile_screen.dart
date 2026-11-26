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
  bool _autoPast = true;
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
      // İP-OP: yaklaşan etkinlik yoksa ilk açılışta Geçmiş sekmesine geç.
      if (!_past && res.items.isEmpty && _autoPast) {
        _autoPast = false;
        _past = true;
        _load();
        return;
      }
      _autoPast = false;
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
                // İki sütun; kart yüksekliği içeriğe göre (sabit oran yazıyı taşırırdı).
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate((
                      BuildContext context,
                      int row,
                    ) {
                      final List<AppEvent> items = _events.items;
                      final int i = row * 2;
                      Widget cell(int k) => k < items.length
                          ? _Poster(
                              event: items[k],
                              org: o,
                              onTap: () => _openEvent(items[k]),
                            )
                          : const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(child: cell(i)),
                            const SizedBox(width: 12),
                            Expanded(child: cell(i + 1)),
                          ],
                        ),
                      );
                    }, childCount: (_events.items.length + 1) ~/ 2),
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

/// Etkinlik kartı: üstte YALNIZ görsel (üstüne yazı binmez), altında beyaz
/// alanda tarih kutusu + başlık + saat · yer. Afiş yoksa organizatör renginde,
/// ortasında logo / baş harf olan sade kapak. Dokununca kart hafifçe küçülür.
class _Poster extends StatefulWidget {
  const _Poster({required this.event, required this.org, required this.onTap});

  final AppEvent event;
  final OrgDirectory org;
  final VoidCallback onTap;

  @override
  State<_Poster> createState() => _PosterState();
}

class _PosterState extends State<_Poster> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final AppEvent event = widget.event;
    final OrgDirectory org = widget.org;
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
    final String meta = <String>[
      time,
      event.locationName,
    ].where((String x) => x.isNotEmpty).join(' · ');
    final String image = event.displayImageUrl;
    final TextTheme tt = Theme.of(context).textTheme;
    final Color cover = Color(autoCoverColor(org.clubId));
    final String initial = org.clubName.trim().isEmpty
        ? '?'
        : org.clubName.trim().substring(0, 1).toUpperCase();

    return Semantics(
      button: true,
      label: event.title,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            decoration: BoxDecoration(
              color: context.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.hairline),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x14161A1D),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AspectRatio(
                  aspectRatio: 4 / 5,
                  child: image.isNotEmpty
                      ? FittedBox(
                          fit: BoxFit.cover,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox(
                            width: 300,
                            height: 375,
                            child: EventImage(url: image, height: 375),
                          ),
                        )
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                cover,
                                Color.lerp(cover, Colors.black, 0.25)!,
                              ],
                            ),
                          ),
                          child: Center(
                            child: CircleAvatar(
                              radius: 30,
                              backgroundColor: Colors.white,
                              foregroundImage: org.logoUrl.isEmpty
                                  ? null
                                  : NetworkImage(org.logoUrl),
                              child: Text(
                                initial,
                                style: TextStyle(
                                  color: cover,
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      if (d != null) ...<Widget>[
                        Container(
                          width: 40,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFDECEC),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            children: <Widget>[
                              Text(
                                d.day.toString().padLeft(2, '0'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  height: 1.1,
                                  color: Color(0xFF161A1D),
                                ),
                              ),
                              Text(
                                mon,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 9.5,
                                  color: Color(0xFFB3262A),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 9),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            // Başlık hiç kesilmez; uzunsa yazı küçülür.
                            Text(
                              event.title,
                              softWrap: true,
                              style: tt.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.2,
                                fontSize: 13.5 * titleScale(event.title),
                              ),
                            ),
                            if (meta.isNotEmpty) ...<Widget>[
                              const SizedBox(height: 3),
                              Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: tt.bodySmall?.copyWith(fontSize: 11.5),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
