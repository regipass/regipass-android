/// İP-M2 (Mobil 2): Keşfet'in üstündeki kartlar.
///   • "Daha fazla etkinlik için eğitim bilgilerini tamamla ve doğrula" / "Profilini tamamla"
///     (anahtar profileStatus; web status-prompt.js)
///   • "Doğum yılını ekle" (anahtar demographics; web birthyear-prompt.js) — yıl seç → Kaydet.
/// "Şimdi değil" bu cihazda 7 gün göstermez.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../domain/profile_status.dart';
import '../../domain/routing.dart';
import '../../l10n/app_strings.dart';
import '../../models/profiles.dart';
import '../../services/profile_features_service.dart';
import '../../state/providers.dart';
import '../onboarding/profile_status_fields.dart';

class ProfilePromptCards extends ConsumerStatefulWidget {
  const ProfilePromptCards({super.key, this.debugFlags, this.service});

  /// Yalnız test / ekran görüntüsü.
  final ProfileFeatureFlags? debugFlags;
  final ProfileFeaturesService? service;

  @override
  ConsumerState<ProfilePromptCards> createState() => _ProfilePromptCardsState();
}

class _ProfilePromptCardsState extends ConsumerState<ProfilePromptCards> {
  late final ProfileFeaturesService _service = widget.service ?? ProfileFeaturesService();
  int _statusSnooze = 0;
  int _yearSnooze = 0;
  bool _statusHidden = false;
  bool _yearHidden = false;
  int? _year;
  bool _saving = false;
  String _error = '';
  String _uid = '';

  String get _statusKey => 'regipass:profilePrompt:$_uid';
  String get _yearKey => 'regipass:birthYearPrompt:$_uid';

  Future<void> _loadSnoozes(String uid) async {
    _uid = uid;
    final int a = await ProfileFeaturesService.snoozedUntil(_statusKey);
    final int b = await ProfileFeaturesService.snoozedUntil(_yearKey);
    if (mounted) {
      setState(() {
        _statusSnooze = a;
        _yearSnooze = b;
      });
    }
  }

  Future<void> _saveYear() async {
    final int? y = parseBirthYear(_year);
    if (y == null) {
      setState(() => _error = context.t('studentInfo.feedback.invalidBirthYear'));
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      await _service.saveBirthYear(_uid, y);
      if (mounted) setState(() => _yearHidden = true);
    } catch (_) {
      if (mounted) setState(() => _error = context.t('sp1.prompt.error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final StudentProfile? p = ref.watch(sessionProvider).studentProfile;
    if (p == null) return const SizedBox.shrink();
    if (_uid != p.uid) {
      _uid = p.uid;
      if (widget.debugFlags == null) _loadSnoozes(p.uid);
    }
    final ProfileFeatureFlags f = widget.debugFlags ?? ref.watch(profileFeatureFlagsProvider).value ?? const ProfileFeatureFlags();
    final int nowMs = DateTime.now().millisecondsSinceEpoch;
    final Map<String, dynamic> m = p.statusMap;
    final String? kind = _statusHidden
        ? null
        : profilePromptKind(m, enabled: f.profileStatus, nowMs: nowMs, snoozedUntilMs: _statusSnooze, eduVerify: f.eduVerify);
    final bool year = !_yearHidden && _yearSnooze <= nowMs && needsBirthYear(m, enabled: f.demographics);
    if (kind == null && !year) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      if (kind != null)
        _card(
          key: const Key('profilePrompt'),
          title: context.t(kind == 'migrated' ? 'prf.prompt.title' : 'prf.eduPrompt.title'),
          body: context.t(kind == 'migrated' ? 'prf.prompt.migrated' : 'prf.eduPrompt.body'),
          actions: <Widget>[
            FilledButton(
              onPressed: () => context.go(Routes.studentAccount),
              child: Text(context.t(kind == 'migrated' ? 'prf.prompt.cta' : 'prf.eduPrompt.cta')),
            ),
            TextButton(
              onPressed: () async {
                setState(() => _statusHidden = true);
                await ProfileFeaturesService.snooze(_statusKey);
                // Eski kartın kalıcı kapatma alanı (web ile aynı).
                if (kind == 'migrated' || needsStatusPrompt(m, enabled: f.profileStatus)) {
                  try {
                    await _service.dismissStatusPrompt(p.uid);
                  } catch (_) {}
                }
              },
              child: Text(context.t('prf.eduPrompt.dismiss')),
            ),
          ],
        ),
      if (year)
        _card(
          key: const Key('birthYearPrompt'),
          title: context.t('sp1.prompt.title'),
          body: context.t('sp1.prompt.body'),
          extra: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: BirthYearField(value: _year, enabled: !_saving, onChanged: (int? v) => setState(() => _year = v)),
          ),
          error: _error,
          actions: <Widget>[
            FilledButton(onPressed: _saving ? null : _saveYear, child: Text(context.t('sp1.prompt.save'))),
            TextButton(
              onPressed: () async {
                setState(() => _yearHidden = true);
                await ProfileFeaturesService.snooze(_yearKey);
              },
              child: Text(context.t('sp1.prompt.later')),
            ),
          ],
        ),
    ]);
  }

  Widget _card({required Key key, required String title, required String body, required List<Widget> actions, Widget? extra, String error = ''}) => Container(
        key: key,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: BrandColors.red.withValues(alpha: 0.05),
          border: Border.all(color: BrandColors.red.withValues(alpha: 0.3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
          Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(body, style: TextStyle(fontSize: 13.5, height: 1.4, color: context.inkMuted)),
          ?extra,
          if (error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(error, style: const TextStyle(color: BrandColors.danger))),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ]),
      );
}
