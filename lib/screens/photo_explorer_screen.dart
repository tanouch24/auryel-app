import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../services/review_prompter.dart';
import '../widgets/achat_tirage.dart'
    show estRefusSansTirage, ouvrirAchatTirage;
import '../widgets/explorer_du_jour.dart'
    show
        kExplorerPremiumRequis,
        kLectureNonEcrite,
        kOffreDejaUtilisee,
        messageQuotaExplorer;
import '../widgets/explorer_report_button.dart';
import '../analytics/first_party_analytics.dart';
import '../api/api_client.dart';
import '../data/structured_explorer.dart';
import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_screen_controls.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import 'onboarding/email_auth_screen.dart';
import 'structured_explorer_guide.dart';
import '../widgets/explorer_premium.dart';
import '../widgets/explorer_share.dart';
import '../config/app_mode.dart';

enum _PhotoPhase { entry, preparing, loading, result }

class PhotoExplorerScreen extends StatefulWidget {
  const PhotoExplorerScreen({super.key, required this.experienceType});
  final String experienceType;

  @override
  State<PhotoExplorerScreen> createState() => _PhotoExplorerScreenState();
}

class _PhotoExplorerScreenState extends State<PhotoExplorerScreen> {
  final _picker = ImagePicker();
  _PhotoPhase _phase = _PhotoPhase.entry;
  Uint8List? _photo;
  StructuredExplorerReading? _reading;

  /// Dernière lecture enregistrée : proposée par un lien, jamais imposée à
  /// l'ouverture (l'expérience s'ouvre toujours sur son entrée).
  StructuredExplorerReading? _lastReading;
  String? _error;
  String? _requestKey;
  Future<StructuredExplorerReading>? _generation;
  bool _restored = false;
  bool _restoreResolved = false;

  bool get _isPalm => widget.experienceType == 'palm';
  String get _title => _isPalm ? 'Lecture de la main' : 'Marc de café';
  IconData get _icon =>
      _isPalm ? PhosphorIconsRegular.handPalm : PhosphorIconsRegular.coffee;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_restored) return;
    _restored = true;
    unawaited(_restoreBeforeShowingHero());
  }

  Future<void> _restoreBeforeShowingHero() async {
    try {
      await _restore();
    } finally {
      if (mounted) setState(() => _restoreResolved = true);
    }
  }

  Future<void> _restore() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.structuredExplorerApi;
    final token = await auth?.currentToken();
    if (!mounted || api == null || token == null || token.isEmpty) return;
    try {
      final reading = await api.latest(
        bearer: token,
        experienceType: widget.experienceType,
      );
      if (!mounted) return;
      setState(() => _lastReading = reading);
    } on ApiException catch (e) {
      if (e.statusCode != 404) return;
    } on ApiNetworkException {
      // L'écran de capture reste accessible et ne consomme aucun droit.
    }
  }

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _error = null;
      _phase = _PhotoPhase.preparing;
    });
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 90,
      );
      if (!mounted) return;
      if (file == null) {
        setState(() => _phase = _PhotoPhase.entry);
        return;
      }
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null || decoded.width < 480 || decoded.height < 480) {
        setState(() {
          _phase = _PhotoPhase.entry;
          _error = 'Choisis une image nette, d’au moins 480 × 480 pixels.';
        });
        return;
      }
      final oriented = img.bakeOrientation(decoded);
      final resized = img.copyResize(
        oriented,
        width: oriented.width >= oriented.height ? 1280 : null,
        height: oriented.height > oriented.width ? 1280 : null,
        interpolation: img.Interpolation.average,
      );
      final jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: 82));
      if (jpeg.length > 4 * 1024 * 1024) {
        setState(() {
          _phase = _PhotoPhase.entry;
          _error = 'Cette photo est trop lourde. Essaie une image plus légère.';
        });
        return;
      }
      setState(() {
        _photo = jpeg;
        _requestKey = null;
        _phase = _PhotoPhase.preparing;
      });
      await _analyze();
    } catch (_) {
      if (mounted) {
        setState(() {
          _phase = _PhotoPhase.entry;
          _error = 'Impossible de lire cette image. Essaie une autre photo.';
        });
      }
    }
  }

  Future<void> _analyze() async {
    final auth = AuthScope.of(context);
    final api = auth.structuredExplorerApi;
    if (_photo == null || api == null) return;
    final token = await auth.currentToken();
    if (!mounted) return;
    if (token == null || token.isEmpty) {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const EmailAuthScreen()));
      return;
    }
    _requestKey ??= generateIdempotencyKey(widget.experienceType);
    final generation = trackExplorerGeneration(
      api.createPhotoReading(
        bearer: token,
        experienceType: widget.experienceType,
        jpegBytes: _photo!,
        idempotencyKey: _requestKey!,
      ),
    );
    setState(() {
      _phase = _PhotoPhase.loading;
      _error = null;
      _generation = generation;
    });
  }

  void _showLastReading() {
    final reading = _lastReading;
    if (reading == null) return;
    setState(() {
      _reading = reading;
      _phase = _PhotoPhase.result;
    });
    unawaited(_log('explorer_result_viewed', reading));
  }

  void _generationSucceeded(StructuredExplorerReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
      _lastReading = reading;
      _photo = null;
      _generation = null;
      _phase = _PhotoPhase.result;
    });
    unawaited(_log('explorer_experience_completed', reading));
    unawaited(_log('explorer_result_viewed', reading));
    unawaited(ReviewPrompter.instance.onExplorerResultViewed());
  }

  Future<void> _generationFailed(Object error) async {
    final auth = AuthScope.of(context);
    if (error is ApiUnauthorizedException) {
      await auth.invalidateSession();
      if (!mounted) return;
      setState(() {
        _generation = null;
        _photo = null;
        _phase = _PhotoPhase.entry;
      });
      return;
    }
    if (!mounted) return;
    // Compte gratuit sans tirage : la photo est gardée, l'achat proposé,
    // puis la lecture relancée avec la même photo et la même clé.
    if (estRefusSansTirage(error)) {
      setState(() {
        _generation = null;
        _phase = _PhotoPhase.entry;
        _error = null;
      });
      final achete = await ouvrirAchatTirage(
        context,
        experienceType: widget.experienceType,
      );
      if (!mounted) return;
      if (achete && _photo != null) {
        await _analyze();
      } else {
        setState(() => _error = kExplorerPremiumRequis);
      }
      return;
    }
    // Photo refusée (qualité ou image inexploitable) : il faut en prendre
    // une autre. Toute autre erreur garde la photo pour réessayer.
    final photoRefusee =
        error is ApiException &&
        (error.code == 'photo_quality_insufficient' ||
            error.code == 'palm_result_unusable');
    setState(() {
      _generation = null;
      if (photoRefusee) {
        _photo = null;
        _requestKey = null;
      }
      _phase = _PhotoPhase.entry;
      _error = error is ApiException
          ? switch (error.code) {
              'explorer_daily_quota_exhausted' => messageQuotaExplorer(context),
              'photo_quality_insufficient' => messagePhotoRefusee(
                error.details?['quality_reason'],
              ),
              'palm_result_unusable' =>
                'Les lignes de ta main ne se lisent pas assez sur cette '
                    'photo. Reprends-la de face, paume bien ouverte, avec '
                    'plus de lumière.',
              'explorer_generation_failed' => kLectureNonEcrite,
              'explorer_offer_already_used' => kOffreDejaUtilisee,
              _ =>
                'Cette lecture n’a pas pu être écrite. Ta photo est gardée : '
                    'réessaie dans un instant.',
            }
          : error is ApiNetworkException
          ? 'Connexion impossible. Vérifie ton réseau : ta photo est gardée.'
          : 'Cette lecture n’a pas pu être écrite. Ta photo est gardée : '
                'réessaie dans un instant.';
    });
  }

  void _changerDePhoto() {
    setState(() {
      _photo = null;
      _requestKey = null;
      _error = null;
    });
  }

  void _startNewReading() {
    // Keep the persisted latest reading untouched. A successful request will
    // replace it server-side; cancel/failure can restore it on the next open.
    setState(() {
      _photo = null;
      _error = null;
      _requestKey = null;
      _phase = _PhotoPhase.entry;
    });
  }

  Future<void> _log(String event, StructuredExplorerReading reading) async {
    await FirstPartyAnalyticsScope.maybeReadOf(context)?.log(
      event,
      properties: {'source_type': widget.experienceType},
      idempotencyKey: '$event:${reading.readingId}',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: Key('${widget.experienceType}-screen'),
    backgroundColor: AuryelColors.backgroundDeep,
    // Entrée et résultat : en-têtes immersifs avec retour superposé.
    appBar: _phase != _PhotoPhase.preparing
        ? null
        : AppBar(
            leading: const ExplorerBackButton(),
            automaticallyImplyLeading: false,
            title: Text(
              _title,
              style: AuryelText.body(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
          ),
    body: _phase == _PhotoPhase.loading && _generation != null
        ? Stack(
            children: [
              Positioned.fill(
                child: ExplorerGenerationTransition<StructuredExplorerReading>(
                  assetPath: explorerVideoAssetFor(widget.experienceType)!,
                  result: _generation!,
                  onSuccess: _generationSucceeded,
                  onError: _generationFailed,
                ),
              ),
              const Positioned(
                top: 4,
                left: 6,
                child: SafeArea(child: ExplorerBackButton()),
              ),
            ],
          )
        : Stack(
            children: [
              const Positioned.fill(child: NightSkyBackground()),
              SafeArea(
                top: _phase == _PhotoPhase.preparing,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: switch (_phase) {
                    _PhotoPhase.entry => _entry(),
                    _PhotoPhase.preparing => _loading(),
                    _PhotoPhase.loading => const SizedBox.shrink(),
                    _PhotoPhase.result => _result(_reading!),
                  },
                ),
              ),
            ],
          ),
  );

  Widget _entry() => ListView(
    key: const ValueKey('photo-explorer-entry'),
    padding: EdgeInsets.zero,
    children: [
      ExplorerHero(
        experienceType: widget.experienceType,
        showVideo: _restoreResolved,
        title: _isPalm
            ? 'Les lignes de ta paume'
            : 'Les formes au fond de la tasse',
        subtitle: _isPalm
            ? 'Une lecture symbolique, attentive à ce que la photo montre réellement.'
            : 'Une lecture symbolique inspirée des formes réellement visibles.',
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExplorerTipCard(
              title: 'Pour une belle lecture',
              tips: _isPalm
                  ? const [
                      (
                        PhosphorIconsLight.handPalm,
                        'Main ouverte, paume face à l’objectif, doigts visibles.',
                      ),
                      (
                        PhosphorIconsLight.sun,
                        'Une lumière douce, sans contre-jour.',
                      ),
                      (
                        PhosphorIconsLight.aperture,
                        'Une image nette, prise d’assez près.',
                      ),
                    ]
                  : const [
                      (
                        PhosphorIconsLight.coffee,
                        'Montre l’intérieur de la tasse et le marc de près.',
                      ),
                      (
                        PhosphorIconsLight.sun,
                        'Une lumière claire, sans reflets.',
                      ),
                      (
                        PhosphorIconsLight.aperture,
                        'Une image nette, vue de dessus.',
                      ),
                    ],
            ),
            if (_photo case final photo?) ...[
              const SizedBox(height: 22),
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(
                    photo,
                    key: const Key('photo-explorer-kept-photo'),
                    height: 140,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              AuryelGoldButton(
                key: const Key('photo-explorer-retry'),
                onTap: _analyze,
                label: 'Réessayer avec cette photo',
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                key: const Key('photo-explorer-change-photo'),
                onPressed: _changerDePhoto,
                child: const Text('Changer de photo'),
              ),
            ],
            if (_photo == null) ...[
              const SizedBox(height: 22),
              AuryelGoldButton(
                key: const Key('photo-explorer-camera'),
                onTap: () => _pick(ImageSource.camera),
                label: 'Prendre une photo',
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('photo-explorer-gallery'),
                onPressed: () => _pick(ImageSource.gallery),
                icon: const PhosphorIcon(PhosphorIconsRegular.image, size: 20),
                label: const Text('Choisir dans mes photos'),
              ),
              if (_lastReading != null) ...[
                const SizedBox(height: 6),
                ExplorerLastReadingLink(
                  key: const Key('photo-explorer-last-reading'),
                  onTap: _showLastReading,
                ),
              ],
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: AuryelText.body(color: AuryelColors.goldLight),
              ),
            ],
            const SizedBox(height: 18),
            const ExplorerPrivacyNote(
              'La photo sert uniquement à préparer cette lecture et n’est pas conservée.',
            ),
          ],
        ),
      ),
    ],
  );

  Widget _loading() => Center(
    key: const ValueKey('photo-explorer-loading'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PhosphorIcon(_icon, size: 54, color: AuryelColors.goldLight),
        const SizedBox(height: 18),
        const SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.2,
            color: AuryelColors.goldLight,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'La lecture se dessine…',
          style: AuryelText.displaySerif(fontSize: 22),
        ),
      ],
    ),
  );

  Widget _result(StructuredExplorerReading reading) {
    final result = reading.result;
    String value(String key) => (result[key] ?? '').toString().trim();
    final interpretation = result['interpretation'];
    final sections = <(String, String)>[];
    final palmPresentation = _isPalm
        ? PalmReadingPresentation.fromResult(result)
        : null;
    if (palmPresentation != null) {
      sections.addAll(palmPresentation.sections);
    } else if (interpretation is String && interpretation.trim().isNotEmpty) {
      sections.add(('Lecture', interpretation.trim()));
    }
    return ListView(
      key: const ValueKey('photo-explorer-result'),
      padding: EdgeInsets.zero,
      children: [
        ExplorerResultHeader(
          experienceType: widget.experienceType,
          label: _isPalm ? 'Lecture de ta main' : 'Marc de café',
          title: _isPalm ? 'Ce que dit ta main' : 'Ce que dit ta tasse',
          quote: _isPalm ? palmPresentation!.hook : value('reflection'),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_isPalm && result['visible_shapes'] is List)
                _section(
                  'Formes visibles',
                  (result['visible_shapes'] as List).whereType<String>().join(
                    ' · ',
                  ),
                ),
              if (!_isPalm && value('dominant_zone').isNotEmpty)
                _section('Zone dominante', value('dominant_zone')),
              if (!_isPalm && result['symbols'] is List)
                _section(
                  'Symboles',
                  (result['symbols'] as List).whereType<String>().join(' · '),
                ),
              for (final section in sections) _section(section.$1, section.$2),
              if (_isPalm && palmPresentation!.guideQuestion.isNotEmpty)
                _section(
                  coachText('UNE QUESTION POUR TON GUIDE'),
                  palmPresentation.guideQuestion,
                ),
              const SizedBox(height: 14),
              AuryelGoldButton(
                key: const Key('photo-explorer-talk-to-guide'),
                onTap: () => openStructuredExplorerGuide(context, reading),
                label: coachText('En parler à mon guide'),
              ),
              const SizedBox(height: 10),
              ExplorerShareButton(reading: reading),
              const SizedBox(height: 6),
              TextButton(
                key: const Key('photo-explorer-new-reading'),
                onPressed: _startNewReading,
                child: const Text('Faire une nouvelle lecture'),
              ),
              ExplorerReportButton(
                experienceType: widget.experienceType,
                readingId: reading.readingId,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String title, String text) =>
      ExplorerResultSection(title: title, text: text, emptyPlaceholder: text);
}

/// Message d'une photo refusée par le serveur : la raison donnée (courte,
/// déjà filtrée côté serveur) quand elle existe, puis le conseil habituel.
@visibleForTesting
String messagePhotoRefusee(Object? raison) {
  const conseil = 'Reprends-la avec plus de lumière et un cadrage net.';
  var texte = raison is String ? raison.trim() : '';
  if (texte.isEmpty) {
    return 'La photo ne permet pas une lecture fiable. $conseil';
  }
  if (!RegExp(r'[.!?…]$').hasMatch(texte)) texte = '$texte.';
  return '${texte[0].toUpperCase()}${texte.substring(1)} $conseil';
}
