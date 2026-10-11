import 'dart:async';

import 'auryel_state.dart';
import 'auth_controller.dart';
import 'consultation_controller.dart';
import 'profile_restore.dart';
import 'session_profile_gate.dart';

enum PostLoginOutcome {
  /// Profil restauré (ou conservé), onboarding local clos.
  ready,

  /// Session refusée (401) pendant la lecture du profil : retour connexion.
  unauthorized,

  /// Parcours d'inscription : le compte n'a pas encore de guide côté serveur.
  /// Rien n'a été clos ; l'appelant décide (ex. pousser le profil local).
  guideMissing,
}

/// Suite commune à toute connexion à un compte EXISTANT (e-mail + mot de
/// passe, ou Google) : changement de compte (identité locale oubliée, état
/// Premium vidé), resynchro non bloquante, profil serveur réel, clôture de
/// l'onboarding local. [forOnboarding] : le guide du compte doit exister et
/// remplace l'attribution locale.
Future<PostLoginOutcome> finishExistingAccountLogin({
  required AuthController auth,
  required AuryelState state,
  ConsultationController? consultation,
  required bool forOnboarding,
}) async {
  final newUserId = auth.account?.userId;
  // CHANGEMENT DE COMPTE : identité locale d'un AUTRE utilisateur effacée.
  final accountChanged = SessionProfileGate.mustForgetLocalIdentity(
    accountUserId: newUserId ?? '',
    localUserId: state.userId,
  );
  if (accountChanged) await state.forgetLocalIdentity();
  // AUDIT ABONNEMENT — aucun statut Premium d'un compte précédent ne fuit.
  if (accountChanged) consultation?.reset();
  unawaited(consultation?.refreshAll());

  final restore = await auth.fetchServerProfile();
  if (restore.outcome == ProfileRestoreOutcome.unauthorized) {
    return PostLoginOutcome.unauthorized;
  }
  final profile = restore.profile;
  if (forOnboarding) {
    if (profile == null ||
        !await applyExistingAccountForOnboarding(state, profile)) {
      return PostLoginOutcome.guideMissing;
    }
  } else if (profile != null) {
    await applyServerProfileToState(state, profile);
  }
  await state.completeOnboarding(userId: newUserId);
  return PostLoginOutcome.ready;
}
