import '../data/moon_phase.dart';
import 'api_client.dart';

/// Progression de la récompense « 30 jours de partage = 1 h de consultation ».
/// C'est la RÉPONSE SERVEUR — la source de vérité. Le tracker local
/// (`DailyShareTracker`) n'est plus qu'un cache d'affichage non autoritaire.
class ShareProgress {
  const ShareProgress({
    required this.count,
    required this.target,
    required this.credited,
    required this.creditedSeconds,
  });

  /// Jours DISTINCTS de partage comptabilisés par le serveur.
  final int count;

  /// Palier (30 en V1).
  final int target;

  /// `true` uniquement quand le serveur a réellement crédité l'heure.
  final bool credited;

  /// Secondes créditées lors de CET appel (3600 au palier, 0 sinon). Jamais
  /// utilisé pour modifier un solde côté client : on rafraîchit le portefeuille
  /// depuis le serveur.
  final int creditedSeconds;

  factory ShareProgress.fromJson(Map<String, dynamic> json) {
    int asInt(Object? v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v?.toString() ?? '') ?? 0;
    }

    final rawTarget = asInt(json['target']);
    return ShareProgress(
      count: asInt(json['count']),
      target: rawTarget > 0 ? rawTarget : 30,
      credited: json['credited'] == true,
      creditedSeconds: asInt(json['credited_seconds']),
    );
  }

  @override
  String toString() =>
      'ShareProgress($count/$target, credited: $credited, +${creditedSeconds}s)';
}

// ===========================================================================
// GROS CHANTIER AURYEL (Prompt 2/5) — ÉTOILES AURYEL. Le SERVEUR reste
// l'unique source de vérité : [RewardWallet] est la réponse BRUTE de
// `GET /api/app/rewards/wallet`, jamais recalculée côté client. Les montants
// ([RewardRule.starsAmount]) viennent TOUJOURS du serveur — jamais codés en
// dur dans Flutter.
// ===========================================================================

int _asInt(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? 0;
}

int? _asIntOrNull(Object? v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

/// Une règle de récompense ACTIVE (le serveur n'expose jamais une règle
/// `enabled=false` : une action future désactivée n'apparaît jamais).
class RewardRule {
  const RewardRule({
    required this.ruleKey,
    required this.starsAmount,
    this.dailyLimit,
  });

  final String ruleKey;
  final int starsAmount;

  /// `null` = pas de plafond quotidien (ex. jalon de streak) ; sinon le
  /// nombre maximum de crédits par jour pour cette règle. TOUJOURS la valeur
  /// serveur réelle (`reward_rules.daily_limit`) — jamais devinée côté
  /// Flutter.
  final int? dailyLimit;

  factory RewardRule.fromJson(Map<String, dynamic> json) => RewardRule(
    ruleKey: (json['rule_key'] ?? '').toString(),
    starsAmount: _asInt(json['stars_amount']),
    dailyLimit: _asIntOrNull(json['daily_limit']),
  );
}

/// Série de jours actifs consécutifs (jour Europe/Paris, décidé serveur).
class RewardStreak {
  const RewardStreak({
    required this.currentStreak,
    required this.bestStreak,
    required this.nextRewardInDays,
  });

  final int currentStreak;
  final int bestStreak;

  /// Jours restants avant le prochain jalon de 7 jours (+50 ⭐).
  final int nextRewardInDays;

  factory RewardStreak.fromJson(Map<String, dynamic> json) => RewardStreak(
    currentStreak: _asInt(json['current_streak']),
    bestStreak: _asInt(json['best_streak']),
    nextRewardInDays: _asInt(json['next_reward_in_days']),
  );

  static const RewardStreak zero = RewardStreak(
    currentStreak: 0,
    bestStreak: 0,
    nextRewardInDays: 7,
  );
}

/// Une ligne d'historique — LECTURE SEULE, jamais rejouée côté client.
class RewardTransaction {
  const RewardTransaction({
    required this.deltaStars,
    required this.balanceAfter,
    required this.reason,
    required this.createdAt,
  });

  final int deltaStars;
  final int balanceAfter;

  /// `rule_key` à l'origine du mouvement (ex. `meditation_completed`).
  final String reason;
  final DateTime? createdAt;

  factory RewardTransaction.fromJson(Map<String, dynamic> json) {
    final raw = json['created_at']?.toString();
    return RewardTransaction(
      deltaStars: _asInt(json['delta_stars']),
      balanceAfter: _asInt(json['balance_after']),
      reason: (json['reason'] ?? '').toString(),
      createdAt: raw == null ? null : DateTime.tryParse(raw),
    );
  }
}

/// GROS CHANTIER AURYEL (Prompt 3/5) — un produit du catalogue « temps
/// contre Étoiles » (ex. Consultation Express). Coût/durée TOUJOURS résolus
/// serveur (`express_products`) — jamais codés en dur côté Flutter.
class ExpressProduct {
  const ExpressProduct({
    required this.productKey,
    required this.starsCost,
    required this.secondsGranted,
  });

  final String productKey;
  final int starsCost;
  final int secondsGranted;

  factory ExpressProduct.fromJson(Map<String, dynamic> json) => ExpressProduct(
    productKey: (json['product_key'] ?? '').toString(),
    starsCost: _asInt(json['stars_cost']),
    secondsGranted: _asInt(json['seconds_granted']),
  );
}

/// Wallet Étoiles complet — RÉPONSE SERVEUR de `GET /api/app/rewards/wallet`,
/// source de vérité UNIQUE partagée par le header Accueil et l'écran Wallet.
class RewardWallet {
  const RewardWallet({
    required this.starsBalance,
    required this.rules,
    required this.streak,
    required this.recentTransactions,
    this.expressProducts = const [],
    this.minutesConvertedThisMonth = 0,
    this.monthlyMinutesLimit = 30,
    this.monthlyMinutesRemaining = 30,
    this.questionsAvailable = 0,
    this.rewardedProgress = 0,
    this.totalRewarded = 0,
    this.minutesAwarded = 0,
  });

  final int starsBalance;

  /// UNIQUEMENT les règles actives — une action future désactivée
  /// (`rewarded_ad_completed`) n'apparaît jamais ici.
  final List<RewardRule> rules;
  final RewardStreak streak;
  final List<RewardTransaction> recentTransactions;

  /// UNIQUEMENT les produits express ACTIFS.
  final List<ExpressProduct> expressProducts;
  final int minutesConvertedThisMonth;
  final int monthlyMinutesLimit;
  final int monthlyMinutesRemaining;
  final int questionsAvailable;
  final int rewardedProgress;
  final int totalRewarded;
  final int minutesAwarded;

  /// Indique si le serveur a déjà crédité [ruleKey] aujourd'hui.
  ///
  /// Le wallet ne reçoit pas encore une projection dédiée des claims du jour.
  /// Les transactions qu'il expose restent toutefois la source serveur
  /// existante : on ne consulte que les crédits de la règle concernée et la
  /// date locale de leur horodatage serveur. [now] est injectable pour les
  /// tests.
  bool hasClaimedToday(String ruleKey, {DateTime? now}) {
    final today = (now ?? DateTime.now()).toLocal();
    return recentTransactions.any((transaction) {
      final createdAt = transaction.createdAt?.toLocal();
      return transaction.reason == ruleKey &&
          createdAt != null &&
          createdAt.year == today.year &&
          createdAt.month == today.month &&
          createdAt.day == today.day;
    });
  }

  factory RewardWallet.fromJson(Map<String, dynamic> json) {
    final rawRules = json['rules'];
    final rules = rawRules is List
        ? rawRules
              .whereType<Map<String, dynamic>>()
              .map(RewardRule.fromJson)
              .toList(growable: false)
        : const <RewardRule>[];
    final rawStreak = json['streak'];
    final streak = rawStreak is Map<String, dynamic>
        ? RewardStreak.fromJson(rawStreak)
        : RewardStreak.zero;
    final rawTx = json['recent_transactions'];
    final tx = rawTx is List
        ? rawTx
              .whereType<Map<String, dynamic>>()
              .map(RewardTransaction.fromJson)
              .toList(growable: false)
        : const <RewardTransaction>[];
    final rawExpress = json['express_products'];
    final express = rawExpress is List
        ? rawExpress
              .whereType<Map<String, dynamic>>()
              .map(ExpressProduct.fromJson)
              .toList(growable: false)
        : const <ExpressProduct>[];
    return RewardWallet(
      starsBalance: _asInt(json['stars_balance']),
      rules: rules,
      streak: streak,
      recentTransactions: tx,
      expressProducts: express,
      minutesConvertedThisMonth: _asInt(json['minutes_converted_this_month']),
      monthlyMinutesLimit: _asInt(json['monthly_minutes_limit']) == 0
          ? 30
          : _asInt(json['monthly_minutes_limit']),
      monthlyMinutesRemaining: json.containsKey('monthly_minutes_remaining')
          ? _asInt(json['monthly_minutes_remaining'])
          : 30,
      questionsAvailable: _asInt(json['questions_available']),
      rewardedProgress: _asInt(json['progress']).clamp(0, 9),
      totalRewarded: _asInt(json['total_rewarded']),
      minutesAwarded: _asInt(json['minutes_awarded']),
    );
  }

  static const RewardWallet empty = RewardWallet(
    starsBalance: 0,
    rules: [],
    streak: RewardStreak.zero,
    recentTransactions: [],
    expressProducts: [],
  );
}

/// Résultat d'un `POST /api/app/rewards/claim`. `awarded=false` n'est PAS une
/// erreur (ex. déjà réclamé aujourd'hui) : le solde n'a simplement pas bougé.
class RewardClaimResult {
  const RewardClaimResult({
    required this.awarded,
    required this.reason,
    required this.starsAwarded,
    required this.newBalance,
  });

  final bool awarded;
  final String? reason;
  final int starsAwarded;
  final int newBalance;

  factory RewardClaimResult.fromJson(Map<String, dynamic> json) =>
      RewardClaimResult(
        awarded: json['awarded'] == true,
        reason: json['reason']?.toString(),
        starsAwarded: _asInt(json['stars_awarded']),
        newBalance: _asInt(json['new_balance']),
      );
}

// ===========================================================================
// GROS CHANTIER AURYEL (Prompt 3/5) — CONSULTATION EXPRESS : dépenser des
// Étoiles contre du temps de consultation. Coût/durée TOUJOURS résolus par
// le serveur — [ExpressConsultationResult] est la réponse BRUTE, jamais
// recalculée côté client.
// ===========================================================================

/// Résultat d'un `POST /api/app/rewards/express-consultation`.
/// `success=false` n'est PAS une erreur réseau (ex. solde insuffisant) : le
/// serveur répond 200 avec une raison métier.
class ExpressConsultationResult {
  const ExpressConsultationResult({
    required this.success,
    required this.reason,
    required this.starsSpent,
    required this.starsBalance,
    required this.secondsGranted,
  });

  final bool success;
  final String? reason;
  final int starsSpent;
  final int starsBalance;
  final int secondsGranted;

  bool get isInsufficientBalance => reason == 'insufficient_balance';
  bool get isMonthlyLimitReached =>
      reason == 'monthly_conversion_limit_reached';

  factory ExpressConsultationResult.fromJson(Map<String, dynamic> json) =>
      ExpressConsultationResult(
        success: json['success'] == true,
        reason: json['reason']?.toString(),
        starsSpent: _asInt(json['stars_spent']),
        starsBalance: _asInt(json['stars_balance']),
        secondsGranted: _asInt(json['seconds_granted']),
      );
}

/// Récompenses côté app. Réutilise l'[ApiClient] commun — aucun second client.
///
///   POST /api/app/rewards/daily-share    (Bearer) -> ShareProgress
///     Déclaré APRÈS un partage réellement lancé depuis Auryel. Le serveur
///     décide s'il compte le jour (max 1/jour) et s'il crédite au palier.
///   GET  /api/app/rewards/share-progress (Bearer) -> ShareProgress
///     Lecture seule, pour afficher « X / 30 ».
///   GET  /api/app/rewards/wallet         (Bearer) -> RewardWallet
///     Solde Étoiles + règles actives + streak + historique récent.
///   POST /api/app/rewards/claim          (Bearer) { action_key } -> RewardClaimResult
///     Réclame UNE action SANS preuve serveur indépendante (whitelist stricte
///     côté serveur — aujourd'hui `wake_completed` uniquement). AUCUN montant
///     n'est jamais envoyé : le serveur résout tout depuis `reward_rules`.
///   POST /api/app/rewards/express-consultation (Bearer) { product_key,
///        idempotency_key } -> ExpressConsultationResult
///     Débloque du temps de consultation contre des Étoiles (GROS CHANTIER
///     AURYEL Prompt 3/5). Coût/durée résolus par `express_products` côté
///     serveur — jamais fournis par Flutter.
/// Réponse de `POST /api/app/rewards/gift-wheel` (roue cadeau, 09/10/2026).
/// Le serveur décide de tout (éligibilité, montant) ; `time`/`quota` bruts
/// sont renvoyés après un crédit pour mettre l'état à jour.
class GiftWheelResult {
  const GiftWheelResult({
    required this.eligible,
    required this.credited,
    required this.creditedSeconds,
    this.reason,
    this.time,
    this.quota,
  });

  final bool eligible;
  final bool credited;
  final int creditedSeconds;
  final String? reason;
  final Map<String, dynamic>? time;
  final Map<String, dynamic>? quota;

  factory GiftWheelResult.fromJson(Map<String, dynamic> json) {
    final secs = json['credited_seconds'];
    return GiftWheelResult(
      eligible: json['eligible'] == true,
      credited: json['credited'] == true,
      creditedSeconds: secs is num ? secs.toInt() : 0,
      reason: json['reason']?.toString(),
      time: json['time'] is Map<String, dynamic>
          ? json['time'] as Map<String, dynamic>
          : null,
      quota: json['quota'] is Map<String, dynamic>
          ? json['quota'] as Map<String, dynamic>
          : null,
    );
  }
}

/// Droit de tourner la roue en réponses (21/11/2026), décidé par le serveur
/// (`POST /api/app/rewards/wheel/check`).
class RoueDroit {
  const RoueDroit({
    required this.eligible,
    this.grantId,
    this.source,
    this.expiresAt,
    this.reason,
    this.segments = const [1, 2, 3],
  });

  final bool eligible;
  final String? grantId;

  /// `free_exhausted` (réponses offertes épuisées) ou `push` (envoyée).
  final String? source;
  final DateTime? expiresAt;

  /// Sans droit : `expired`, `used`, `none`, `premium`, `distress`.
  final String? reason;
  final List<int> segments;

  bool get expire => reason == 'expired';

  factory RoueDroit.fromJson(Map<String, dynamic> json) {
    final seg = json['segments'];
    final exp = json['expires_at'];
    return RoueDroit(
      eligible: json['eligible'] == true,
      grantId: json['grant_id']?.toString(),
      source: json['source']?.toString(),
      expiresAt: exp is String ? DateTime.tryParse(exp) : null,
      reason: json['reason']?.toString(),
      segments: seg is List
          ? [
              for (final v in seg)
                if (v is num) v.toInt(),
            ]
          : const [1, 2, 3],
    );
  }
}

/// Résultat d'un tour de roue : réponses offertes et nouveau solde.
class RoueTour {
  const RoueTour({required this.prize, this.freeRepliesRemaining});

  final int prize;
  final int? freeRepliesRemaining;

  factory RoueTour.fromJson(Map<String, dynamic> json) {
    final p = json['prize'];
    final r = json['free_replies_remaining'];
    return RoueTour(
      prize: p is num ? p.toInt() : 0,
      freeRepliesRemaining: r is num ? r.toInt() : null,
    );
  }

  /// J7 (02/12/2026) : le serveur répond 409 `already_used` avec le gain
  /// déjà crédité (`prize`, `free_replies_remaining`) quand on rejoue un
  /// tour. Utile après une coupure réseau : le premier appel a pu aboutir
  /// côté serveur sans que la réponse arrive. Renvoie `null` si le gain
  /// n'est pas lisible (corps d'erreur non exposé par le client HTTP).
  static RoueTour? depuisDejaTourne(ApiException e) {
    if (e.statusCode != 409) return null;
    Object? corps;
    try {
      // `details` (corps décodé de l'erreur) n'existe que dans les versions
      // récentes d'ApiClient : lecture tolérante.
      corps = (e as dynamic).details;
    } catch (_) {
      return null;
    }
    if (corps is! Map) return null;
    final tour = RoueTour.fromJson(Map<String, dynamic>.from(corps));
    return tour.prize > 0 ? tour : null;
  }
}

/// Jeu Oui / Non répondu par le guide (22/11/2026).
class OuiNonReponse {
  const OuiNonReponse({
    this.cardKey,
    this.verdict,
    required this.texte,
    this.guide,
    this.restantes,
    this.sujetProtege = false,
  });

  final String? cardKey;

  /// `oui`, `non` ou `pas_encore` ; `null` pour un sujet protégé.
  final String? verdict;
  final String texte;
  final String? guide;

  /// Questions restantes aujourd'hui ; `null` = sans limite (Premium).
  final int? restantes;
  final bool sujetProtege;

  factory OuiNonReponse.fromJson(Map<String, dynamic> j) => OuiNonReponse(
    cardKey: j['card_key']?.toString(),
    verdict: j['verdict']?.toString(),
    texte: (j['texte'] ?? '').toString(),
    guide: j['guide']?.toString(),
    restantes: (j['restantes'] as num?)?.toInt(),
    sujetProtege: j['sujet_protege'] == true,
  );
}

/// Tirage de La Machine des Arcanes : trois cartes, une figure, un gain.
class MachineTirage {
  const MachineTirage({
    required this.cartes,
    required this.figure,
    required this.gain,
    required this.message,
  });

  /// Toujours trois clés de carte.
  final List<String> cartes;

  /// `trois_differentes`, `paire`, `triple`… : chaîne libre, jamais filtrée.
  final String figure;
  final int gain;
  final String message;

  factory MachineTirage.fromJson(Map<String, dynamic> j) {
    final c = j['cartes'];
    if (c is! List || c.length != 3) {
      throw const FormatException('cartes: trois clés attendues');
    }
    return MachineTirage(
      cartes: c.map((e) => e.toString()).toList(growable: false),
      figure: (j['figure'] ?? '').toString(),
      gain: (j['gain'] as num?)?.toInt() ?? 0,
      message: (j['message'] ?? '').toString(),
    );
  }
}

/// Un échange proposé : `reponse` ou `tirage`, et son coût en jetons.
class MachineEchangeOffre {
  const MachineEchangeOffre({required this.choix, required this.cout});

  final String choix;
  final int cout;

  factory MachineEchangeOffre.fromJson(Map<String, dynamic> j) =>
      MachineEchangeOffre(
        choix: (j['choix'] ?? '').toString(),
        cout: (j['cout'] as num?)?.toInt() ?? 0,
      );
}

/// État de la machine : « tirage du jour fait » = `tirageDuJour != null` ;
/// `disponible` = la machine est proposée à ce compte.
class MachineEtat {
  const MachineEtat({
    required this.disponible,
    required this.jetons,
    this.tirageDuJour,
    this.echanges = const [],
  });

  final bool disponible;
  final int jetons;
  final MachineTirage? tirageDuJour;
  final List<MachineEchangeOffre> echanges;

  factory MachineEtat.fromJson(Map<String, dynamic> j) {
    final t = j['tirage_du_jour'];
    final e = j['echanges'];
    return MachineEtat(
      disponible: j['disponible'] == true,
      jetons: (j['jetons'] as num?)?.toInt() ?? 0,
      tirageDuJour: t is Map
          ? MachineTirage.fromJson(Map<String, dynamic>.from(t))
          : null,
      echanges: e is List
          ? e
                .whereType<Map>()
                .map(
                  (o) => MachineEchangeOffre.fromJson(
                    Map<String, dynamic>.from(o),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

/// Réponse du tirage : le tirage est à plat dans le JSON du serveur.
class MachineResultat {
  const MachineResultat({
    required this.tirage,
    required this.jetons,
    required this.dejaJoue,
    this.serie,
    this.bonusSerie = 0,
  });

  final MachineTirage tirage;
  final int jetons;
  final bool dejaJoue;

  /// Série de jours joués (null si le serveur ne l'envoie pas).
  final SalleSerie? serie;

  /// Jetons du bonus de série crédités par ce tirage (0 sinon).
  final int bonusSerie;

  factory MachineResultat.fromJson(Map<String, dynamic> j) => MachineResultat(
    tirage: MachineTirage.fromJson(j),
    jetons: (j['jetons'] as num?)?.toInt() ?? 0,
    dejaJoue: j['deja_joue'] == true,
    serie: j['serie'] is Map
        ? SalleSerie.fromJson(Map<String, dynamic>.from(j['serie'] as Map))
        : null,
    bonusSerie: _asInt(j['bonus_serie']),
  );
}

// ---------------------------------------------------------------------------
// La Salle du Tarot : cinq jeux du jour autour des jetons.
// ---------------------------------------------------------------------------

/// Les jeux de la Salle, dans l'ordre d'affichage.
const List<String> kSalleJeux = [
  'machine',
  'roue',
  'gratter',
  'coffre',
  'pendule',
];

/// Série de jours joués d'affilée : au 7e jour, un bonus de jetons.
class SalleSerie {
  const SalleSerie({required this.jours, this.objectif = 7, this.bonus = 5});

  final int jours;
  final int objectif;
  final int bonus;

  factory SalleSerie.fromJson(Map<String, dynamic> j) => SalleSerie(
    jours: _asInt(j['jours']),
    objectif: j['objectif'] == null ? 7 : _asInt(j['objectif']),
    bonus: j['bonus'] == null ? 5 : _asInt(j['bonus']),
  );
}

/// Un jeu de la Salle et son état du jour.
class SalleJeu {
  const SalleJeu({
    required this.jeu,
    required this.joue,
    this.gain = 0,
    this.resultat,
  });

  final String jeu;
  final bool joue;
  final int gain;
  final Map<String, dynamic>? resultat;

  factory SalleJeu.fromJson(Map<String, dynamic> j) => SalleJeu(
    jeu: j['jeu']?.toString() ?? '',
    joue: j['joue'] == true,
    gain: _asInt(j['gain']),
    resultat: j['resultat'] is Map
        ? Map<String, dynamic>.from(j['resultat'] as Map)
        : null,
  );
}

/// État de la Salle (`GET /api/app/salle`).
class SalleEtat {
  const SalleEtat({
    required this.disponible,
    required this.jetons,
    required this.jetonsDuJourPris,
    required this.serie,
    this.jeux = const [],
    this.echanges = const [],
  });

  final bool disponible;
  final int jetons;
  final bool jetonsDuJourPris;
  final SalleSerie serie;
  final List<SalleJeu> jeux;
  final List<MachineEchangeOffre> echanges;

  /// Vrai quand les cinq jeux du jour sont joués.
  bool get toutJoue =>
      jeux.isNotEmpty &&
      kSalleJeux.every((id) => jeux.any((j) => j.jeu == id && j.joue));

  factory SalleEtat.fromJson(Map<String, dynamic> j) {
    final jeux = j['jeux'];
    final echanges = j['echanges'];
    return SalleEtat(
      disponible: j['disponible'] == true,
      jetons: _asInt(j['jetons']),
      jetonsDuJourPris: j['jetons_du_jour_pris'] == true,
      serie: j['serie'] is Map
          ? SalleSerie.fromJson(Map<String, dynamic>.from(j['serie'] as Map))
          : const SalleSerie(jours: 0),
      jeux: jeux is List
          ? jeux
                .whereType<Map>()
                .map((o) => SalleJeu.fromJson(Map<String, dynamic>.from(o)))
                .toList(growable: false)
          : const [],
      echanges: echanges is List
          ? echanges
                .whereType<Map>()
                .map(
                  (o) => MachineEchangeOffre.fromJson(
                    Map<String, dynamic>.from(o),
                  ),
                )
                .toList(growable: false)
          : const [],
    );
  }
}

/// Réponse d'une partie (`POST /api/app/salle/play`).
class SallePartie {
  const SallePartie({
    required this.jeu,
    required this.resultat,
    required this.gain,
    required this.jetons,
    required this.dejaJoue,
    required this.serie,
    this.bonusSerie = 0,
  });

  final String jeu;
  final Map<String, dynamic> resultat;
  final int gain;
  final int jetons;
  final bool dejaJoue;
  final SalleSerie serie;
  final int bonusSerie;

  factory SallePartie.fromJson(Map<String, dynamic> j) => SallePartie(
    jeu: j['jeu']?.toString() ?? '',
    resultat: j['resultat'] is Map
        ? Map<String, dynamic>.from(j['resultat'] as Map)
        : const {},
    gain: _asInt(j['gain']),
    jetons: _asInt(j['jetons']),
    dejaJoue: j['deja_joue'] == true,
    serie: j['serie'] is Map
        ? SalleSerie.fromJson(Map<String, dynamic>.from(j['serie'] as Map))
        : const SalleSerie(jours: 0),
    bonusSerie: _asInt(j['bonus_serie']),
  );
}

/// Réponse d'un échange de jetons.
class MachineEchangeResultat {
  const MachineEchangeResultat({
    required this.choix,
    required this.jetons,
    required this.dejaFait,
  });

  final String choix;
  final int jetons;
  final bool dejaFait;

  factory MachineEchangeResultat.fromJson(Map<String, dynamic> j) =>
      MachineEchangeResultat(
        choix: (j['choix'] ?? '').toString(),
        jetons: (j['jetons'] as num?)?.toInt() ?? 0,
        dejaFait: j['deja_fait'] == true,
      );
}

/// « Ton ciel du jour » (11/10/2026) : horoscope du signe + lune.
class SkyToday {
  const SkyToday({
    this.sign,
    this.horoscope,
    this.moonFraction,
    this.moonEvent,
  });

  final String? sign;
  final String? horoscope;

  /// 0 = nouvelle lune, 0,5 = pleine lune.
  final double? moonFraction;

  /// 'full' / 'new' le jour même, sinon null.
  final String? moonEvent;

  factory SkyToday.fromJson(Map<String, dynamic> j) {
    final moon = j['moon'];
    final m = moon is Map<String, dynamic> ? moon : const <String, dynamic>{};
    final f = m['fraction'];
    return SkyToday(
      sign: j['sign']?.toString(),
      horoscope: j['horoscope']?.toString(),
      moonFraction: f is num ? f.toDouble() : null,
      moonEvent: m['event']?.toString(),
    );
  }

  /// Nom de la phase de lune.
  String? get moonLabel {
    final f = moonFraction;
    if (f == null) return null;
    if (moonEvent == 'full') return 'Pleine lune ce soir';
    if (moonEvent == 'new') return 'Nouvelle lune aujourd’hui';
    return moonPhaseLabel(f);
  }

  /// Fraction à dessiner (le jour de l'événement, la lune exacte).
  double? get moonFractionAffichee => switch (moonEvent) {
    'full' => 0.5,
    'new' => 0.0,
    _ => moonFraction,
  };
}

/// Série de jours côté serveur (11/10/2026) : une série par compte, validée
/// par une action réelle du jour (jour Europe/Paris), avec record.
class StreakStatus {
  const StreakStatus({
    required this.current,
    required this.best,
    required this.activeToday,
    this.lastActiveDate,
    this.today,
  });

  final int current;
  final int best;
  final bool activeToday;
  final String? lastActiveDate;
  final String? today;

  factory StreakStatus.fromJson(Map<String, dynamic> j) => StreakStatus(
    current: _asInt(j['current']),
    best: _asInt(j['best']),
    activeToday: j['active_today'] == true,
    lastActiveDate: j['last_active_date']?.toString(),
    today: j['today']?.toString(),
  );
}

/// Un proche de l'utilisateur (11/10/2026).
class Relative {
  const Relative({
    required this.id,
    required this.name,
    this.relation = '',
    this.birthDate,
    this.sign,
  });

  final String id;
  final String name;
  final String relation;
  final DateTime? birthDate;
  final String? sign;

  factory Relative.fromJson(Map<String, dynamic> j) => Relative(
    id: (j['id'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    relation: (j['relation'] ?? '').toString(),
    birthDate: DateTime.tryParse((j['birth_date'] ?? '').toString()),
    sign: j['sign']?.toString(),
  );
}

class RewardsApi {
  RewardsApi(this._client);

  final ApiClient _client;

  // --- Compatibilité par signes (18/11/2026) -------------------------

  /// Lecture gratuite, sans IA : `{titre, resume, sections, rapproche,
  /// eloigne, mention}` (slugs : `belier`, `gemeaux`…).
  Future<Map<String, dynamic>> getCompatibiliteSignes(
    String bearer, {
    required String a,
    required String b,
  }) => _client.getJson(
    '/api/app/compatibilite-signes?a=${Uri.encodeQueryComponent(a)}'
    '&b=${Uri.encodeQueryComponent(b)}',
    bearer: bearer,
  );

  // --- Ton ciel du jour (11/10/2026) ----------------------------------

  Future<SkyToday> getSkyToday(String bearer) async {
    final json = await _client.getJson('/api/app/sky/today', bearer: bearer);
    return SkyToday.fromJson(json);
  }

  // --- Série de jours (11/10/2026) -----------------------------------

  Future<StreakStatus> getStreak(String bearer) async {
    final json = await _client.getJson('/api/app/streak', bearer: bearer);
    return StreakStatus.fromJson(json);
  }

  /// Action réelle du jour (`thought`, `tirage`, `explorer`, `sky`, `chat`).
  /// `localStreak` / `localLastDay` : série locale de l'ancienne version,
  /// reprise une seule fois par le serveur si elle est plus grande.
  Future<StreakStatus> recordStreakAction(
    String bearer,
    String action, {
    int? localStreak,
    String? localLastDay,
  }) async {
    final json = await _client.postJson('/api/app/streak/action', {
      'action': action,
      if (localStreak != null && localStreak > 0) 'local_streak': localStreak,
      'local_last_day': ?localLastDay,
    }, bearer: bearer);
    return StreakStatus.fromJson(json);
  }

  // --- Code partenaire (30/10/2026) -----------------------------------

  /// `eligible` : aucun code saisi et aucun achat -> le champ peut s'afficher.
  Future<ReferralStatus> getReferralStatus(String bearer) async {
    final json = await _client.getJson('/api/referral/status', bearer: bearer);
    return ReferralStatus.fromJson(json);
  }

  /// Rattache le compte au partenaire (1 h offerte, une seule fois). Refus :
  /// [ApiException] avec `code` `invalid_code`, `already_referred`,
  /// `already_purchased` ou `own_code`.
  Future<ReferralResult> applyReferralCode(String bearer, String code) async {
    final json = await _client.postJson('/api/referral/apply', {
      'code': code,
    }, bearer: bearer);
    return ReferralResult.fromJson(json);
  }

  // --- Parrainage entre amies (11/11/2026, étape 8) -------------------

  /// Code et lien personnels + récompenses du mois (plafond 3).
  Future<InviteStatus> getInvite(String bearer) async {
    final json = await _client.getJson('/api/app/invite', bearer: bearer);
    return InviteStatus.fromJson(json);
  }

  /// Code d'une amie : 3 réponses offertes. Refus : [ApiException] avec
  /// `code` `invalid_code`, `own_code`, `already_invited` ou `too_late`.
  Future<int> applyInvite(String bearer, String code) async {
    final json = await _client.postJson('/api/app/invite/apply', {
      'code': code,
    }, bearer: bearer);
    return (json['replies'] is int) ? json['replies'] as int : 0;
  }

  // --- Mes proches (11/10/2026) ---------------------------------------

  Future<List<Relative>> listRelatives(String bearer) async {
    final json = await _client.getJson('/api/app/relatives', bearer: bearer);
    final raw = json['relatives'];
    if (raw is! List) return const [];
    return [
      for (final r in raw)
        if (r is Map<String, dynamic>) Relative.fromJson(r),
    ];
  }

  Future<Relative> addRelative(
    String bearer, {
    required String name,
    String relation = '',
    DateTime? birthDate,
  }) async {
    final json = await _client.postJson('/api/app/relatives', {
      'name': name,
      'relation': relation,
      if (birthDate != null)
        'birth_date': birthDate.toIso8601String().substring(0, 10),
    }, bearer: bearer);
    return Relative.fromJson(json);
  }

  Future<void> deleteRelative(String bearer, String id) async {
    await _client.deleteJson('/api/app/relatives/$id', bearer: bearer);
  }

  /// La roue peut-elle s'afficher maintenant ? (aucun crédit)
  Future<GiftWheelResult> checkGiftWheel(String bearer) async {
    final json = await _client.postJson('/api/app/rewards/gift-wheel', const {
      'check': true,
    }, bearer: bearer);
    return GiftWheelResult.fromJson(json);
  }

  /// Roue en réponses : droit disponible ? (aucun crédit). [grantId] :
  /// droit d'une notification ; [installationId] : une roue par téléphone.
  Future<RoueDroit> checkRoue(
    String bearer, {
    String? installationId,
    String? grantId,
  }) async {
    final json = await _client.postJson('/api/app/rewards/wheel/check', {
      'installation_id': ?installationId,
      'grant_id': ?grantId,
    }, bearer: bearer);
    return RoueDroit.fromJson(json);
  }

  /// Tour de roue : le serveur tire +1, +2 ou +3 réponses et les crédite.
  Future<RoueTour> tournerRoue(String bearer, String grantId) async {
    final json = await _client.postJson('/api/app/rewards/wheel/spin', {
      'grant_id': grantId,
    }, bearer: bearer);
    return RoueTour.fromJson(json);
  }

  /// Oui / Non : questions restantes aujourd'hui (`null` = sans limite).
  Future<({int? restantes, bool premium})> ouiNonStatut(String bearer) async {
    final j = await _client.getJson('/api/app/oui-non', bearer: bearer);
    return (
      restantes: (j['restantes'] as num?)?.toInt(),
      premium: j['premium'] == true,
    );
  }

  /// Oui / Non : le serveur tire la carte et le guide répond. 429 `quota`
  /// quand la question du jour est déjà posée.
  Future<OuiNonReponse> ouiNon(String bearer, String question) async {
    final j = await _client.postJson('/api/app/oui-non', {
      'question': question,
    }, bearer: bearer);
    return OuiNonReponse.fromJson(j);
  }

  /// La Machine des Arcanes : solde, tirage du jour et échanges proposés.
  Future<MachineEtat> machineEtat(String bearer) async {
    final j = await _client.getJson('/api/app/machine', bearer: bearer);
    return MachineEtat.fromJson(j);
  }

  /// Tire les trois cartes du jour. 403 `distress` / `minor_declared`, 503.
  Future<MachineResultat> machineTirer(String bearer) async {
    final j = await _client.postJson(
      '/api/app/machine/spin',
      <String, dynamic>{},
      bearer: bearer,
    );
    return MachineResultat.fromJson(j);
  }

  /// Échange des jetons (`reponse` ou `tirage`) ; `ref` est un uuid propre à
  /// l'échange, rejouable sans double débit. 409 `insufficient_tokens`.
  Future<MachineEchangeResultat> machineEchanger(
    String bearer, {
    required String choix,
    required String ref,
  }) async {
    final j = await _client.postJson('/api/app/machine/exchange', {
      'choix': choix,
      'ref': ref,
    }, bearer: bearer);
    return MachineEchangeResultat.fromJson(j);
  }

  /// État de la Salle du Tarot (jetons, série, cinq jeux du jour).
  Future<SalleEtat> salleEtat(String bearer) async {
    final j = await _client.getJson('/api/app/salle', bearer: bearer);
    return SalleEtat.fromJson(j);
  }

  /// Joue un jeu de la Salle. `choix` n'est envoyé que s'il est donné
  /// (coffre : 0..2 ; pendule : "amour" | "travail" | "toi").
  Future<SallePartie> salleJouer(
    String bearer, {
    required String jeu,
    Object? choix,
  }) async {
    final j = await _client.postJson('/api/app/salle/play', {
      'jeu': jeu,
      'choix': ?choix,
    }, bearer: bearer);
    return SallePartie.fromJson(j);
  }

  /// Interrupteur « Offres » des notifications (10/10/2026).
  Future<bool> getOffersPush(String bearer) async {
    final json = await _client.getJson('/api/app/push/offers', bearer: bearer);
    return json['enabled'] != false;
  }

  Future<bool> setOffersPush(String bearer, bool enabled) async {
    final json = await _client.postJson('/api/app/push/offers', {
      'enabled': enabled,
    }, bearer: bearer);
    return json['enabled'] != false;
  }

  /// Offre à l'ouverture : `true` si le serveur l'autorise (compte gratuit,
  /// sans temps, pas en détresse).
  Future<bool> checkOpenOffer(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/offer-check',
      const {},
      bearer: bearer,
    );
    return json['eligible'] == true;
  }

  /// Roue « question offerte » : affichable ? (aucun crédit)
  Future<GiftWheelResult> checkQuestionWheel(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/question-wheel',
      const {'check': true},
      bearer: bearer,
    );
    return GiftWheelResult.fromJson(json);
  }

  /// Tirage : le serveur crédite une question au guide (une fois).
  Future<GiftWheelResult> spinQuestionWheel(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/question-wheel',
      const {},
      bearer: bearer,
    );
    return GiftWheelResult.fromJson(json);
  }

  /// Lance la roue : le serveur crédite +3 min une seule fois.
  Future<GiftWheelResult> spinGiftWheel(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/gift-wheel',
      const {},
      bearer: bearer,
    );
    return GiftWheelResult.fromJson(json);
  }

  Future<ShareProgress> recordDailyShare(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/daily-share',
      const {},
      bearer: bearer,
    );
    return ShareProgress.fromJson(json);
  }

  Future<ShareProgress> getShareProgress(String bearer) async {
    final json = await _client.getJson(
      '/api/app/rewards/share-progress',
      bearer: bearer,
    );
    return ShareProgress.fromJson(json);
  }

  Future<RewardWallet> getWallet(String bearer) async {
    final json = await _client.getJson(
      '/api/app/rewards/wallet',
      bearer: bearer,
    );
    return RewardWallet.fromJson(json);
  }

  Future<String> createAdmobRewardSession(String bearer) async {
    final json = await _client.postJson(
      '/api/app/rewards/admob/session',
      const {},
      bearer: bearer,
    );
    final id = json['session_id']?.toString() ?? '';
    if (id.isEmpty) throw const FormatException('session_id manquant');
    return id;
  }

  Future<String> createExplorerRewardSession({
    required String bearer,
    required String experienceType,
  }) async {
    final json = await _client.postJson('/api/app/rewards/admob/session', {
      'purpose': 'explorer_$experienceType',
    }, bearer: bearer);
    final id = json['session_id']?.toString() ?? '';
    if (id.isEmpty) throw const FormatException('session_id manquant');
    return id;
  }

  Future<ExplorerGenerationStatus> getExplorerGenerationStatus({
    required String bearer,
    required String experienceType,
  }) async {
    final path = Uri(
      path: '/api/app/explorer/generation-status',
      queryParameters: {'experience_type': experienceType},
    ).toString();
    final json = await _client.getJson(path, bearer: bearer);
    return ExplorerGenerationStatus.fromJson(json);
  }

  Future<bool> isAdmobRewardCredited({
    required String bearer,
    required String sessionId,
  }) async {
    final json = await _client.getJson(
      '/api/app/rewards/admob/session/$sessionId',
      bearer: bearer,
    );
    return json['credited'] == true;
  }

  Future<RewardClaimResult> claimAction({
    required String bearer,
    required String actionKey,
    String? eventId,
  }) async {
    final body = <String, dynamic>{'action_key': actionKey};
    if (eventId != null) body['event_id'] = eventId;
    final json = await _client.postJson(
      '/api/app/rewards/claim',
      body,
      bearer: bearer,
    );
    return RewardClaimResult.fromJson(json);
  }

  /// `POST /api/app/rewards/express-consultation { product_key,
  /// idempotency_key }`. `idempotencyKey` DOIT être stable pour UNE même
  /// tentative d'achat (générée une fois côté appelant, réutilisée telle
  /// quelle sur un retry) — jamais un montant/coût/durée envoyé ici.
  Future<ExpressConsultationResult> purchaseExpressConsultation({
    required String bearer,
    required String productKey,
    required String idempotencyKey,
  }) async {
    final json = await _client.postJson(
      '/api/app/rewards/express-consultation',
      {'product_key': productKey, 'idempotency_key': idempotencyKey},
      bearer: bearer,
    );
    return ExpressConsultationResult.fromJson(json);
  }
}

class ExplorerGenerationStatus {
  const ExplorerGenerationStatus({
    required this.experienceType,
    required this.isPremium,
    required this.generationCount,
    required this.firstFreeAvailable,
    required this.entitlementsAvailable,
    required this.canGenerate,
    required this.rewardRequired,
    this.dailyQuotaExhausted = false,
    this.premiumRequired = false,
    this.offerteAujourdhui = false,
    this.offreDisponible = false,
  });

  final String experienceType;
  final bool isPremium;
  final int generationCount;
  final bool firstFreeAvailable;
  final int entitlementsAvailable;
  final bool canGenerate;
  final bool rewardRequired;
  final bool dailyQuotaExhausted;

  /// 11/11/2026 : hors abonnement, expérience autre que celle du jour.
  final bool premiumRequired;

  /// 02/12/2026 : l'expérience est offerte aujourd'hui (le mercredi pour
  /// les payantes). Absent d'un ancien serveur : `false`.
  final bool offerteAujourdhui;

  /// L'offre du jour n'a pas encore été utilisée par ce compte.
  final bool offreDisponible;

  factory ExplorerGenerationStatus.fromJson(Map<String, dynamic> json) =>
      ExplorerGenerationStatus(
        experienceType: (json['experience_type'] ?? '').toString(),
        isPremium: json['is_premium'] == true,
        generationCount: (json['generation_count'] as num?)?.toInt() ?? 0,
        firstFreeAvailable: json['first_free_available'] == true,
        entitlementsAvailable:
            (json['entitlements_available'] as num?)?.toInt() ?? 0,
        canGenerate: json['can_generate'] == true,
        rewardRequired: json['reward_required'] == true,
        dailyQuotaExhausted: json['daily_quota_exhausted'] == true,
        premiumRequired: json['premium_required'] == true,
        offerteAujourdhui: json['offerte_aujourdhui'] == true,
        offreDisponible: json['offre_disponible'] == true,
      );
}

/// État du code partenaire du compte (`GET /api/referral/status`).
class ReferralStatus {
  const ReferralStatus({required this.eligible, this.code});

  final bool eligible;
  final String? code;

  factory ReferralStatus.fromJson(Map<String, dynamic> j) => ReferralStatus(
    eligible: j['eligible'] == true,
    code: j['code']?.toString(),
  );
}

/// Code accepté (`POST /api/referral/apply`).
class ReferralResult {
  const ReferralResult({required this.code, required this.bonusSeconds});

  final String code;
  final int bonusSeconds;

  factory ReferralResult.fromJson(Map<String, dynamic> j) => ReferralResult(
    code: j['code']?.toString() ?? '',
    bonusSeconds: _asInt(j['bonus_seconds']),
  );
}

/// Parrainage (`GET /api/app/invite`).
class InviteStatus {
  const InviteStatus({
    required this.code,
    required this.link,
    required this.rewardsThisMonth,
    required this.monthlyCap,
    required this.friendReplies,
    required this.inviterReplies,
    this.shareLink,
  });

  final String code;
  final String link;
  final int rewardsThisMonth;
  final int monthlyCap;
  final int friendReplies;
  final int inviterReplies;

  /// Lien de partage fourni par le serveur (`share_link`), s'il existe.
  final String? shareLink;

  /// Page de parrainage du site (J8, 02/12/2026) : elle ouvre le bon magasin
  /// (App Store ou Google Play) selon le téléphone de l'amie. Priorité au
  /// `share_link` du serveur ; sinon `/go/invite/<CODE>` (code en
  /// majuscules dans le chemin) ; sans code, l'ancien `link`.
  static const lienParrainageBase = 'https://auryelvoyance.com/go/invite';

  String get lienPartage {
    final serveur = shareLink?.trim() ?? '';
    if (serveur.isNotEmpty) return serveur;
    final c = code.trim().toUpperCase();
    if (c.isEmpty) return link;
    return '$lienParrainageBase/${Uri.encodeComponent(c)}';
  }

  factory InviteStatus.fromJson(Map<String, dynamic> j) {
    int n(Object? v, int d) => v is int ? v : d;
    return InviteStatus(
      code: (j['code'] ?? '').toString(),
      link: (j['link'] ?? '').toString(),
      rewardsThisMonth: n(j['rewards_this_month'], 0),
      monthlyCap: n(j['monthly_cap'], 3),
      friendReplies: n(j['friend_replies'], 3),
      inviterReplies: n(j['inviter_replies'], 3),
      shareLink: j['share_link'] is String ? j['share_link'] as String : null,
    );
  }
}
