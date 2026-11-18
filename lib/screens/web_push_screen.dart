import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../notifications/notification_coordinator.dart';
import '../notifications/notification_service.dart';
import '../theme/auryel_theme.dart';
import '../web/wa_arrival.dart';
import '../web/wa_code.dart';
import '../web/web_platform.dart' as web_platform;
import '../web/web_push_logic.dart';
import '../web/web_push_prefs.dart';
import '../widgets/advisors_carousel.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_page_scaffold.dart';
import '../config/app_mode.dart';

/// Page « Reçois tes messages » (VERSION WEB uniquement), refaite le
/// 19/10/2026 pour être limpide :
///
/// - en haut, ce qu'on gagne et POURQUOI ajouter Auryel à l'écran d'accueil ;
/// - iPhone pas installé : d'abord sortir d'un navigateur intégré (WhatsApp,
///   Instagram…) avec « Ouvrir dans Safari » (`x-safari-https://…`, iOS 17+),
///   puis les gestes de Safari ou de Chrome, une action par étape, avec un
///   dessin de l'endroit exact à toucher ;
/// - Android : « Installer » (invite du navigateur) ou consigne ;
/// - installé / ordinateur : « Activer mes notifications » (la demande
///   d'autorisation suit TOUJOURS un tap, exigence de Safari).
/// Aucune offre payante, aucun prix : page purement pratique.
class WebPushScreen extends StatefulWidget {
  const WebPushScreen({
    super.key,
    this.envReader,
    this.installPrompter,
    this.urlOpener,
    this.visibilityReader,
    this.waCodeReader,
    this.guideNameReader,
    this.safariFallbackDelay = const Duration(milliseconds: 1500),
  });

  /// Tests : état du navigateur simulé.
  final WebPushEnv Function()? envReader;

  /// Tests : invite d'installation simulée.
  final Future<String> Function()? installPrompter;

  /// Tests : ouverture d'une adresse (`x-safari-https://…`).
  final void Function(String url)? urlOpener;

  /// Tests : la page est-elle encore visible ?
  final bool Function()? visibilityReader;

  /// Tests : code d'arrivée `?wa=` à garder dans le lien.
  final String? Function()? waCodeReader;

  /// Tests : prénom du guide de l'invitation WhatsApp.
  final String? Function()? guideNameReader;

  /// Attente avant d'afficher les gestes manuels si Safari ne s'est pas
  /// ouvert.
  final Duration safariFallbackDelay;

  @override
  State<WebPushScreen> createState() => _WebPushScreenState();
}

/// Guide de l'invitation WhatsApp (s'il y en a une).
String? _inviteGuideName() {
  final inv = WaArrival.invite.value;
  if (inv == null) return null;
  return advisorByGuideKey(inv.guideKey)?.name ?? inv.guideName;
}

class _WebPushScreenState extends State<WebPushScreen> {
  late WebPushEnv _env;
  bool _busy = false;
  String? _message;

  /// « Ouvrir dans Safari » touché mais la page est restée : gestes manuels.
  bool _safariFallback = false;
  bool _linkCopied = false;

  WebPushEnv _read() => (widget.envReader ?? web_platform.readWebPushEnv)();

  String? get _waCode =>
      (widget.waCodeReader ?? () => WaCodeStore.current).call();

  @override
  void initState() {
    super.initState();
    _env = _read();
  }

  Future<void> _install() async {
    final outcome =
        await (widget.installPrompter ?? web_platform.promptWebInstall)();
    if (!mounted) return;
    setState(() {
      _env = _read();
      _message = switch (outcome) {
        'accepted' =>
          'Auryel est installé. Ouvre-le depuis ton écran d’accueil.',
        'dismissed' => null,
        _ =>
          'Ouvre le menu de Chrome (les 3 points) puis « Installer l’application » ou '
              '« Ajouter à l’écran d’accueil ».',
      };
    });
  }

  Future<void> _enable() async {
    final scope = NotificationScope.maybeOf(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    var status = NotificationPermissionStatus.unavailable;
    try {
      status =
          await scope?.service.requestPermission() ??
          NotificationPermissionStatus.unavailable;
      if (status == NotificationPermissionStatus.authorized ||
          status == NotificationPermissionStatus.provisional) {
        // Jeton -> POST /api/app/push/register (platform « web »).
        await scope?.coordinator?.onSignedIn();
      }
    } catch (_) {
      status = NotificationPermissionStatus.unavailable;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _env = _read();
      _message = switch (status) {
        NotificationPermissionStatus.authorized ||
        NotificationPermissionStatus.provisional => coachText(
          'C’est fait : ton guide pourra t’écrire ici.',
        ),
        NotificationPermissionStatus.denied => _deniedText,
        _ =>
          'Les notifications ne sont pas encore disponibles sur le web. '
              'Réessaie un peu plus tard.',
      };
    });
  }

  /// Bouton « Ouvrir dans Safari » : `x-safari-https://…` (iOS 17+). Si la
  /// page est toujours là après le délai, on montre les gestes manuels.
  Future<void> _openInSafari() async {
    final url = safariOpenUrl(
      path: web_platform.webCurrentPath(),
      waCode: _waCode,
    );
    (widget.urlOpener ?? web_platform.openWebUrl)(url);
    await Future<void>.delayed(widget.safariFallbackDelay);
    if (!mounted) return;
    final visible = (widget.visibilityReader ?? web_platform.webPageVisible)();
    if (visible) setState(() => _safariFallback = true);
  }

  Future<void> _copyLink() async {
    final link = webShareLink(
      path: web_platform.webCurrentPath(),
      waCode: _waCode,
    ).toString();
    try {
      await Clipboard.setData(ClipboardData(text: link));
    } catch (_) {}
    if (!mounted) return;
    setState(() => _linkCopied = true);
  }

  /// « Plus tard » : la carte de l'accueil se met en pause (3 jours) et la
  /// page se ferme.
  Future<void> _later() async {
    await const WebPushPrefs().dismiss(DateTime.now());
    if (!mounted) return;
    await Navigator.of(context).maybePop();
  }

  static const String _deniedText =
      'Les notifications sont bloquées. Autorise-les pour Auryel dans les '
      'réglages de ton navigateur ou de ton téléphone, puis reviens ici.';

  @override
  Widget build(BuildContext context) {
    final step = webPushStep(_env);
    final device = detectWebDevice(
      _env.userAgent,
      maxTouchPoints: _env.maxTouchPoints,
    );
    final todo =
        step == WebPushStep.installIos ||
        step == WebPushStep.installAndroid ||
        step == WebPushStep.enable;
    return PremiumPageScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PremiumPageHeading(
              eyebrow: 'Auryel',
              title: step == WebPushStep.installIos
                  ? 'Ajoute Auryel à ton écran d’accueil'
                  : 'Reçois tes messages',
            ),
            const SizedBox(height: 16),
            if (todo) ...[
              _Benefits(
                guideName: (widget.guideNameReader ?? _inviteGuideName)(),
              ),
              const SizedBox(height: 22),
            ],
            ...switch (step) {
              WebPushStep.installIos => _iosFlow(device),
              WebPushStep.installAndroid => [
                _AndroidInstall(
                  canPrompt: _env.canPromptInstall,
                  onInstall: _install,
                ),
                if (_env.pushSupported) ...[
                  const SizedBox(height: 18),
                  _EnableBlock(
                    busy: _busy,
                    onEnable: _enable,
                    intro: 'Tu peux aussi les activer tout de suite ici.',
                  ),
                ],
              ],
              WebPushStep.enable => [
                _EnableBlock(busy: _busy, onEnable: _enable),
              ],
              WebPushStep.enabled => [
                const _InfoCard(
                  key: Key('web-push-enabled'),
                  icon: PhosphorIconsRegular.checkCircle,
                  text: 'Tes notifications sont activées.',
                ),
              ],
              WebPushStep.denied => [
                const _InfoCard(
                  key: Key('web-push-denied'),
                  icon: PhosphorIconsRegular.bellSlash,
                  text: _deniedText,
                ),
              ],
              WebPushStep.unsupported => [
                const _InfoCard(
                  key: Key('web-push-unsupported'),
                  icon: PhosphorIconsRegular.info,
                  text:
                      'Ce navigateur ne reçoit pas les notifications. Sur '
                      'iPhone, il faut iOS 16.4 ou plus récent.',
                ),
              ],
            },
            if (todo) ...[
              const SizedBox(height: 12),
              Center(
                child: TextButton(
                  key: const Key('web-push-later'),
                  onPressed: _later,
                  child: Text(
                    'Plus tard',
                    style: AuryelText.body(
                      fontSize: 13,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(
                _message!,
                key: const Key('web-push-message'),
                textAlign: TextAlign.center,
                style: AuryelText.body(
                  fontSize: 13.5,
                  height: 1.4,
                  color: AuryelColors.goldLight,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// iPhone pas encore installé.
  List<Widget> _iosFlow(WebDeviceKind device) {
    final copy = _CopyLinkButton(copied: _linkCopied, onCopy: _copyLink);
    final openSafari = AuryelGoldButton(
      key: const Key('web-push-open-safari'),
      label: 'Ouvrir dans Safari',
      onTap: _openInSafari,
    );
    switch (device) {
      case WebDeviceKind.iosChrome:
        return const [
          _StepTitle(
            'Touche le carré avec la flèche, à droite de l’adresse, puis '
            '« Sur l’écran d’accueil ».',
          ),
          SizedBox(height: 12),
          _ChromeSteps(),
          SizedBox(height: 14),
          _AfterInstallNote(),
        ];
      case WebDeviceKind.iosInAppBrowser:
      case WebDeviceKind.iosOtherBrowser:
        final inApp = device == WebDeviceKind.iosInAppBrowser;
        return [
          _StepCard(
            key: const Key('web-push-leave-browser'),
            number: 1,
            title: 'Ouvre cette page dans Safari',
            detail: inApp
                ? 'Ici, l’ajout à l’écran d’accueil est impossible.'
                : 'Seul Safari peut ajouter Auryel ici.',
            mock: openSafari,
          ),
          if (_safariFallback || !inApp) ...[
            const SizedBox(height: 12),
            _StepCard(
              key: const Key('web-push-safari-fallback'),
              number: 2,
              title: inApp
                  ? 'Sinon, touche ••• ou le menu'
                  : 'Sinon, copie le lien',
              detail: inApp
                  ? 'Puis « Ouvrir dans le navigateur ».'
                  : 'Puis colle-le dans Safari.',
              mock: copy,
            ),
          ],
          const SizedBox(height: 14),
          const _Note('Ensuite, suis les gestes dans Safari.'),
        ];
      case WebDeviceKind.iosSafari:
      case WebDeviceKind.android:
      case WebDeviceKind.desktop:
        final ios26 = usesIos26SafariBar(_env.userAgent);
        return [
          // Étape 0 : le navigateur intégré de WhatsApp a la même signature
          // que Safari -> toujours proposée, bien visible.
          _Step0Card(
            fallback: _safariFallback,
            openSafari: openSafari,
            copy: copy,
          ),
          const SizedBox(height: 22),
          const _StepTitle('Déjà dans Safari\u00A0? Suis ces gestes\u00A0:'),
          const SizedBox(height: 12),
          if (ios26) const _Safari26Steps() else const _SafariSteps(),
          const SizedBox(height: 14),
          const _AfterInstallNote(),
        ];
    }
  }
}

// ---------------------------------------------------------------------------
// Ce qu'on gagne / pourquoi
// ---------------------------------------------------------------------------

class _Benefits extends StatelessWidget {
  const _Benefits({this.guideName});

  final String? guideName;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String title, String detail) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AuryelColors.gold.withValues(alpha: 0.14),
              border: Border.all(color: AuryelColors.hairlineGold),
            ),
            child: PhosphorIcon(icon, size: 22, color: AuryelColors.goldLight),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AuryelText.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.textCream,
                  ),
                ),
                Text(
                  detail,
                  style: AuryelText.body(
                    fontSize: 12.5,
                    color: AuryelColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final name = guideName?.trim() ?? '';
    return Column(
      key: const Key('web-push-benefits'),
      children: [
        row(
          PhosphorIconsRegular.gift,
          name.isEmpty
              ? coachText('3 réponses offertes de ton guide')
              : '3 réponses offertes de $name',
          'Pour commencer à parler tout de suite.',
        ),
        row(
          PhosphorIconsRegular.star,
          'Une lecture offerte chaque jour',
          'Tarot, rêves, compatibilité…',
        ),
        row(
          PhosphorIconsRegular.bellRinging,
          'Ta pensée du matin',
          coachText('Et les petits mots de ton guide.'),
        ),
        row(
          PhosphorIconsRegular.deviceMobile,
          'Auryel s’ouvre d’un geste',
          'Comme une vraie appli, en plein écran.',
        ),
        row(
          PhosphorIconsRegular.lockKey,
          'Ta session reste ouverte',
          'Plus besoin de te reconnecter.',
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Étapes iPhone
// ---------------------------------------------------------------------------

/// Étape 0 : sortir du navigateur intégré (WhatsApp…).
class _Step0Card extends StatelessWidget {
  const _Step0Card({
    required this.fallback,
    required this.openSafari,
    required this.copy,
  });

  final bool fallback;
  final Widget openSafari;
  final Widget copy;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('web-push-step0'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.goldLight, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tu vois « Terminé » en haut à gauche\u00A0?',
            style: AuryelText.body(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tu es dans WhatsApp. Passe d’abord par Safari.',
            style: AuryelText.body(fontSize: 13, color: AuryelColors.textMuted),
          ),
          const SizedBox(height: 12),
          const _InAppBarMock(),
          const SizedBox(height: 14),
          openSafari,
          if (fallback) ...[
            const SizedBox(height: 16),
            Column(
              key: const Key('web-push-safari-fallback'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Rien ne s’ouvre\u00A0? Touche ••• en haut à droite.',
                  style: AuryelText.body(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(height: 8),
                const _MenuRowMock(
                  label: 'Ouvrir dans Safari',
                  icon: PhosphorIconsRegular.compass,
                ),
                const SizedBox(height: 12),
                copy,
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Safari iOS 26 : ⋯ en bas, Partager, Sur l'écran d'accueil, Ajouter.
class _Safari26Steps extends StatelessWidget {
  const _Safari26Steps();

  @override
  Widget build(BuildContext context) {
    return const Column(
      key: Key('web-push-ios-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepCard(
          key: Key('web-push-ios26-step1'),
          number: 1,
          title: 'Touche ••• en bas à droite',
          mock: _Safari26BarMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 2,
          title: 'Choisis « Partager »',
          mock: _MenuRowMock(
            label: 'Partager',
            icon: PhosphorIconsRegular.export,
          ),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 3,
          title: 'Puis « Sur l’écran d’accueil »',
          detail: 'Fais glisser la liste vers le haut.',
          mock: _ShareSheetRowMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 4,
          title: 'Touche « Ajouter »',
          mock: _AddSheetMock(),
        ),
      ],
    );
  }
}

/// Safari avant iOS 26 : Partager en bas, Sur l'écran d'accueil, Ajouter.
class _SafariSteps extends StatelessWidget {
  const _SafariSteps();

  @override
  Widget build(BuildContext context) {
    return const Column(
      key: Key('web-push-ios-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepCard(
          number: 1,
          title: 'Touche le bouton Partager',
          mock: _SafariBarMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 2,
          title: 'Choisis « Sur l’écran d’accueil »',
          detail: 'Fais glisser la liste vers le haut.',
          mock: _ShareSheetRowMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 3,
          title: 'Touche « Ajouter »',
          mock: _AddSheetMock(),
        ),
      ],
    );
  }
}

/// Chrome sur iPhone : Partager dans la barre d'adresse (en haut).
class _ChromeSteps extends StatelessWidget {
  const _ChromeSteps();

  @override
  Widget build(BuildContext context) {
    return const Column(
      key: Key('web-push-chrome-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StepCard(
          number: 1,
          title: 'Touche le carré avec la flèche',
          detail: 'À droite de l’adresse, en haut.',
          mock: _ChromeBarMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 2,
          title: 'Puis « Sur l’écran d’accueil »',
          detail: 'Fais glisser la liste vers le haut.',
          mock: _ShareSheetRowMock(),
        ),
        SizedBox(height: 12),
        _StepCard(
          number: 3,
          title: 'Touche « Ajouter »',
          mock: _AddSheetMock(),
        ),
      ],
    );
  }
}

class _AfterInstallNote extends StatelessWidget {
  const _AfterInstallNote();

  @override
  Widget build(BuildContext context) =>
      const _Note('Puis ouvre Auryel depuis sa nouvelle icône.');
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    style: AuryelText.body(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: AuryelColors.textSecondary,
    ),
  );
}

class _StepTitle extends StatelessWidget {
  const _StepTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: AuryelText.body(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: AuryelColors.goldLight,
    ),
  );
}

/// Une étape = un gros chiffre, une action courte, le dessin de l'endroit.
class _StepCard extends StatelessWidget {
  const _StepCard({
    super.key,
    required this.number,
    required this.title,
    required this.mock,
    this.detail,
  });

  final int number;
  final String title;
  final String? detail;
  final Widget mock;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AuryelColors.goldMetalGradient,
                ),
                child: Text(
                  '$number',
                  style: AuryelText.body(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AuryelColors.backgroundDeep,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AuryelText.body(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AuryelColors.textCream,
                      ),
                    ),
                    if (detail != null)
                      Text(
                        detail!,
                        style: AuryelText.body(
                          fontSize: 12.5,
                          color: AuryelColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          mock,
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dessins
// ---------------------------------------------------------------------------

/// Bouton mis en évidence : halo doré + flèche qui pointe dessus.
class _Halo extends StatelessWidget {
  const _Halo({required this.child, this.arrowFromBelow = false});

  final Widget child;

  /// Flèche sous le bouton (pointant vers le haut) — sinon au-dessus.
  final bool arrowFromBelow;

  @override
  Widget build(BuildContext context) {
    final ring = Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AuryelColors.gold.withValues(alpha: 0.22),
        border: Border.all(color: AuryelColors.goldLight, width: 2),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.gold.withValues(alpha: 0.55),
            blurRadius: 14,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
    final arrow = PhosphorIcon(
      arrowFromBelow
          ? PhosphorIconsFill.arrowFatUp
          : PhosphorIconsFill.arrowFatDown,
      size: 18,
      color: AuryelColors.goldLight,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: arrowFromBelow
          ? [ring, const SizedBox(height: 2), arrow]
          : [arrow, const SizedBox(height: 2), ring],
    );
  }
}

/// Repère « En haut / En bas de l'écran ».
class _WhereChip extends StatelessWidget {
  const _WhereChip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: AuryelColors.gold.withValues(alpha: 0.12),
      ),
      child: Text(
        text,
        style: AuryelText.body(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AuryelColors.goldLight,
        ),
      ),
    ),
  );
}

Widget _plainIcon(IconData i) => Padding(
  padding: const EdgeInsets.all(6),
  child: PhosphorIcon(i, size: 20, color: AuryelColors.textMuted),
);

Widget _bar({required List<Widget> children}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
  decoration: BoxDecoration(
    color: AuryelColors.surface,
    borderRadius: BorderRadius.circular(14),
    border: Border.all(color: AuryelColors.glassBorder),
  ),
  child: Row(children: children),
);

Widget _pill(String text) => Container(
  height: 34,
  alignment: Alignment.center,
  padding: const EdgeInsets.symmetric(horizontal: 10),
  decoration: BoxDecoration(
    color: AuryelColors.backgroundDeep,
    borderRadius: BorderRadius.circular(17),
    border: Border.all(color: AuryelColors.glassBorder),
  ),
  child: Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: AuryelText.body(fontSize: 12, color: AuryelColors.textSecondary),
  ),
);

/// Haut du navigateur intégré de WhatsApp : « Terminé », titre, ⋯.
class _InAppBarMock extends StatelessWidget {
  const _InAppBarMock();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('web-push-inapp-bar'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WhereChip('En haut de l’écran'),
        _bar(
          children: [
            Text(
              'Terminé',
              style: AuryelText.body(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    'WhatsApp',
                    style: AuryelText.body(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AuryelColors.textCream,
                    ),
                  ),
                  Text(
                    'Auryel',
                    style: AuryelText.body(
                      fontSize: 11,
                      color: AuryelColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const _Halo(
              arrowFromBelow: true,
              child: PhosphorIcon(
                PhosphorIconsBold.dotsThree,
                size: 20,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Bas de Safari iOS 26 : retour, pilule d'adresse, ⋯ (mis en avant).
class _Safari26BarMock extends StatelessWidget {
  const _Safari26BarMock();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WhereChip('En bas de l’écran'),
        _bar(
          children: [
            _plainIcon(PhosphorIconsRegular.caretLeft),
            const SizedBox(width: 6),
            Expanded(child: _pill('Auryel')),
            const SizedBox(width: 8),
            const _Halo(
              child: PhosphorIcon(
                PhosphorIconsBold.dotsThree,
                size: 20,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Bas de Safari (avant iOS 26), bouton Partager mis en avant.
class _SafariBarMock extends StatelessWidget {
  const _SafariBarMock();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WhereChip('En bas de l’écran'),
        _bar(
          children: [
            _plainIcon(PhosphorIconsRegular.caretLeft),
            const Spacer(),
            _plainIcon(PhosphorIconsRegular.caretRight),
            const Spacer(),
            const _Halo(
              child: PhosphorIcon(
                PhosphorIconsRegular.export,
                size: 20,
                color: AuryelColors.goldLight,
              ),
            ),
            const Spacer(),
            _plainIcon(PhosphorIconsRegular.bookOpen),
            const Spacer(),
            _plainIcon(PhosphorIconsRegular.copy),
          ],
        ),
      ],
    );
  }
}

/// Haut de Chrome sur iPhone : adresse, Partager (mis en avant).
class _ChromeBarMock extends StatelessWidget {
  const _ChromeBarMock();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WhereChip('En haut de l’écran'),
        _bar(
          children: [
            Expanded(child: _pill('Auryel')),
            const SizedBox(width: 8),
            const _Halo(
              arrowFromBelow: true,
              child: PhosphorIcon(
                PhosphorIconsRegular.export,
                size: 20,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Ligne d'un menu, mise en avant.
class _MenuRowMock extends StatelessWidget {
  const _MenuRowMock({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuryelColors.goldLight, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: AuryelColors.gold.withValues(alpha: 0.3),
            blurRadius: 12,
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AuryelText.body(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          PhosphorIcon(icon, size: 22, color: AuryelColors.goldLight),
        ],
      ),
    );
  }
}

/// Ligne « Sur l'écran d'accueil » de la feuille de partage.
class _ShareSheetRowMock extends StatelessWidget {
  const _ShareSheetRowMock();

  @override
  Widget build(BuildContext context) => const _MenuRowMock(
    label: 'Sur l’écran d’accueil',
    icon: PhosphorIconsRegular.plusSquare,
  );
}

/// Fenêtre d'ajout : « Annuler » … « Ajouter » (mis en avant), interrupteur
/// « Ouvrir en tant qu'app web » activé.
class _AddSheetMock extends StatelessWidget {
  const _AddSheetMock();

  @override
  Widget build(BuildContext context) {
    final small = AuryelText.body(fontSize: 13, color: AuryelColors.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _bar(
          children: [
            Text('Annuler', style: small),
            const Spacer(),
            Text(
              'Auryel',
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AuryelColors.textCream,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AuryelColors.goldLight, width: 2),
                color: AuryelColors.gold.withValues(alpha: 0.22),
                boxShadow: [
                  BoxShadow(
                    color: AuryelColors.gold.withValues(alpha: 0.5),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: Text(
                'Ajouter',
                style: AuryelText.body(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AuryelColors.goldLight,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Garde « Ouvrir en tant qu’app web » activé.',
                style: small,
              ),
            ),
            const PhosphorIcon(
              PhosphorIconsFill.toggleRight,
              size: 28,
              color: AuryelColors.goldLight,
            ),
          ],
        ),
      ],
    );
  }
}

class _CopyLinkButton extends StatelessWidget {
  const _CopyLinkButton({required this.copied, required this.onCopy});

  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          key: const Key('web-push-copy-link'),
          onPressed: onCopy,
          icon: const PhosphorIcon(
            PhosphorIconsRegular.copy,
            size: 18,
            color: AuryelColors.goldLight,
          ),
          label: Text(
            'Copier le lien',
            style: AuryelText.body(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: AuryelColors.goldLight),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        if (copied) ...[
          const SizedBox(height: 6),
          Text(
            'Lien copié. Colle-le dans Safari.',
            key: const Key('web-push-link-copied'),
            textAlign: TextAlign.center,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Android / notifications
// ---------------------------------------------------------------------------

class _AndroidInstall extends StatelessWidget {
  const _AndroidInstall({required this.canPrompt, required this.onInstall});

  final bool canPrompt;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('web-push-android-install'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canPrompt)
          AuryelGoldButton(label: 'Installer', onTap: onInstall)
        else
          const _InfoCard(
            icon: PhosphorIconsRegular.dotsThreeVertical,
            text:
                'Ouvre le menu de Chrome (les 3 points) puis « Installer l’application » '
                'ou « Ajouter à l’écran d’accueil ».',
          ),
      ],
    );
  }
}

class _EnableBlock extends StatelessWidget {
  const _EnableBlock({required this.busy, required this.onEnable, this.intro});

  final bool busy;
  final VoidCallback onEnable;
  final String? intro;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('web-push-enable'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          intro ?? 'Un tap suffit. Tu pourras les couper à tout moment.',
          style: AuryelText.body(
            fontSize: 14,
            height: 1.45,
            color: AuryelColors.textSecondary,
          ),
        ),
        const SizedBox(height: 14),
        AuryelGoldButton(
          label: 'Activer mes notifications',
          enabled: !busy,
          onTap: onEnable,
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PhosphorIcon(icon, size: 22, color: AuryelColors.goldLight),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: AuryelText.body(
                fontSize: 13.5,
                height: 1.45,
                color: AuryelColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ouvre la page « Reçois tes messages ».
Future<void> openWebPushScreen(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const WebPushScreen()));
