import '../data/app_profile.dart';
import '../widgets/advisors_carousel.dart';
import '../data/portrait_variant.dart';
import 'auryel_state.dart';

/// Adaptateur unique `AppProfile` (serveur) -> [AuryelState].
///
/// Résout le conseiller préféré via l'UNIQUE mapping [advisorByGuideKey]
/// (`guide` backend `selena`… -> nom accentué `Séléna`…), `null` si le guide
/// est inconnu — aucun repli silencieux, aucun choix fabriqué. La règle de
/// source de vérité (« le serveur prime dès qu'il renvoie une valeur ; un vide
/// serveur ne remplace pas le local ») vit dans [AuryelState.applyServerProfile].
///
/// Partagé par le flux LOGIN (`EmailAuthScreen`) et la RESTAURATION DE SESSION
/// (`SplashScreen`) : une seule copie de la logique d'injection.
Future<void> applyServerProfileToState(AuryelState state, AppProfile profile) {
  final prenom = profile.prenom.trim();
  return state.applyServerProfile(
    userId: profile.userId,
    firstName: prenom.isEmpty ? null : prenom,
    birthDate: profile.birthDateOrNull,
    advisorName: advisorByGuideKey(profile.guide)?.name,
    portraitVariantId: profile.portraitVariantId,
  );
}

/// Pour le choix « J'ai déjà un compte » après une révélation locale : le
/// profil serveur prime intégralement, y compris le guide et son portrait.
/// Renvoie false si le serveur n'a pas de guide connu ; aucun fallback inventé.
Future<bool> applyExistingAccountForOnboarding(
  AuryelState state,
  AppProfile profile,
) async {
  final advisor = advisorByGuideKey(profile.guide);
  if (advisor == null) return false;
  await applyServerProfileToState(state, profile);
  await state.setAssignment(
    advisorName: advisor.name,
    variantId: profile.portraitVariantId?.isNotEmpty == true
        ? profile.portraitVariantId!
        : defaultPortraitVariantId(advisor.guideKey)!,
  );
  return true;
}
