import 'auryel_profile_signals.dart';
import 'discovery_quiz.dart';

/// Instantané persistable de l'onboarding — l'identité + les données
/// collectées pendant le parcours. Sérialisable en JSON pour la persistance
/// locale mock ; la même forme pourra être renvoyée par l'API réelle au Temps 2.
class OnboardingRecord {
  const OnboardingRecord({
    required this.userId,
    required this.selectedAdvisor,
    required this.firstName,
    required this.birthDate,
    required this.portraitData,
    required this.portraitFeedback,
    this.profileSignals = const AuryelProfileSignals(),
    this.portraitVariantId,
    required this.onboardingCompleted,
    this.onboardingStep = 'first_name',
    this.guideRevealed = false,
    this.quizAnswers,
  });

  final String? userId;
  final String? selectedAdvisor;
  final String? firstName;
  final DateTime? birthDate;
  final String? portraitData;
  final String? portraitFeedback;
  final AuryelProfileSignals profileSignals;
  final String? portraitVariantId;
  final bool onboardingCompleted;
  final String onboardingStep;
  final bool guideRevealed;

  /// Réponses du quiz de découverte (22/10/2026), `null` hors quiz.
  final QuizAnswers? quizAnswers;

  static const empty = OnboardingRecord(
    userId: null,
    selectedAdvisor: null,
    firstName: null,
    birthDate: null,
    portraitData: null,
    portraitFeedback: null,
    profileSignals: AuryelProfileSignals(),
    portraitVariantId: null,
    onboardingCompleted: false,
    onboardingStep: 'first_name',
    guideRevealed: false,
  );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'selectedAdvisor': selectedAdvisor,
    'firstName': firstName,
    'birthDate': birthDate?.toIso8601String(),
    'portraitData': portraitData,
    'portraitFeedback': portraitFeedback,
    'profileSignals': profileSignals.toJson(),
    'portraitVariantId': portraitVariantId,
    'onboardingCompleted': onboardingCompleted,
    'onboardingStep': onboardingStep,
    'guideRevealed': guideRevealed,
    if (quizAnswers != null) 'quizAnswers': quizAnswers!.toJson(),
  };

  factory OnboardingRecord.fromJson(Map<String, dynamic> json) {
    final rawBirthDate = json['birthDate'] as String?;
    return OnboardingRecord(
      userId: json['userId'] as String?,
      selectedAdvisor: json['selectedAdvisor'] as String?,
      firstName: json['firstName'] as String?,
      birthDate: rawBirthDate == null ? null : DateTime.tryParse(rawBirthDate),
      portraitData: json['portraitData'] as String?,
      portraitFeedback: json['portraitFeedback'] as String?,
      profileSignals: json['profileSignals'] is Map
          ? AuryelProfileSignals.fromJson(
              Map<String, dynamic>.from(json['profileSignals'] as Map),
            )
          : const AuryelProfileSignals(),
      portraitVariantId: json['portraitVariantId'] as String?,
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
      onboardingStep: json['onboardingStep'] as String? ?? 'first_name',
      guideRevealed: json['guideRevealed'] as bool? ?? false,
      quizAnswers: json['quizAnswers'] is Map
          ? QuizAnswers.fromJson(
              Map<String, dynamic>.from(json['quizAnswers'] as Map),
            )
          : null,
    );
  }
}
