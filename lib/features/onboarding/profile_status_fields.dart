/// İP-M2 (Mobil 2): kayıt ve "Bilgileri Düzenle" formundaki yeni parçalar.
///   ProfileStatusSelector — "Durumun" (öğrenci / mezun / çalışan / akademisyen / diğer) + "Şimdilik atla"
///   BirthYearField        — doğum yılı (yalnız yıl; İP-SP1)
///   EduVerifyBox          — okul e-postası: adres → kod → doğrula (İP-EDU)
/// Web: js/modules/profile/profile-status-form.js, edu-verify-box.js.
library;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../domain/profile_status.dart';
import '../../l10n/app_strings.dart';
import '../../models/profiles.dart';
import '../../services/profile_features_service.dart';

class ProfileStatusSelector extends StatelessWidget {
  const ProfileStatusSelector({super.key, required this.value, required this.onChanged, this.enabled = true});
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bool skipped = value == kSkippedStatus;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
      Text(context.t('prf.status.label'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
        for (final String s in kProfileStatuses)
          ChoiceChip(
            key: Key('status-$s'),
            label: Text(context.t('prf.status.$s')),
            selected: value == s,
            onSelected: enabled ? (_) => onChanged(s) : null,
          ),
      ]),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const Key('status-skip'),
          onPressed: enabled ? () => onChanged(skipped ? '' : kSkippedStatus) : null,
          child: Text(context.t('prf.skip.action')),
        ),
      ),
      if (skipped)
        Text(context.t('prf.skip.hint'), style: TextStyle(fontSize: 12.5, height: 1.4, color: context.inkMuted)),
    ]);
  }
}

/// Açılır liste (eğitim seviyesi, sektör, doğum yılı).
class PickField<T> extends StatelessWidget {
  const PickField({super.key, required this.label, required this.value, required this.items, required this.onChanged, this.enabled = true, this.hint});
  final String label;
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final bool enabled;
  final String? hint;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<T>(
        initialValue: items.any(((T, String) i) => i.$1 == value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        hint: hint == null ? null : Text(hint!),
        items: <DropdownMenuItem<T>>[for (final (T, String) i in items) DropdownMenuItem<T>(value: i.$1, child: Text(i.$2))],
        onChanged: enabled ? onChanged : null,
      );
}

class BirthYearField extends StatelessWidget {
  const BirthYearField({super.key, required this.value, required this.onChanged, this.enabled = true});
  final int? value;
  final ValueChanged<int?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) => PickField<int>(
        key: const Key('birthYearField'),
        label: context.t('form.birthYear'),
        hint: context.t('form.birthYearPlaceholder'),
        value: value,
        enabled: enabled,
        items: <(int, String)>[for (final int y in birthYearOptions()) (y, '$y')],
        onChanged: onChanged,
      );
}

/// Okul e-postası doğrulama kutusu. Sunucu doğrulayınca profile yazar (istemci yazamaz).
class EduVerifyBox extends StatefulWidget {
  const EduVerifyBox({
    super.key,
    required this.status,
    required this.university,
    this.verifiedUntilMs,
    this.verifiedUniversity = '',
    this.mismatch = false,
    this.service,
    this.onVerified,
  });
  final String status;
  final String university;
  final int? verifiedUntilMs;
  final String verifiedUniversity;
  final bool mismatch;
  final ProfileFeaturesService? service;
  final VoidCallback? onVerified;

  @override
  State<EduVerifyBox> createState() => _EduVerifyBoxState();
}

class _EduVerifyBoxState extends State<EduVerifyBox> {
  late final ProfileFeaturesService _service = widget.service ?? ProfileFeaturesService();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  ({String text, bool error})? _msg;
  ({String university, int untilMs})? _done;

  @override
  void initState() {
    super.initState();
    final int? until = widget.verifiedUntilMs;
    if (until != null && until > DateTime.now().millisecondsSinceEpoch && !widget.mismatch) {
      _done = (university: widget.verifiedUniversity, untilMs: until);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  String _err(Object e) {
    if (e is EduCallError) {
      final ({String key, Map<String, Object?> params}) x = eduErrorText(e.reason, e.details, e.code);
      return context.t(x.key, x.params);
    }
    return context.t('edu.err.generic');
  }

  Future<void> _send() async {
    if (!isValidEduEmail(_email.text)) {
      setState(() => _msg = (text: context.t('edu.err.invalid'), error: true));
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final Map<String, dynamic> r = await _service.sendEduCode(_email.text, university: widget.university, status: widget.status);
      if (!mounted) return;
      if (r['status'] == 'already-verified') {
        setState(() => _done = (university: '${r['university'] ?? ''}', untilMs: (r['untilMs'] as num?)?.toInt() ?? 0));
        widget.onVerified?.call();
        return;
      }
      final String masked = '${r['masked'] ?? _email.text}';
      final String uni = '${r['university'] ?? ''}';
      setState(() {
        _codeSent = true;
        _msg = (
          text: '${context.t('edu.sent', <String, Object?>{'masked': masked})}${uni.isNotEmpty ? ' ${context.t('edu.sentUni', <String, Object?>{'university': uni})}' : ''}',
          error: false,
        );
      });
    } catch (e) {
      if (mounted) setState(() => _msg = (text: _err(e), error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    final String code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      setState(() => _msg = (text: context.t('edu.err.format'), error: true));
      return;
    }
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      final Map<String, dynamic> r = await _service.verifyEduCode(code);
      if (!mounted) return;
      setState(() => _done = (university: '${r['university'] ?? ''}', untilMs: (r['untilMs'] as num?)?.toInt() ?? 0));
      widget.onVerified?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() => _msg = (text: _err(e), error: true));
      if (e is EduCallError && <String>['edu-too-many-attempts', 'edu-code-expired', 'edu-no-code'].contains(e.reason)) _code.clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ({String university, int untilMs})? done = _done;
    return Container(
      key: const Key('eduVerifyBox'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: done != null ? BrandColors.success.withValues(alpha: 0.5) : context.inkMuted.withValues(alpha: 0.25)),
        color: done != null ? BrandColors.success.withValues(alpha: 0.05) : null,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: <Widget>[
        Text(context.t(done != null ? 'edu.account.title' : 'edu.title'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 6),
        if (done != null)
          Row(children: <Widget>[
            const Icon(Icons.verified, color: BrandColors.success),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(context.t(widget.status == 'academic' ? 'edu.badge.academic' : 'edu.badge.student'),
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BrandColors.success)),
                if (done.untilMs > 0)
                  Text(
                    context.t('edu.doneUntil', <String, Object?>{
                      'university': done.university,
                      'date': DateFormat('d MMMM y', context.lang == 'en' ? 'en_GB' : 'tr_TR').format(DateTime.fromMillisecondsSinceEpoch(done.untilMs)),
                    }),
                    style: TextStyle(fontSize: 12.5, color: context.inkMuted),
                  ),
              ]),
            ),
          ])
        else ...<Widget>[
          if (widget.mismatch)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(context.t('edu.account.mismatch'), style: const TextStyle(fontSize: 13, color: Color(0xFF8A5300))),
            ),
          Text(context.t(widget.status == 'academic' ? 'edu.leadAcademic' : 'edu.lead'), style: TextStyle(fontSize: 13, height: 1.4, color: context.inkMuted)),
          const SizedBox(height: 10),
          TextField(
            key: const Key('eduEmail'),
            controller: _email,
            readOnly: _codeSent,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(labelText: context.t('edu.email'), hintText: context.t('edu.emailPh')),
            onSubmitted: (_) => _send(),
          ),
          if (_codeSent) ...<Widget>[
            const SizedBox(height: 10),
            TextField(
              key: const Key('eduCode'),
              controller: _code,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(labelText: context.t('edu.code'), counterText: ''),
              onChanged: (String v) {
                if (v.replaceAll(RegExp(r'\D'), '').length == 6) _verify();
              },
            ),
          ],
          const SizedBox(height: 10),
          FilledButton(
            key: const Key('eduAction'),
            onPressed: _busy ? null : (_codeSent ? _verify : _send),
            child: Text(_busy
                ? context.t(_codeSent ? 'edu.verifying' : 'edu.sending')
                : context.t(_codeSent ? 'edu.verify' : 'edu.send')),
          ),
          if (_codeSent)
            Wrap(spacing: 4, children: <Widget>[
              TextButton(onPressed: _busy ? null : _send, child: Text(context.t('edu.resend'))),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _codeSent = false;
                          _code.clear();
                          _msg = null;
                        }),
                child: Text(context.t('edu.change')),
              ),
            ]),
        ],
        if (_msg != null && done == null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_msg!.text, key: const Key('eduMsg'), style: TextStyle(fontSize: 13, color: _msg!.error ? BrandColors.danger : context.inkMuted)),
          ),
        const SizedBox(height: 8),
        Text(context.t('edu.privacy'), style: TextStyle(fontSize: 11.5, height: 1.35, color: context.inkMuted)),
      ]),
    );
  }
}

/// Durum + duruma ait ek alanların durumu (Profilim düzenleme formunda kullanılır).
class StatusFormController {
  String status = '';
  String educationLevel = '';
  String sector = '';
  int? birthYear;
  final TextEditingController graduationYear = TextEditingController();
  final TextEditingController employer = TextEditingController();
  final TextEditingController unit = TextEditingController();

  void prefill(StudentProfile p) {
    status = p.status == kSkippedStatus ? kSkippedStatus : resolveProfileStatus(p.statusMap);
    educationLevel = p.educationLevel;
    sector = p.sector;
    birthYear = parseBirthYear(p.birthYear);
    graduationYear.text = p.graduationYear?.toString() ?? '';
    employer.text = p.employer;
    unit.text = p.unit;
  }

  void dispose() {
    graduationYear.dispose();
    employer.dispose();
    unit.dispose();
  }

  /// Formda görünen temel alanlar (anahtar kapalıyken öğrenci alanları).
  List<String> shown(ProfileFeatureFlags f) =>
      f.profileStatus ? visibleFieldsFor(status, educationLevel) : const <String>['city', 'university', 'department', 'studentNumber', 'classYear'];

  /// Kaydedilecek ek alanlar ya da hata anahtarı.
  ({String? errorKey, Map<String, Object?> extra}) build(ProfileFeatureFlags f, Map<String, Object?> base) {
    Map<String, Object?> extra = <String, Object?>{};
    if (f.demographics) {
      if (parseBirthYear(birthYear) == null) return (errorKey: 'studentInfo.feedback.invalidBirthYear', extra: extra);
      extra['birthYear'] = birthYear;
    }
    if (!f.profileStatus) return (errorKey: null, extra: extra);
    final StatusPayload p = buildStatusPayload(status, <String, Object?>{
      ...base,
      'educationLevel': educationLevel,
      'graduationYear': graduationYear.text,
      'employer': employer.text,
      'sector': sector,
      'unit': unit.text,
    });
    if (!p.ok) return (errorKey: p.errorKey, extra: extra);
    extra = <String, Object?>{...extra, ...p.values};
    return (errorKey: null, extra: extra);
  }
}

/// Eğitim seviyesi, mezuniyet yılı, kurum, sektör, birim (duruma göre).
class StatusExtraFields extends StatelessWidget {
  const StatusExtraFields({super.key, required this.c, required this.shown, required this.onChanged, this.enabled = true});
  final StatusFormController c;
  final List<String> shown;
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final List<Widget> out = <Widget>[];
    void gap() => out.add(const SizedBox(height: 12));
    if (shown.contains('educationLevel')) {
      out.add(PickField<String>(
        key: const Key('educationLevelField'),
        label: context.t('prf.edu.label'),
        hint: context.t('prf.edu.select'),
        value: c.educationLevel.isEmpty ? null : c.educationLevel,
        enabled: enabled,
        items: <(String, String)>[for (final String l in educationLevelsFor(c.status)) (l, context.t('prf.edu.$l'))],
        onChanged: (String? v) {
          c.educationLevel = v ?? '';
          onChanged();
        },
      ));
      gap();
    }
    if (shown.contains('graduationYear')) {
      out.add(TextField(
        key: const Key('graduationYearField'),
        controller: c.graduationYear,
        enabled: enabled,
        keyboardType: TextInputType.number,
        maxLength: 4,
        decoration: InputDecoration(labelText: '${context.t('prf.graduationYear')} ${context.t('prf.optional')}', hintText: context.t('prf.graduationYearPh'), counterText: ''),
      ));
      gap();
    }
    if (shown.contains('employer')) {
      out.add(TextField(
        key: const Key('employerField'),
        controller: c.employer,
        enabled: enabled,
        maxLength: kProfileTextMax,
        decoration: InputDecoration(labelText: '${context.t('prf.employer')} ${context.t('prf.optional')}', hintText: context.t('prf.employerPh'), counterText: ''),
      ));
      gap();
    }
    if (shown.contains('sector')) {
      out.add(PickField<String>(
        key: const Key('sectorField'),
        label: '${context.t('prf.sector')} ${context.t('prf.optional')}',
        hint: context.t('prf.sector.select'),
        value: c.sector.isEmpty ? null : c.sector,
        enabled: enabled,
        items: <(String, String)>[for (final String s in kSectors) (s, context.t('prf.sector.$s'))],
        onChanged: (String? v) {
          c.sector = v ?? '';
          onChanged();
        },
      ));
      gap();
    }
    if (shown.contains('unit')) {
      out.add(TextField(
        key: const Key('unitField'),
        controller: c.unit,
        enabled: enabled,
        maxLength: kProfileTextMax,
        decoration: InputDecoration(labelText: context.t('prf.unit'), hintText: context.t('prf.unitPh'), counterText: ''),
      ));
      gap();
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}
