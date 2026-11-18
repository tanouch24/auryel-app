import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/purchase.dart';
import '../screens/premium_screen.dart';
import '../state/auth_controller.dart';
import '../state/purchase_controller.dart';
import '../theme/auryel_theme.dart';
import 'gold_button.dart';
import '../config/app_mode.dart';

/// Offre exceptionnelle à l'ouverture de l'app (09/10/2026) : compte gratuit
/// sans temps restant (décidé par le serveur, jamais en détresse), une fois
/// par jour au maximum.
class OpenOfferSheet extends StatelessWidget {
  const OpenOfferSheet({super.key, this.guideName});

  final String? guideName;

  static const String _prefsKey = 'open_offer_last_day';

  /// Vérifie la fréquence locale puis l'éligibilité serveur, et affiche la
  /// feuille. Silencieux en cas d'erreur.
  static Future<bool> maybeShow(
    BuildContext context, {
    String? guideName,
  }) async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    if (auth == null || api == null || !auth.isSignedIn) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      if (prefs.getString(_prefsKey) == today) return false;
      final token = await auth.currentToken();
      if (token == null || token.isEmpty) return false;
      final ok = await api.checkOpenOffer(token);
      if (!ok || !context.mounted) return false;
      await prefs.setString(_prefsKey, today);
      if (!context.mounted) return false;
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => OpenOfferSheet(guideName: guideName),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  /// « Premier mois : 2,99 €, puis 6,99 €/mois » si Google propose l'offre
  /// de lancement, sinon « 6,99 €/mois » (prix du Store).
  static String _prix(BuildContext context) {
    final purchases = PurchaseScope.maybeOf(context);
    final offre = purchases?.offreMensuelle;
    if (offre?.prixPremierMois != null) {
      return 'Premier mois : ${offre!.prixPremierMois}, puis '
          '${offre.prixMensuel}/mois';
    }
    return premiumPriceLabel(purchases?.premiumProduct);
  }

  @override
  Widget build(BuildContext context) {
    final name = (guideName == null || guideName!.isEmpty)
        ? coachText('ton guide')
        : guideName!;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      decoration: const BoxDecoration(
        color: AuryelColors.backgroundMid,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: AuryelColors.hairlineGold)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AuryelColors.glassBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '$name t’attend',
              textAlign: TextAlign.center,
              style: AuryelText.displaySerif(
                fontSize: 30,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _prix(context),
              key: const Key('open-offer-price'),
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AuryelColors.goldLight,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              // 11/11/2026 (étape 5) : on vend des consultations.
              '5 consultations par mois avec $name · Résiliable à tout moment',
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 14,
                height: 1.4,
                color: AuryelColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            AuryelGoldButton(
              key: const Key('open-offer-cta'),
              label: 'Profiter de l’offre',
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PremiumScreen(),
                  ),
                );
              },
            ),
            TextButton(
              key: const Key('open-offer-later'),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Plus tard',
                style: AuryelText.body(color: AuryelColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
