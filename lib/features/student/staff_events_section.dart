/// İP-GR (mobil 1.0.13): Profilim > "Görevli olduğum etkinlikler".
/// Organizatör bu hesabı görevli eklediyse görünür; "Kapıda okut" kapı
/// ekranını görevli modunda açar (giriş organizatör adına, görevlinin uid'iyle).
/// Web: gorevli.html (js/pages/staff-events.js).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../l10n/app_strings.dart';
import '../../services/staff_service.dart';
import '../staff/managed_screens.dart';
import '../../state/providers.dart';

final FutureProvider<List<StaffEvent>> myStaffEventsProvider =
    FutureProvider.autoDispose<List<StaffEvent>>((Ref ref) async {
  if (ref.watch(currentUidProvider) == null) return const <StaffEvent>[];
  try {
    return await const StaffService().myStaffEvents();
  } catch (_) {
    return const <StaffEvent>[];
  }
});

class StaffEventsSection extends ConsumerWidget {
  const StaffEventsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<StaffEvent> events = ref.watch(myStaffEventsProvider).value ?? const <StaffEvent>[];
    if (events.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        key: const Key('staffEventsSection'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(context.t('staff.page.heading'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(context.t('staff.page.help'), style: TextStyle(fontSize: 13, height: 1.4, color: context.inkMuted)),
          const SizedBox(height: 10),
          // İP-M1: rol bazlı okutma düğmeleri (kapı, stant, salon, atölye) — görevli ekranıyla aynı kart.
          for (final StaffEvent e in events) StaffEventCard(event: e),
        ],
      ),
    );
  }
}
