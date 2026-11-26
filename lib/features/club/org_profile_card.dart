/// İP-OP (Oturum 4b): organizatör Hesabım › "Organizatör profilin" kartı.
///
/// Kullanıcı adı (onaysız, 30 günde bir; üniversite ve resmî adlar yasak),
/// kısa tanıtım ve Instagram (onaylıda yönetici onayına gider). Web:
/// js/pages/club-handle-section.js + club-account.js. Yalnız orgProfile
/// anahtarı açık ve organizatör onaylıyken görünür.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/university_handles.dart';
import '../../domain/org_profile.dart';
import '../../l10n/app_strings.dart';
import '../../models/profiles.dart';
import '../../services/club_profile_change_service.dart';
import '../../services/firebase_refs.dart';
import '../../state/providers.dart';
import '../shared/common_widgets.dart';
import '../student/student_providers.dart';

class OrgProfileCard extends ConsumerStatefulWidget {
  const OrgProfileCard({required this.profile, super.key});

  final ClubProfile profile;

  @override
  ConsumerState<OrgProfileCard> createState() => _OrgProfileCardState();
}

class _OrgProfileCardState extends ConsumerState<OrgProfileCard> {
  final TextEditingController _handle = TextEditingController();
  final TextEditingController _bio = TextEditingController();
  final TextEditingController _instagram = TextEditingController();
  Timer? _timer;
  String _current = '';
  String _bioNow = '';
  String _igNow = '';
  bool _loaded = false;
  bool _savingHandle = false;
  bool _savingBio = false;
  String _handleMsg = '';
  FeedbackTone _handleTone = FeedbackTone.info;
  String _bioMsg = '';
  FeedbackTone _bioTone = FeedbackTone.info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _handle.dispose();
    _bio.dispose();
    _instagram.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final String uid = widget.profile.uid;
    try {
      final List<DocumentSnapshot<Map<String, dynamic>>> snaps =
          await Future.wait(<Future<DocumentSnapshot<Map<String, dynamic>>>>[
            fbDb.collection('club_handles').doc(uid).get(),
            clubProfileDoc(uid).get(),
          ]);
      final String h = (snaps[0].data()?['handle'] as String?) ?? '';
      final Map<String, dynamic> p = snaps[1].data() ?? <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _current = h;
        _handle.text = h;
        _bioNow = (p['bio'] as String?) ?? '';
        _igNow = (p['instagram'] as String?) ?? '';
        _bio.text = _bioNow;
        _instagram.text = _igNow.isEmpty ? '' : '@$_igNow';
        _loaded = true;
        if (h.isEmpty) {
          final String s = slugifyHandle(widget.profile.clubName);
          _handleMsg = context.t('org.handle.suggest', <String, Object?>{
            'h': s.isEmpty ? 'eczacilik-kulubu' : s,
          });
        }
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  String _reasonText(String? reason, [int? retryAtMs]) {
    if (reason == 'handle-cooldown' && retryAtMs != null) {
      final DateTime d = DateTime.fromMillisecondsSinceEpoch(retryAtMs);
      return context.t('org.handle.err.cooldown', <String, Object?>{
        'date': '${d.day}.${d.month.toString().padLeft(2, '0')}.${d.year}',
      });
    }
    final String key = 'org.handle.err.${reason ?? 'invalid'}';
    final String text = context.t(key);
    return text == key ? context.t('org.handle.err.invalid') : text;
  }

  void _onHandleChanged(String value) {
    _timer?.cancel();
    final String h = slugifyHandle(value);
    if (value.isEmpty || h == _current) {
      setState(() => _handleMsg = '');
      return;
    }
    final String? local = organizerHandleBlock(h, kUniversityHandleCores);
    if (local != null) {
      setState(() {
        _handleMsg = _reasonText(local);
        _handleTone = FeedbackTone.error;
      });
      return;
    }
    setState(() {
      _handleMsg = context.t('org.handle.checking');
      _handleTone = FeedbackTone.info;
    });
    _timer = Timer(const Duration(milliseconds: 400), () async {
      try {
        final HttpsCallableResult<Object?> r = await fbFunctions
            .httpsCallable('clubCheckOrgHandle')
            .call(<String, Object>{'handle': h});
        final Map<Object?, Object?> d =
            (r.data as Map<Object?, Object?>?) ?? <Object?, Object?>{};
        if (!mounted || slugifyHandle(_handle.text) != h) return;
        setState(() {
          if (d['ok'] == true) {
            _handleMsg = context.t('org.handle.ok', <String, Object?>{'h': h});
            _handleTone = FeedbackTone.success;
          } else {
            _handleMsg = _reasonText(
              d['reason'] as String?,
              (d['retryAtMs'] as num?)?.toInt(),
            );
            _handleTone = FeedbackTone.error;
          }
        });
      } catch (_) {
        if (mounted) setState(() => _handleMsg = '');
      }
    });
  }

  Future<void> _saveHandle() async {
    final String h = slugifyHandle(_handle.text);
    if (h == _current) return;
    final String? local = organizerHandleBlock(h, kUniversityHandleCores);
    if (local != null) {
      setState(() {
        _handleMsg = _reasonText(local);
        _handleTone = FeedbackTone.error;
      });
      return;
    }
    final bool ok =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext c) => AlertDialog(
            content: Text(
              _current.isEmpty
                  ? context.t('org.handle.confirmFirst', <String, Object?>{
                      'h': h,
                    })
                  : context.t('org.handle.confirmChange', <String, Object?>{
                      'h': h,
                      'old': _current,
                    }),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(c).pop(false),
                child: Text(context.t('common.cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(c).pop(true),
                child: Text(context.t('org.handle.save')),
              ),
            ],
          ),
        ) ??
        false;
    if (!ok || !mounted) return;
    setState(() => _savingHandle = true);
    try {
      await fbFunctions.httpsCallable('clubSetOrgHandle').call(<String, Object>{
        'handle': h,
      });
      if (!mounted) return;
      setState(() {
        _current = h;
        _handle.text = h;
        _handleMsg = context.t('org.handle.saved', <String, Object?>{'h': h});
        _handleTone = FeedbackTone.success;
      });
    } on FirebaseFunctionsException catch (e) {
      final Object? d = e.details;
      final String? reason = d is Map ? d['reason'] as String? : null;
      final int? retry = d is Map ? (d['retryAtMs'] as num?)?.toInt() : null;
      if (!mounted) return;
      setState(() {
        _handleMsg = _reasonText(reason, retry);
        _handleTone = FeedbackTone.error;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _handleMsg = context.t('feedback.saveErrorRetry');
        _handleTone = FeedbackTone.error;
      });
    } finally {
      if (mounted) setState(() => _savingHandle = false);
    }
  }

  String? _cleanInstagram(String value) {
    String v = value.trim();
    v = v
        .replaceFirst(
          RegExp(r'^https?://(www\.)?instagram\.com/', caseSensitive: false),
          '',
        )
        .replaceFirst(RegExp(r'^instagram\.com/', caseSensitive: false), '')
        .replaceFirst(RegExp('^@'), '');
    v = v.split(RegExp(r'[/?#]')).first;
    if (v.isEmpty) return '';
    return RegExp(r'^[A-Za-z0-9._]{1,30}$').hasMatch(v) ? v : null;
  }

  Future<void> _saveBio() async {
    final String bio = _bio.text.trim();
    final String? ig = _cleanInstagram(_instagram.text);
    if (ig == null) {
      setState(() {
        _bioMsg = context.t('org.form.instagramInvalid');
        _bioTone = FeedbackTone.error;
      });
      return;
    }
    final Map<String, Object> changes = <String, Object>{
      if (bio.isNotEmpty && bio != _bioNow) 'bio': bio,
      if (ig.isNotEmpty && ig != _igNow) 'instagram': ig,
    };
    if (changes.isEmpty) return;
    setState(() => _savingBio = true);
    try {
      final String status = await ref
          .read(clubProfileChangeServiceProvider)
          .request(changes);
      if (!mounted) return;
      setState(() {
        _bioMsg = context.t(
          status == 'applied' ? 'org.bio.saved' : 'org.bio.sentForReview',
        );
        _bioTone = FeedbackTone.success;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _bioMsg = context.t('feedback.saveErrorRetry');
        _bioTone = FeedbackTone.error;
      });
    } finally {
      if (mounted) setState(() => _savingBio = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool on = ref.watch(orgProfileFlagProvider).value == true;
    if (!on || !_loaded || widget.profile.clubStatus != 'approved') {
      return const SizedBox.shrink();
    }
    return Container(
      key: const ValueKey<String>('org-profile-card'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            context.t('org.handle.title'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            context.t('org.handle.help'),
            style: TextStyle(fontSize: 13, color: context.inkMuted),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey<String>('org-handle-field'),
            controller: _handle,
            onChanged: _onHandleChanged,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 24,
            decoration: InputDecoration(
              counterText: '',
              prefixText: '@',
              labelText: context.t('org.handle.label'),
            ),
          ),
          if (_handleMsg.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            FeedbackBanner(message: _handleMsg, tone: _handleTone),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _savingHandle ? null : _saveHandle,
              child: Text(context.t('org.handle.save')),
            ),
          ),
          const Divider(height: 28),
          TextField(
            key: const ValueKey<String>('org-bio-field'),
            controller: _bio,
            maxLength: 150,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: context.t('org.form.bio'),
              hintText: context.t('org.form.bioPlaceholder'),
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _instagram,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: context.t('org.form.instagram'),
              hintText: '@kullaniciadi',
            ),
          ),
          if (_bioMsg.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            FeedbackBanner(message: _bioMsg, tone: _bioTone),
          ],
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _savingBio ? null : _saveBio,
              child: Text(context.t('org.handle.save')),
            ),
          ),
        ],
      ),
    );
  }
}
