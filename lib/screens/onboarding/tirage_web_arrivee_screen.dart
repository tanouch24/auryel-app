import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../data/ai_consent_store.dart';
import '../../data/portrait_amour.dart';
import '../../data/resultat_web_en_attente.dart';
import '../../notifications/local_notification_presenter.dart';
import '../../notifications/notification_coordinator.dart';
import '../../notifications/notification_service.dart';
import '../../data/tirage.dart';
import '../../data/tirage_web.dart';
import '../../state/auryel_state.dart';
import '../../state/auth_controller.dart';
import '../../state/consultation_controller.dart';
import '../../theme/auryel_theme.dart';
import '../../widgets/gold_button.dart';
import '../../widgets/premium_decor.dart';
import '../adult_gate.dart';
import '../avis_de_recherche_screen.dart';
import '../chiffre_mystere_screen.dart';
import '../compat_signes_screen.dart';
import '../tirage_screen.dart';
import '../yes_no_screen.dart';
import 'email_auth_screen.dart';
import 'jeux/jeux_onboarding_screen.dart';
import '../../config/app_mode.dart';

/// Écran du résultat venu de la page web, selon l'expérience.
Widget? ecranResultatWeb(Map<String, dynamic> r) {
  switch (r['experience']) {
    case 'chiffre':
      final n = r['nombre'];
      return n is int ? ChiffreMystereScreen(nombreInitial: n) : null;
    case 'oui_non':
      // iPhone : le Oui / Non reste sur Android et le site (19/11/2026).
      if (!tirageVisible('oui_non')) return null;
      final c = r['carte'];
      return c is String ? YesNoScreen(carteInitiale: c) : null;
    case 'compat':
      if (!tirageVisible('compat_signes')) return null;
      final l = r['compat'];
      return l is Map<String, dynamic>
          ? CompatSignesScreen(lectureInitiale: l)
          : null;
    case 'tarot':
      return TirageScreen(
        initialResult: TirageResult.fromJson({
          'tirage_id': 'web',
          'card_keys': r['cles'],
          'cards': r['cartes'],
          'combined_interpretation': r['interpretation'],
          'created_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
    case 'avis':
      final p = r['portrait'];
      final id = r['portrait_id'];
      if (p is! Map || id is! String) return null;
      return AvisDeRechercheScreen(
        idInitial: id,
        demandeInitiale: DemandePortrait(
          sexe: '${p['sexe']}',
          age: '${p['age']}',
          detail: '${p['detail']}',
        ),
      );
  }
  return null;
}

/// Arrivée depuis la page web des tirages (18/11/2026, Nathanyel) : pas de
/// deuxième onboarding. Un seul écran : e-mail pré-rempli, mot de passe,
/// accord (même texte que l'accord de l'appli), puis le résultat en clair.
/// Profil introuvable (déjà rattaché, expiré) : parcours habituel.
class TirageWebArriveeScreen extends StatefulWidget {
  const TirageWebArriveeScreen({
    super.key,
    required this.code,
    this.api,
    this.prevenir,
  });

  final String code;

  /// Injecté par les tests.
  final TirageWebApi? api;

  /// Injecté par les tests : demande l'accord des notifications ; `true` si
  /// la notification « Voir mon résultat » pourra s'afficher.
  final Future<bool> Function()? prevenir;

  @override
  State<TirageWebArriveeScreen> createState() => _TirageWebArriveeScreenState();
}

class _TirageWebArriveeScreenState extends State<TirageWebArriveeScreen> {
  late final TirageWebApi _api = widget.api ?? TirageWebApi();
  final _email = TextEditingController();
  final _motDePasse = TextEditingController();
  ProfilTirageWeb? _profil;
  bool _chargement = true;
  bool _occupe = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _email.dispose();
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final p = await _api.profil(widget.code);
    if (!mounted) return;
    if (p == null) {
      await TirageWebArrivee.oublier();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const JeuxOuEntreeScreen()),
      );
      return;
    }
    _email.text = p.email;
    setState(() {
      _profil = p;
      _chargement = false;
    });
  }

  String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  Future<void> _creer() async {
    final p = _profil;
    if (p == null || _occupe) return;
    final email = _email.text.trim();
    final mdp = _motDePasse.text;
    if (email.isEmpty || mdp.length < 8) {
      setState(
        () => _erreur = 'Choisis un mot de passe d’au moins 8 caractères.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    final auth = AuthScope.of(context);
    final state = AuryelStateScope.of(context);
    final navigator = Navigator.of(context);
    final consultation = ConsultationScope.maybeOf(context);
    final notifications = NotificationScope.maybeOf(context);
    try {
      await auth.registerWithPassword(email, mdp);
      _motDePasse.clear();
    } on ApiException catch (e) {
      final message = switch ((e.statusCode, e.code)) {
        (409, 'email_taken') =>
          'Un compte existe déjà avec cette adresse. Connecte-toi pour '
              'retrouver ton tirage.',
        (409, 'installation_already_registered') =>
          'Un compte existe déjà sur ce téléphone. Connecte-toi avec ce '
              'compte.',
        (400, 'weak_password') =>
          'Le mot de passe doit contenir au moins 8 caractères.',
        (400, 'invalid_email') => 'Adresse e-mail invalide.',
        _ => 'Création impossible pour le moment. Réessaie.',
      };
      if (mounted) {
        setState(() {
          _occupe = false;
          _erreur = message;
        });
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() {
          _occupe = false;
          _erreur = 'Connexion impossible. Vérifie ta connexion et réessaie.';
        });
      }
      return;
    }
    // Accord (même texte que l'écran d'accord de l'appli), profil, fin de
    // l'onboarding : le guide par défaut est Séléna.
    await AiConsentStore.recordConsent();
    await state.setFirstName(p.prenom);
    if (p.naissance != null) await state.setBirthDate(p.naissance!);
    if (p.naissance != null) {
      await auth.syncProfile(
        guide: 'selena',
        prenom: p.prenom,
        dateNaissance: _iso(p.naissance!),
      );
    }
    await state.completeOnboarding(userId: auth.account?.userId);
    await consultation?.refresh();
    // Résultat du tirage web, rattaché au compte.
    Widget? resultat;
    Map<String, dynamic>? brut;
    String? info;
    try {
      final jeton = await auth.currentToken();
      final r = jeton == null
          ? null
          : await _api.rattacher(bearer: jeton, code: widget.code);
      if (r != null) resultat = ecranResultatWeb(r);
      if (resultat != null) brut = r;
      if (r == null) info = 'Ton tirage n’a pas pu être retrouvé.';
    } on AvisDejaUtilise {
      info =
          'Ton avis de recherche gratuit est déjà utilisé : retrouve les '
          'suivants dans l’onglet Expériences.';
    }
    await TirageWebArrivee.oublier();
    // Notification « Voir mon résultat » (Nathanyel) : l'accord des
    // notifications est demandé ici (l'onboarding habituel est sauté). Sans
    // accord, le résultat s'ouvre directement : il n'est jamais perdu.
    var annonce = false;
    if (brut != null) {
      annonce =
          await (widget.prevenir ??
              () => _accordNotifications(notifications))();
      if (annonce) {
        await ResultatWebEnAttente.garder(brut);
        ResultatWebEnAttente.annonceCetteSession = true;
      }
    }
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const AdultGate()),
      (route) => false,
    );
    if (annonce) {
      // Laisse l'accueil s'afficher, puis la notification arrive.
      unawaited(
        Future<void>.delayed(const Duration(milliseconds: 1200), () async {
          final ok =
              await LocalNotificationPresenter.actif?.annoncerResultatWeb() ??
              false;
          if (!ok) {
            final r = await ResultatWebEnAttente.prendre();
            final ecran = r == null ? null : ecranResultatWeb(r);
            if (ecran != null) {
              unawaited(
                navigator.push(MaterialPageRoute<void>(builder: (_) => ecran)),
              );
            }
          }
        }),
      );
    } else if (resultat != null) {
      unawaited(
        navigator.push(MaterialPageRoute<void>(builder: (_) => resultat!)),
      );
    } else if (info != null) {
      ScaffoldMessenger.maybeOf(navigator.context)
          ?.showSnackBar(SnackBar(content: Text(info)));
    }
  }

  /// Demande l'accord des notifications (une fois) ; `true` s'il est donné
  /// et que la notification peut s'afficher.
  Future<bool> _accordNotifications(NotificationScope? scope) async {
    final service = scope?.service;
    if (service == null || LocalNotificationPresenter.actif == null) {
      return false;
    }
    try {
      var statut = await service.permissionStatus();
      if (statut == NotificationPermissionStatus.notDetermined) {
        statut = await service.requestPermission();
      }
      final ok =
          statut == NotificationPermissionStatus.authorized ||
          statut == NotificationPermissionStatus.provisional;
      // Accord donné après la connexion : on enregistre le téléphone pour les
      // notifications du matin.
      if (ok) unawaited(scope?.coordinator?.onSignedIn() ?? Future.value());
      return ok;
    } catch (_) {
      return false;
    }
  }

  void _connexion() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const EmailAuthScreen()));

  @override
  Widget build(BuildContext context) {
    final p = _profil;
    return Scaffold(
      key: const Key('tirage-web-arrivee'),
      backgroundColor: AuryelColors.backgroundDeep,
      body: Stack(
        children: [
          const Positioned.fill(child: NightSkyBackground()),
          SafeArea(
            child: _chargement || p == null
                ? const Center(
                    child: CircularProgressIndicator(
                      color: AuryelColors.goldLight,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
                    children: [
                      Text(
                        'AURYEL',
                        textAlign: TextAlign.center,
                        style: AuryelText.overline(
                          color: AuryelColors.goldLight,
                        ).copyWith(letterSpacing: 4),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Ton tirage t’attend, ${p.prenom}',
                        textAlign: TextAlign.center,
                        style: AuryelText.displaySerif(fontSize: 32),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Choisis ton mot de passe : ton espace est prêt et '
                        'ton résultat s’ouvre tout de suite.',
                        textAlign: TextAlign.center,
                        style: AuryelText.bodySecondary(),
                      ),
                      const SizedBox(height: 22),
                      TextField(
                        key: const Key('tirage-web-email'),
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        style: AuryelText.body(color: AuryelColors.textCream),
                        decoration: _champ('E-mail'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('tirage-web-mdp'),
                        controller: _motDePasse,
                        obscureText: true,
                        autofillHints: const [AutofillHints.newPassword],
                        style: AuryelText.body(color: AuryelColors.textCream),
                        decoration: _champ('Mot de passe (8 caractères min.)'),
                        onSubmitted: (_) => _creer(),
                      ),
                      if (_erreur != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _erreur!,
                          key: const Key('tirage-web-erreur'),
                          textAlign: TextAlign.center,
                          style: AuryelText.body(color: AuryelColors.goldLight),
                        ),
                      ],
                      const SizedBox(height: 18),
                      Text(
                        coachText(
                          'En continuant, tu confirmes avoir 18 ans ou plus et '
                          'tu acceptes que tes informations soient transmises à '
                          'nos prestataires d’intelligence artificielle '
                          '(notamment OpenAI) pour obtenir les réponses de '
                          'ton guide.',
                        ),
                        key: const Key('tirage-web-accord'),
                        textAlign: TextAlign.center,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 14),
                      AuryelGoldButton(
                        key: const Key('tirage-web-creer'),
                        label: _occupe
                            ? 'Un instant…'
                            : 'J’ai 18 ans, je crée mon espace',
                        enabled: !_occupe,
                        onTap: _creer,
                      ),
                      TextButton(
                        onPressed: _connexion,
                        child: Text(
                          'J’ai déjà un compte',
                          style: AuryelText.body(color: AuryelColors.goldLight),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  InputDecoration _champ(String label) => InputDecoration(
    labelText: label,
    labelStyle: AuryelText.body(color: AuryelColors.textMuted),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AuryelColors.glassBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AuryelColors.gold),
    ),
  );
}
