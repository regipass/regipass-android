/// İP-FORM (mobil): organizatörün özel kayıt formu — saf kurallar.
///
/// Web ve sunucuyla AYNI kurallar: Regipass-Web js/modules/eventform/form-core.js
/// (visibleQuestions, validateAnswers, localized). Form `event_forms/{eventId}`
/// (herkese açık okunur, yalnız sunucu yazar); seçenek doluluğu
/// `event_form_quota` ({eventId, q, o, count, quota}). Cevaplar kayıtta
/// `formAnswers` olarak gider; sunucu yeniden doğrular.
library;

const List<String> kChoiceTypes = <String>['single', 'multi', 'dropdown'];

/// Mobilde doldurulabilen türler (dosya hariç; dosya yüklemesi web'de).
const List<String> kFormTypes = <String>[
  'short', 'paragraph', 'single', 'multi', 'dropdown', 'scale', 'date',
  'email', 'phone', 'number', 'url', 'consent', 'info', 'file',
];

String _s(Object? v) => v is String ? v : '';
num? _n(Object? v) => v is num ? v : null;

class FormOption {
  const FormOption({required this.id, required this.label, this.labelEn = '', this.quota = 0});
  factory FormOption.fromMap(Map<Object?, Object?> m) =>
      FormOption(id: _s(m['id']), label: _s(m['label']), labelEn: _s(m['labelEn']), quota: _n(m['quota'])?.toInt() ?? 0);
  final String id;
  final String label;
  final String labelEn;
  final int quota;
  String labelIn(String lang) => lang == 'en' && labelEn.isNotEmpty ? labelEn : label;
}

class FormQuestion {
  const FormQuestion({
    required this.id,
    required this.type,
    required this.label,
    this.labelEn = '',
    this.help = '',
    this.helpEn = '',
    this.required = false,
    this.options = const <FormOption>[],
    this.maxPick,
    this.min,
    this.max,
    this.minLabel = '',
    this.maxLabel = '',
    this.maxLength,
    this.maxFiles = 1,
    this.showIfQ = '',
    this.showIfAny = const <String>[],
  });

  factory FormQuestion.fromMap(Map<Object?, Object?> m) {
    final Object? show = m['showIf'];
    final Map<Object?, Object?> si = show is Map ? show.cast<Object?, Object?>() : const <Object?, Object?>{};
    return FormQuestion(
      id: _s(m['id']),
      type: _s(m['type']),
      label: _s(m['label']),
      labelEn: _s(m['labelEn']),
      help: _s(m['help']),
      helpEn: _s(m['helpEn']),
      required: m['required'] == true,
      options: (m['options'] is List ? m['options'] as List<Object?> : const <Object?>[])
          .whereType<Map<Object?, Object?>>()
          .map(FormOption.fromMap)
          .toList(),
      maxPick: _n(m['maxPick'])?.toInt(),
      min: _n(m['min']),
      max: _n(m['max']),
      minLabel: _s(m['minLabel']),
      maxLabel: _s(m['maxLabel']),
      maxLength: _n(m['maxLength'])?.toInt(),
      maxFiles: _n(m['maxFiles'])?.toInt() ?? 1,
      showIfQ: _s(si['q']),
      showIfAny: (si['any'] is List ? si['any'] as List<Object?> : const <Object?>[]).map((Object? e) => '$e').toList(),
    );
  }

  final String id;
  final String type;
  final String label;
  final String labelEn;
  final String help;
  final String helpEn;
  final bool required;
  final List<FormOption> options;
  final int? maxPick;
  final num? min;
  final num? max;
  final String minLabel;
  final String maxLabel;
  final int? maxLength;
  final int maxFiles;
  final String showIfQ;
  final List<String> showIfAny;

  bool get isChoice => kChoiceTypes.contains(type);
  bool get answerless => type == 'info';
  String labelIn(String lang) => lang == 'en' && labelEn.isNotEmpty ? labelEn : label;
  String helpIn(String lang) => lang == 'en' && helpEn.isNotEmpty ? helpEn : help;
}

class EventForm {
  const EventForm({
    required this.questions,
    this.mode = 'direct',
    this.intro = '',
    this.introEn = '',
    this.notice = '',
    this.noticeEn = '',
    this.version = 1,
  });

  factory EventForm.fromMap(Map<String, dynamic> m) => EventForm(
        mode: _s(m['mode']) == 'application' ? 'application' : 'direct',
        questions: (m['questions'] is List ? m['questions'] as List<Object?> : const <Object?>[])
            .whereType<Map<Object?, Object?>>()
            .map(FormQuestion.fromMap)
            .where((FormQuestion q) => kFormTypes.contains(q.type) && q.id.isNotEmpty)
            .toList(),
        intro: _s(m['intro']),
        introEn: _s(m['introEn']),
        notice: _s(m['notice']),
        noticeEn: _s(m['noticeEn']),
        version: _n(m['version'])?.toInt() ?? 1,
      );

  final List<FormQuestion> questions;
  final String mode;
  final String intro;
  final String introEn;
  final String notice;
  final String noticeEn;
  final int version;

  bool get application => mode == 'application';
  bool get hasFiles => questions.any((FormQuestion q) => q.type == 'file');

  /// Zorunlu bir dosya sorusu: mobilde doldurulamaz → web'de tamamlanır.
  bool get needsWeb => questions.any((FormQuestion q) => q.type == 'file' && q.required);
  String introIn(String lang) => lang == 'en' && introEn.isNotEmpty ? introEn : intro;
  String noticeIn(String lang) => lang == 'en' && noticeEn.isNotEmpty ? noticeEn : notice;
}

/// Cevaplara göre görünen sorular (koşullu sorular dahil, sırayla) — form-core.js#visibleQuestions.
List<FormQuestion> visibleQuestions(EventForm form, Map<String, Object?> answers) {
  final Set<String> shown = <String>{};
  final List<FormQuestion> out = <FormQuestion>[];
  for (final FormQuestion q in form.questions) {
    if (q.showIfQ.isNotEmpty) {
      if (!shown.contains(q.showIfQ)) continue;
      final Object? v = answers[q.showIfQ];
      final List<String> picked = v is List ? v.map((Object? e) => '$e').toList() : (v == null ? const <String>[] : <String>['$v']);
      if (!picked.any(q.showIfAny.contains)) continue;
    }
    shown.add(q.id);
    out.add(q);
  }
  return out;
}

final RegExp _emailRe = RegExp(r'^[^\s@]{1,64}@[^\s@]{1,190}\.[^\s@]{2,24}$');
final RegExp _urlRe = RegExp(r'^https?:\/\/[^\s/$.?#][^\s]{1,1990}$', caseSensitive: false);
final RegExp _dateRe = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

bool _empty(Object? v) => v == null || v == '' || v == false || (v is List && v.isEmpty);

/// Doğrulama sonucu (form-core.js#validateAnswers ile aynı hata adları).
class FormCheck {
  const FormCheck({this.answers = const <String, Object?>{}, this.error = '', this.questionId = ''});
  final Map<String, Object?> answers;
  final String error;
  final String questionId;
  bool get ok => error.isEmpty;
}

FormCheck validateAnswers(EventForm form, Map<String, Object?> raw) {
  final Map<String, Object?> out = <String, Object?>{};
  for (final FormQuestion q in visibleQuestions(form, raw)) {
    if (q.answerless || q.type == 'file') continue; // dosya: web
    Object? v = raw[q.id];
    if (v is String) v = v.trim();
    if (_empty(v)) {
      if (q.required) return FormCheck(error: 'answer-required', questionId: q.id);
      continue;
    }
    FormCheck bad([String e = 'invalid-answer']) => FormCheck(error: e, questionId: q.id);
    switch (q.type) {
      case 'short':
      case 'paragraph':
        if (v is! String) return bad();
        final int limit = q.maxLength ?? (q.type == 'short' ? 200 : 2000);
        out[q.id] = v.length > limit ? v.substring(0, limit) : v;
      case 'single':
      case 'dropdown':
        if (!q.options.any((FormOption o) => o.id == '$v')) return bad();
        out[q.id] = '$v';
      case 'multi':
        if (v is! List) return bad();
        final Set<String> picks = v.map((Object? e) => '$e').toSet();
        if (!picks.every((String id) => q.options.any((FormOption o) => o.id == id))) return bad();
        if (q.maxPick != null && picks.length > q.maxPick!) return bad('too-many-picks');
        out[q.id] = q.options.map((FormOption o) => o.id).where(picks.contains).toList();
      case 'scale':
        final int? n = v is int ? v : int.tryParse('$v');
        if (n == null || n < (q.min ?? 1) || n > (q.max ?? 5)) return bad();
        out[q.id] = n;
      case 'number':
        final num? n = v is num ? v : num.tryParse('$v'.replaceAll(',', '.'));
        if (n == null || !n.isFinite) return bad();
        if ((q.min != null && n < q.min!) || (q.max != null && n > q.max!)) return bad('number-range');
        out[q.id] = n;
      case 'date':
        final RegExpMatch? m = _dateRe.firstMatch('$v');
        if (m == null) return bad();
        final int y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), d = int.parse(m.group(3)!);
        final DateTime dt = DateTime.utc(y, mo, d);
        if (dt.month != mo || y < 1900 || y > 2100) return bad();
        out[q.id] = '$v';
      case 'email':
        if (v is! String || !_emailRe.hasMatch(v)) return bad('invalid-email');
        out[q.id] = v.toLowerCase();
      case 'phone':
        final String digits = '$v'.replaceAll(RegExp(r'[^\d+]'), '');
        if (!RegExp(r'^\+?\d{7,15}$').hasMatch(digits)) return bad('invalid-phone');
        out[q.id] = digits;
      case 'url':
        if (v is! String || !_urlRe.hasMatch(v)) return bad('invalid-url');
        out[q.id] = v;
      case 'consent':
        if (v != true) return bad();
        out[q.id] = true;
      default:
        return bad();
    }
  }
  return FormCheck(answers: out);
}

/// Sunucu / doğrulama hatası → metin anahtarı (web form-fill.js#describeFormError).
const List<String> kFormErrors = <String>[
  'answer-required', 'invalid-answer', 'invalid-email', 'invalid-phone', 'invalid-url', 'number-range',
  'too-many-picks', 'invalid-file', 'option-full', 'form-required', 'files-need-account', 'application-rejected',
];
bool isFormError(String reason) => kFormErrors.contains(reason);
String formErrorKey(String reason) => isFormError(reason) ? 'ff.err.$reason' : 'ff.err.generic';

/// Seçenek doluluk anahtarı (`q__o`) — event_form_quota belgelerinden.
Set<String> fullOptionsFrom(Iterable<Map<String, dynamic>> docs) => <String>{
      for (final Map<String, dynamic> x in docs)
        if ((_n(x['quota']) ?? 0) > 0 && (_n(x['count']) ?? 0) >= (_n(x['quota']) ?? 0)) '${x['q']}__${x['o']}',
    };
