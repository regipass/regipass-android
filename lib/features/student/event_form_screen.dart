/// İP-FORM (mobil): katılımcının kayıt / başvuru formu.
///
/// Web karşılığı: js/modules/eventform/form-fill.js#openEventForm. Kayıttan
/// hemen önce açılır; "Devam et" cevapları döndürür, kayıt çağrısı
/// `formAnswers` ile gider. Dosya sorusu mobilde yok: zorunlu dosya varsa
/// kişi web'e yönlendirilir (bkz. [EventForm.needsWeb]).
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../domain/event_form.dart';
import '../../l10n/app_strings.dart';
import '../../services/firebase_refs.dart';
import '../shared/common_widgets.dart';

/// Form, seçenek doluluğu ve anahtarlar (app_config/features.customForms).
class EventFormService {
  const EventFormService({this.db});
  final FirebaseFirestore? db;
  FirebaseFirestore get _db => db ?? fbDb;

  Future<bool> formsOn() async {
    try {
      final Snap s = await _db.collection('app_config').doc('features').get();
      return s.data()?['customForms'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<EventForm?> load(String eventId) async {
    final Snap s = await _db.collection('event_forms').doc(eventId).get();
    final Map<String, dynamic>? d = s.data();
    return d == null ? null : EventForm.fromMap(d);
  }

  Future<Set<String>> fullOptions(String eventId) async {
    try {
      final QSnap qs = await _db.collection('event_form_quota').where('eventId', isEqualTo: eventId).get();
      return fullOptionsFrom(qs.docs.map((QueryDocumentSnapshot<Map<String, dynamic>> d) => d.data()));
    } catch (_) {
      return <String>{}; // doluluk okunamazsa sunucu yine denetler
    }
  }
}

/// Formu tam ekran açar; vazgeçerse null, gönderirse doğrulanmış cevaplar.
Future<Map<String, Object?>?> openEventFormScreen(
  BuildContext context, {
  required String eventTitle,
  required EventForm form,
  Set<String> full = const <String>{},
}) =>
    Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute<Map<String, Object?>>(
        fullscreenDialog: true,
        builder: (_) => EventFormScreen(eventTitle: eventTitle, form: form, full: full),
      ),
    );

class EventFormScreen extends StatefulWidget {
  const EventFormScreen({super.key, required this.eventTitle, required this.form, this.full = const <String>{}, this.initial = const <String, Object?>{}});
  final String eventTitle;
  final EventForm form;
  final Set<String> full;
  final Map<String, Object?> initial;

  @override
  State<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends State<EventFormScreen> {
  late final Map<String, Object?> _answers = Map<String, Object?>.of(widget.initial);
  final Map<String, TextEditingController> _text = <String, TextEditingController>{};
  final Map<String, GlobalKey> _keys = <String, GlobalKey>{};
  String _errorQ = '';
  String _error = '';

  EventForm get form => widget.form;

  @override
  void dispose() {
    for (final TextEditingController c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctl(FormQuestion q) => _text.putIfAbsent(q.id, () => TextEditingController(text: _answers[q.id] == null ? '' : '${_answers[q.id]}'));

  void _set(String id, Object? v) => setState(() {
        _answers[id] = v;
        if (_errorQ == id) {
          _errorQ = '';
          _error = '';
        }
      });

  void _submit() {
    for (final MapEntry<String, TextEditingController> e in _text.entries) {
      _answers[e.key] = e.value.text.trim();
    }
    final FormCheck check = validateAnswers(form, _answers);
    if (!check.ok) {
      setState(() {
        _errorQ = check.questionId;
        _error = context.t(formErrorKey(check.error));
      });
      final BuildContext? qc = _keys[check.questionId]?.currentContext;
      if (qc != null) Scrollable.ensureVisible(qc, alignment: 0.2, duration: const Duration(milliseconds: 250));
      return;
    }
    Navigator.of(context).pop(check.answers);
  }

  @override
  Widget build(BuildContext context) {
    final String lang = context.lang;
    final List<FormQuestion> shown = visibleQuestions(form, _answers);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t(form.application ? 'ff.titleApply' : 'ff.title')),
        leading: IconButton(key: const Key('efClose'), icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop()),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            Text(widget.eventTitle, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            if (form.introIn(lang).isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(form.introIn(lang), style: TextStyle(color: context.inkBody, height: 1.4)),
            ],
            if (form.application) ...<Widget>[
              const SizedBox(height: 10),
              FeedbackBanner(message: context.t('ff.applyNote'), tone: FeedbackTone.info),
            ],
            const SizedBox(height: 8),
            Text(context.t('ff.profileNote'), style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
            const SizedBox(height: 12),
            for (final FormQuestion q in shown) _question(q, lang),
            if (form.noticeIn(lang).isNotEmpty)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(context.t('ff.notice'), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  children: <Widget>[Text(form.noticeIn(lang), style: TextStyle(fontSize: 12.5, color: context.inkBody, height: 1.4))],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('efSubmit'),
              onPressed: _submit,
              child: Text(context.t(form.application ? 'ff.submitApply' : 'ff.submit')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _question(FormQuestion q, String lang) {
    final GlobalKey key = _keys.putIfAbsent(q.id, GlobalKey.new);
    if (q.type == 'info') {
      return Container(
        key: key,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: context.subtleFill, borderRadius: BorderRadius.circular(10)),
        child: Text(q.labelIn(lang), style: TextStyle(color: context.inkBody, height: 1.4)),
      );
    }
    final bool hasError = _errorQ == q.id;
    final Widget title = Text.rich(TextSpan(children: <InlineSpan>[
      TextSpan(text: q.labelIn(lang), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5)),
      if (q.required) const TextSpan(text: ' *', style: TextStyle(color: BrandColors.danger, fontWeight: FontWeight.w700)),
    ]));
    final String help = q.helpIn(lang);
    return Padding(
      key: key,
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        if (q.type != 'consent') title,
        if (help.isNotEmpty && q.type != 'consent') ...<Widget>[
          const SizedBox(height: 2),
          Text(help, style: TextStyle(fontSize: 12.5, color: context.inkMuted)),
        ],
        const SizedBox(height: 6),
        _input(q, lang, title),
        if (hasError) ...<Widget>[
          const SizedBox(height: 4),
          Text(_error, key: Key('efErr-${q.id}'), style: const TextStyle(color: BrandColors.danger, fontSize: 12.5)),
        ],
      ]),
    );
  }

  bool _isFull(FormQuestion q, FormOption o) => widget.full.contains('${q.id}__${o.id}');

  String _optLabel(FormQuestion q, FormOption o, String lang) =>
      _isFull(q, o) ? '${o.labelIn(lang)} (${context.t('ff.optionFull')})' : o.labelIn(lang);

  Widget _input(FormQuestion q, String lang, Widget title) {
    switch (q.type) {
      case 'short':
      case 'paragraph':
      case 'email':
      case 'phone':
      case 'url':
      case 'number':
        return TextField(
          key: Key('ef-${q.id}'),
          controller: _ctl(q),
          minLines: q.type == 'paragraph' ? 3 : 1,
          maxLines: q.type == 'paragraph' ? 6 : 1,
          maxLength: q.type == 'short' || q.type == 'paragraph' ? (q.maxLength ?? (q.type == 'short' ? 200 : 2000)) : null,
          keyboardType: switch (q.type) {
            'email' => TextInputType.emailAddress,
            'phone' => TextInputType.phone,
            'url' => TextInputType.url,
            'number' => const TextInputType.numberWithOptions(decimal: true, signed: true),
            'paragraph' => TextInputType.multiline,
            _ => TextInputType.text,
          },
          decoration: InputDecoration(isDense: true, counterText: '', hintText: q.type == 'url' ? 'https://' : null),
          onChanged: (_) {
            if (_errorQ == q.id) setState(() => _errorQ = '');
          },
        );
      case 'single':
        return Column(children: <Widget>[
          for (final FormOption o in q.options)
            RadioListTile<String>(
              key: Key('ef-${q.id}-${o.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              value: o.id,
              groupValue: _answers[q.id] as String?,
              title: Text(_optLabel(q, o, lang)),
              onChanged: _isFull(q, o) ? null : (String? v) => _set(q.id, v),
            ),
        ]);
      case 'multi':
        final List<String> picked = (_answers[q.id] as List<Object?>? ?? const <Object?>[]).map((Object? e) => '$e').toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          for (final FormOption o in q.options)
            CheckboxListTile(
              key: Key('ef-${q.id}-${o.id}'),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: picked.contains(o.id),
              title: Text(_optLabel(q, o, lang)),
              onChanged: _isFull(q, o) && !picked.contains(o.id)
                  ? null
                  : (bool? v) => _set(q.id, v == true ? <String>[...picked, o.id] : picked.where((String x) => x != o.id).toList()),
            ),
          if (q.maxPick != null)
            Text(context.t('ff.maxPick', <String, Object?>{'n': q.maxPick}), style: TextStyle(fontSize: 12, color: context.inkMuted)),
        ]);
      case 'dropdown':
        return DropdownButtonFormField<String>(
          key: Key('ef-${q.id}'),
          initialValue: _answers[q.id] as String?,
          isExpanded: true,
          hint: Text(context.t('ff.choose')),
          items: <DropdownMenuItem<String>>[
            for (final FormOption o in q.options)
              DropdownMenuItem<String>(value: o.id, enabled: !_isFull(q, o), child: Text(_optLabel(q, o, lang))),
          ],
          onChanged: (String? v) => _set(q.id, v),
        );
      case 'scale':
        final int lo = (q.min ?? 1).toInt(), hi = (q.max ?? 5).toInt();
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
          Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
            for (int n = lo; n <= hi; n += 1)
              ChoiceChip(
                key: Key('ef-${q.id}-$n'),
                label: Text('$n'),
                selected: _answers[q.id] == n,
                onSelected: (_) => _set(q.id, n),
              ),
          ]),
          if (q.minLabel.isNotEmpty || q.maxLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('$lo: ${q.minLabel}   ·   $hi: ${q.maxLabel}', style: TextStyle(fontSize: 12, color: context.inkMuted)),
            ),
        ]);
      case 'date':
        final String v = '${_answers[q.id] ?? ''}';
        return OutlinedButton.icon(
          key: Key('ef-${q.id}'),
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(v.isEmpty ? context.t('ff.choose') : v),
          onPressed: () async {
            final DateTime now = DateTime.now();
            final DateTime? d = await showDatePicker(
              context: context,
              initialDate: DateTime.tryParse(v) ?? now,
              firstDate: DateTime(1900),
              lastDate: DateTime(2100),
            );
            if (d != null) _set(q.id, '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
          },
        );
      case 'consent':
        return CheckboxListTile(
          key: Key('ef-${q.id}'),
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _answers[q.id] == true,
          title: title,
          subtitle: q.helpIn(lang).isEmpty ? null : Text(q.helpIn(lang)),
          onChanged: (bool? v) => _set(q.id, v == true ? true : null),
        );
      case 'file':
        return Text(context.t('m3.ff.fileWeb'), style: TextStyle(fontSize: 12.5, color: context.inkMuted));
      default:
        return const SizedBox.shrink();
    }
  }
}
