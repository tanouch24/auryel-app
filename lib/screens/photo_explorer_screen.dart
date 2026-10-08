import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../services/review_prompter.dart';
import '../widgets/explorer_report_button.dart';
import '../analytics/first_party_analytics.dart';
import '../api/api_client.dart';
import '../data/structured_explorer.dart';
import '../state/auth_controller.dart';
import '../state/rewards_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_generation_transition.dart';
import '../widgets/explorer_hero_video.dart';
import '../widgets/explorer_screen_controls.dart';
import 'onboarding/email_auth_screen.dart';
import 'structured_explorer_guide.dart';
import '../state/auryel_state.dart';
import '../widgets/advisors_carousel.dart' show advisorByName;
import '../widgets/explorer_share.dart';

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
      if (!mounted || _phase != _PhotoPhase.entry) return;
      setState(() {
        _reading = reading;
        _phase = _PhotoPhase.result;
      });
      unawaited(_log('explorer_result_viewed', reading));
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
    final generation = api.createPhotoReading(
      bearer: token,
      experienceType: widget.experienceType,
      jpegBytes: _photo!,
      idempotencyKey: _requestKey!,
    );
    setState(() {
      _phase = _PhotoPhase.loading;
      _error = null;
      _generation = generation;
    });
  }

  void _generationSucceeded(StructuredExplorerReading reading) {
    if (!mounted) return;
    setState(() {
      _reading = reading;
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
    setState(() {
      _generation = null;
      _photo = null;
      _phase = _PhotoPhase.entry;
      _error = error is ApiException
          ? switch (error.code) {
              'explorer_daily_quota_exhausted' => 'Ton exploration du jour est terminée. Tu pourras en faire une autre demain.',
              'photo_quality_insufficient' => 'La photo ne permet pas une lecture fiable. Reprends-la avec plus de lumière et un cadrage net.',
              _ => 'Cette lecture ne peut pas être préparée pour le moment.',
            }
          : error is ApiNetworkException
          ? 'Connexion impossible. Réessaie dans un instant.'
          : 'Cette lecture ne peut pas être préparée pour le moment.';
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
    appBar: _phase == _PhotoPhase.loading
        ? null
        : AppBar(
            leading: const ExplorerBackButton(),
            automaticallyImplyLeading: false,
            title: Text(_title),
            backgroundColor: Colors.transparent,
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
        : SafeArea(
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
  );

  Widget _entry() => ListView(
    key: const ValueKey('photo-explorer-entry'),
    padding: const EdgeInsets.fromLTRB(24, 0, 24, 36),
    children: [
      if (_restoreResolved)
        ExplorerHeroVideo(experienceType: widget.experienceType, height: 340),
      const SizedBox(height: 14),
      Text(
        _isPalm ? 'Les lignes de ta paume' : 'Les formes au fond de la tasse',
        style: AuryelText.display(fontSize: 27),
      ),
      const SizedBox(height: 10),
      Text(
        _isPalm
            ? 'Une lecture symbolique, attentive à ce que la photo montre réellement.'
            : 'Une lecture symbolique inspirée des formes réellement visibles.',
        style: AuryelText.body(color: AuryelColors.textMuted),
      ),
      const SizedBox(height: 18),
      Text(
        _isPalm
            ? 'Main ouverte, paume face à l’objectif, doigts visibles. Choisis une lumière douce et une image nette.'
            : 'Montre l’intérieur de la tasse et le marc de près. Évite les reflets et privilégie une lumière claire.',
        style: AuryelText.body(fontSize: 14, color: AuryelColors.textSecondary),
      ),
      if (_photo == null) ...[
        const SizedBox(height: 22),
        OutlinedButton.icon(
          key: const Key('photo-explorer-camera'),
          onPressed: () => _pick(ImageSource.camera),
          icon: const Icon(PhosphorIconsRegular.camera),
          label: const Text('Prendre une photo'),
        ),
        TextButton.icon(
          key: const Key('photo-explorer-gallery'),
          onPressed: () => _pick(ImageSource.gallery),
          icon: const Icon(PhosphorIconsRegular.image),
          label: const Text('Choisir dans mes photos'),
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: AuryelText.body(color: AuryelColors.goldLight)),
      ],
      const SizedBox(height: 12),
      Text(
        'La photo sert uniquement à préparer cette lecture et n’est pas conservée.',
        style: AuryelText.body(fontSize: 11, color: AuryelColors.textMuted),
      ),
    ],
  );

  Widget _loading() => Center(
    key: const ValueKey('photo-explorer-loading'),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_icon, size: 54, color: AuryelColors.goldLight),
        const SizedBox(height: 18),
        const CircularProgressIndicator(),
        const SizedBox(height: 14),
        Text('La lecture se dessine…', style: AuryelText.body()),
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
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 36),
      children: [
        Text(
          _isPalm ? 'LECTURE DE TA MAIN' : _title,
          style: AuryelText.display(fontSize: 27),
        ),
        if (_isPalm && palmPresentation!.hook.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            palmPresentation.hook,
            style: AuryelText.body(fontSize: 17, color: AuryelColors.textCream),
          ),
        ],
        if (!_isPalm && result['visible_shapes'] is List)
          _section(
            'Formes visibles',
            (result['visible_shapes'] as List).whereType<String>().join(' · '),
          ),
        if (!_isPalm && value('dominant_zone').isNotEmpty)
          _section('Zone dominante', value('dominant_zone')),
        if (!_isPalm && result['symbols'] is List)
          _section(
            'Symboles',
            (result['symbols'] as List).whereType<String>().join(' · '),
          ),
        for (final section in sections) _section(section.$1, section.$2),
        if (!_isPalm && value('reflection').isNotEmpty)
          _section('Piste de réflexion', value('reflection')),
        if (_isPalm && palmPresentation!.guideQuestion.isNotEmpty)
          _section(
            'UNE QUESTION POUR TON GUIDE',
            palmPresentation.guideQuestion,
          ),
        const SizedBox(height: 14),
        ElevatedButton(
          key: const Key('photo-explorer-talk-to-guide'),
          onPressed: () => openStructuredExplorerGuide(context, reading),
          child: const Text('En parler avec mon guide'),
        ),
        const SizedBox(height: 10),
        ExplorerShareButton(
          reading: reading,
          guideName: advisorByName(
            AuryelStateScope.of(context).selectedAdvisor ?? '',
          ).name,
        ),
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
    );
  }

  Widget _section(String title, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AuryelText.body(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(
          text,
          style: AuryelText.body(fontSize: 16, color: AuryelColors.textMuted),
        ),
      ],
    ),
  );
}
