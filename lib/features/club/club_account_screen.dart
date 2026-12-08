import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/demo_mode.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../domain/routing.dart';
import '../../l10n/app_strings.dart';
import '../../models/profiles.dart';
import '../../services/event_link_service.dart' show kEventLinkSite;
import '../../state/providers.dart';
import '../auth/auth_actions.dart';
import '../institution/institution_screen.dart';
import '../shared/account_security.dart';
import '../shared/account_settings_sheet.dart';
import '../shared/common_widgets.dart';
import '../shared/legal_consent.dart';
import '../shared/phone_field.dart' show formatE164ForDisplay;
import 'club_documents_card.dart';
import 'club_profile_change_banner.dart';
import 'club_shell.dart';

/// Web'deki organizatör hesap sayfası; profil, ekip, görevli ve paket
/// yönetimi orada yapılır.
String clubAccountWebUrl() => '$kEventLinkSite/club-account.html';

/// Mobil organizatör "Hesabım".
///
/// Karar (8 Ara): ekip, görevli, paket ve profil düzenleme yalnız web'de.
/// Mobilde kalanlar: bilgileri görme, şifre değiştirme, çıkış ve **hesabı
/// silme** (Apple 5.1.1(v) ve Google Play uygulama içinde silme ister).
/// Paket yükseltme için dışarı yönlendiren yazı da mobilde yoktur
/// (Apple 3.1.1).
class ClubAccountScreen extends ConsumerWidget {
  const ClubAccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Session session = ref.watch(sessionProvider);
    final ClubProfile? profile = session.clubProfile;
    if (profile == null) {
      return ReadableScaffold(body: LoadingView());
    }

    return ReadableScaffold(
      appBar: ClubAppBar(
        title: context.t('clubAccount.title'),
        actions: <Widget>[
          IconButton(
            tooltip: context.t('common.logout'),
            onPressed: () => logout(ref),
            icon: const Icon(Icons.logout, color: BrandColors.danger),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          // İletişim ve hesap ayarları (görünüm, dil) alt sayfaları.
          const AccountToolbar(),
          const InstitutionEntryCard(), // İP-SKS-M: yalnız kurum yetkisi olan hesapta görünür
          const SizedBox(height: 8),
          Center(
            child: Column(
              children: <Widget>[
                ClubLogoBox(
                  logoUrl: profile.logoUrl,
                  size: 96,
                  radius: 20,
                  fill: true,
                ),
                const SizedBox(height: 14),
                Text(
                  profile.clubName.isNotEmpty
                      ? profile.clubName
                      : context.t('dashboard.clubFallback'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  profile.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // İP-KP: web'de verilmiş, onay bekleyen / reddedilen değişiklik.
          const ClubProfileChangeBanner(),

          const _ManageOnWebCard(),
          const SizedBox(height: 20),

          _SectionHeader(
            icon: Icons.person_outline,
            label: context.t('clubAccount.section.manager'),
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.person_outline,
            label: context.t('form.founderFirstName'),
            value: profile.firstName,
          ),
          _InfoTile(
            icon: Icons.badge_outlined,
            label: context.t('form.founderLastName'),
            value: profile.lastName,
          ),
          _InfoTile(
            icon: Icons.phone_outlined,
            label: context.t('form.phone'),
            value: formatE164ForDisplay(profile.phone),
          ),
          const SizedBox(height: 14),
          _SectionHeader(
            icon: Icons.groups_outlined,
            label: context.t('clubAccount.section.club'),
          ),
          const SizedBox(height: 10),
          _InfoTile(
            icon: Icons.groups_outlined,
            label: context.t('form.clubName'),
            value: profile.clubName,
          ),
          _InfoTile(
            icon: Icons.location_city_outlined,
            label: context.t('form.city'),
            value: profile.city,
          ),
          _InfoTile(
            icon: Icons.account_balance_outlined,
            label: context.t('form.university'),
            value: profile.university,
          ),
          _InfoTile(
            icon: Icons.category_outlined,
            label: context.t('form.clubFields'),
            value: profile.clubFields.join(' • '),
          ),
          _InfoTile(
            icon: Icons.flag_outlined,
            label: context.t('form.clubPurpose'),
            value: profile.clubPurpose,
            multiline: true,
          ),
          _InfoTile(
            icon: Icons.list_alt_outlined,
            label: context.t('form.clubContents'),
            value: profile.clubContents,
            multiline: true,
          ),
          // Sözleşme/KVKK onayının tam anı (bkz. öğrenci hesap kartı).
          _InfoTile(
            icon: Icons.verified_user_outlined,
            label: context.t('legal.consent.tileLabel'),
            value: consentTileValue(
              context,
              termsAccepted: profile.termsAccepted,
              acceptedAtMs: profile.termsAcceptedAtMs,
              marketingConsent: profile.marketingConsent,
            ),
          ),

          // Onaylanmış başvurunun belgeleri (bkz. club_documents_card.dart).
          const SizedBox(height: 20),
          ClubDocumentsCard(profile: profile),

          // İP-KB: organizatörün etkinliklerinden engellediği öğrenciler.
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('clubBlockedStudentsLink'),
            onPressed: () => context.push(Routes.clubBlockedStudents),
            icon: const Icon(Icons.block_outlined),
            label: Text(context.t('clubBlock.listTitle')),
          ),

          // Şifre değiştirme ve hesabı silme (mağaza kuralı: uygulama içinde).
          // Demo'da ortak hazır hesap silinmesin diye gösterilmez.
          if (!kDemoMode) ...<Widget>[
            const SizedBox(height: 20),
            const AccountSecurityCard(),
          ],

          const SizedBox(height: 20),
          TextButton.icon(
            onPressed: () => logout(ref),
            icon: const Icon(Icons.logout, color: BrandColors.danger),
            label: Text(
              context.t('common.logout'),
              style: const TextStyle(color: BrandColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Bunları web'de yönet" kartı: ekip, görevli, paket ve profil düzenleme.
class _ManageOnWebCard extends StatelessWidget {
  const _ManageOnWebCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('clubManageOnWebCard'),
      padding: const EdgeInsets.all(14),
      decoration: context.cardDecoration(radius: BrandShape.controlRadius),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.language, size: 18, color: context.brandInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.t('clubAccount.manageOnWeb'),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: context.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.t('clubAccount.manageOnWeb.body'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => launchUrl(
              Uri.parse(clubAccountWebUrl()),
              mode: LaunchMode.externalApplication,
            ),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(context.t('clubAccount.manageOnWeb.open')),
          ),
        ],
      ),
    );
  }
}

/// Bölüm başlığı: solda simge, yanında etiket ve satırın kalanını dolduran
/// ince çizgi.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Icon(icon, size: 18, color: context.brandInk),
      const SizedBox(width: 8),
      Text(
        label,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: context.ink,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(child: Divider(color: context.hairline, height: 1)),
    ],
  );
}

/// Görüntüleme modundaki tek bilgi satırı — öğrenci hesabındakiyle aynı kart
/// dili (simge + etiket + değer).
class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
    this.multiline = false,
  });

  final IconData icon;
  final String label;
  final String value;

  /// Kulüp amacı/içerikleri gibi paragraf uzunluğundaki alanlar tek satıra
  /// sıkıştırılmaz.
  final bool multiline;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: context.cardDecoration(radius: BrandShape.controlRadius),
        child: Row(
          crossAxisAlignment: multiline
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: context.brandTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: context.brandInk),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    value.isNotEmpty ? value : '-',
                    maxLines: multiline ? null : 2,
                    overflow: multiline
                        ? TextOverflow.clip
                        : TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: multiline ? 1.5 : 1.35,
                      color: context.ink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
