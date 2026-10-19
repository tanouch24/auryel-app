import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../notifications/notification_coordinator.dart';
import '../notifications/notification_service.dart';
import '../theme/auryel_theme.dart';
import '../web/web_platform.dart' as web_platform;
import '../web/web_push_logic.dart';
import '../web/web_push_prefs.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import '../widgets/premium_page_scaffold.dart';

/// Page « Reçois tes messages » (VERSION WEB uniquement).
///
/// - iPhone pas installé : Safari n'autorise les notifications qu'une fois
///   Auryel ajouté à l'écran d'accueil (iOS 16.4+) -> les 2 gestes.
/// - Android : « Installer » (invite du navigateur) ou consigne, et les
///   notifications peuvent déjà être activées.
/// - Installé / ordinateur : « Activer mes notifications » (la demande
///   d'autorisation suit TOUJOURS un tap, exigence de Safari).
/// Aucune offre, aucun prix : page purement pratique.
class WebPushScreen extends StatefulWidget {
  const WebPushScreen({super.key, this.envReader, this.installPrompter});

  /// Tests : état du navigateur simulé.
  final WebPushEnv Function()? envReader;

  /// Tests : invite d'installation simulée.
  final Future<String> Function()? installPrompter;

  @override
  State<WebPushScreen> createState() => _WebPushScreenState();
}

class _WebPushScreenState extends State<WebPushScreen> {
  late WebPushEnv _env;
  bool _busy = false;
  String? _message;

  WebPushEnv _read() => (widget.envReader ?? web_platform.readWebPushEnv)();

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
          'Ouvre le menu de Chrome (⋮) puis « Installer l’application » ou '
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
        NotificationPermissionStatus.provisional =>
          'C’est fait : ton guide pourra t’écrire ici.',
        NotificationPermissionStatus.denied => _deniedText,
        _ =>
          'Les notifications ne sont pas encore disponibles sur le web. '
              'Réessaie un peu plus tard.',
      };
    });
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
    return PremiumPageScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PremiumPageHeading(
              eyebrow: 'Auryel · Notifications',
              title: 'Reçois tes messages',
              subtitle:
                  'Ton guide t’écrit quand il a un mot pour toi, et ta '
                  'pensée du matin arrive d’elle-même.',
            ),
            const SizedBox(height: 16),
            const StarOrnament(),
            const SizedBox(height: 20),
            ...switch (step) {
              WebPushStep.installIos => [
                _IosInstallSteps(
                  otherBrowser: device == WebDeviceKind.iosOtherBrowser,
                  ios26: usesIos26SafariBar(_env.userAgent),
                ),
              ],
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
            if (step == WebPushStep.installIos ||
                step == WebPushStep.installAndroid ||
                step == WebPushStep.enable) ...[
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
}

class _IosInstallSteps extends StatelessWidget {
  const _IosInstallSteps({required this.otherBrowser, required this.ios26});

  final bool otherBrowser;

  /// Safari iOS 26+ : menu ··· / ≡ dans la barre d'adresse.
  final bool ios26;

  @override
  Widget build(BuildContext context) {
    final cards = ios26
        ? const <Widget>[
            _GestureCard(
              key: Key('web-push-ios26-step1'),
              number: 1,
              icon: PhosphorIconsRegular.dotsThree,
              title: 'Touche le bouton ··· ou ≡ à côté de l’adresse',
              detail: 'Dans la barre d’adresse, en bas de Safari.',
              mock: _Ios26BarMock(),
            ),
            SizedBox(height: 12),
            _GestureCard(
              number: 2,
              icon: PhosphorIconsRegular.export,
              title: 'Choisis « Partager »',
              detail: 'Le carré avec une flèche.',
              mock: _MenuRowMock(
                label: 'Partager',
                icon: PhosphorIconsRegular.export,
              ),
            ),
            SizedBox(height: 12),
            _GestureCard(
              number: 3,
              icon: PhosphorIconsRegular.plusSquare,
              title: 'Puis « Sur l’écran d’accueil »',
              detail:
                  'Fais défiler la liste si besoin (ou « Plus »), puis '
                  '« Ajouter ».',
              mock: _ShareSheetRowMock(),
            ),
          ]
        : const <Widget>[
            _GestureCard(
              number: 1,
              icon: PhosphorIconsRegular.export,
              title: 'Touche le bouton Partager',
              detail: 'Le carré avec une flèche, en bas de Safari.',
              mock: _SafariBarMock(),
            ),
            SizedBox(height: 12),
            _GestureCard(
              number: 2,
              icon: PhosphorIconsRegular.plusSquare,
              title: 'Choisis « Sur l’écran d’accueil »',
              detail: 'Fais défiler la liste si besoin, puis « Ajouter ».',
              mock: _ShareSheetRowMock(),
            ),
          ];
    return Column(
      key: const Key('web-push-ios-steps'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          ios26
              ? 'Sur iPhone, les messages arrivent une fois Auryel ajouté à '
                    'ton écran d’accueil. Trois gestes suffisent :'
              : 'Sur iPhone, les messages arrivent une fois Auryel ajouté à '
                    'ton écran d’accueil. Deux gestes suffisent :',
          style: AuryelText.body(
            fontSize: 14,
            height: 1.45,
            color: AuryelColors.textSecondary,
          ),
        ),
        if (otherBrowser) ...[
          const SizedBox(height: 8),
          Text(
            'Ouvre d’abord cette page dans Safari.',
            style: AuryelText.body(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AuryelColors.goldLight,
            ),
          ),
        ],
        const SizedBox(height: 16),
        ...cards,
        const SizedBox(height: 14),
        Text(
          'Ouvre ensuite Auryel depuis sa nouvelle icône : tu pourras '
          'activer tes notifications. Cette page reste ouverte tant que tu ne '
          'la fermes pas.',
          style: AuryelText.body(
            fontSize: 12.5,
            height: 1.4,
            color: AuryelColors.textMuted,
          ),
        ),
      ],
    );
  }
}

/// Barre de Safari iOS 26 : retour, pilule d'adresse (menu ≡ / ··· mis en
/// avant, rechargement), onglets.
class _Ios26BarMock extends StatelessWidget {
  const _Ios26BarMock();

  @override
  Widget build(BuildContext context) {
    Widget round(IconData i) => Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AuryelColors.surface,
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: PhosphorIcon(i, size: 17, color: AuryelColors.textMuted),
    );
    return Row(
      children: [
        round(PhosphorIconsRegular.caretLeft),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: AuryelColors.surface,
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: AuryelColors.glassBorder),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AuryelColors.goldLight,
                      width: 1.5,
                    ),
                    color: AuryelColors.gold.withValues(alpha: 0.16),
                  ),
                  child: const PhosphorIcon(
                    PhosphorIconsRegular.list,
                    size: 15,
                    color: AuryelColors.goldLight,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Auryel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: AuryelText.body(
                      fontSize: 12,
                      color: AuryelColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const PhosphorIcon(
                  PhosphorIconsRegular.arrowClockwise,
                  size: 15,
                  color: AuryelColors.textMuted,
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        round(PhosphorIconsRegular.squaresFour),
      ],
    );
  }
}

/// Ligne d'un menu de Safari.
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
        border: Border.all(color: AuryelColors.goldLight, width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AuryelText.body(
                fontSize: 14,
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

class _GestureCard extends StatelessWidget {
  const _GestureCard({
    super.key,
    required this.number,
    required this.icon,
    required this.title,
    required this.detail,
    required this.mock,
  });

  final int number;
  final IconData icon;
  final String title;
  final String detail;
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
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: AuryelColors.goldMetalGradient,
                ),
                child: Text(
                  '$number',
                  style: AuryelText.body(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AuryelColors.backgroundDeep,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: AuryelText.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AuryelColors.textCream,
                  ),
                ),
              ),
              PhosphorIcon(icon, size: 24, color: AuryelColors.goldLight),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: AuryelText.body(
              fontSize: 12.5,
              color: AuryelColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          mock,
        ],
      ),
    );
  }
}

/// Barre du bas de Safari, bouton Partager mis en avant.
class _SafariBarMock extends StatelessWidget {
  const _SafariBarMock();

  @override
  Widget build(BuildContext context) {
    Widget icon(IconData i, {bool lit = false}) => Container(
      padding: const EdgeInsets.all(6),
      decoration: lit
          ? BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AuryelColors.goldLight, width: 1.5),
              color: AuryelColors.gold.withValues(alpha: 0.16),
            )
          : null,
      child: PhosphorIcon(
        i,
        size: 20,
        color: lit ? AuryelColors.goldLight : AuryelColors.textMuted,
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuryelColors.glassBorder),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          icon(PhosphorIconsRegular.caretLeft),
          icon(PhosphorIconsRegular.caretRight),
          icon(PhosphorIconsRegular.export, lit: true),
          icon(PhosphorIconsRegular.bookOpen),
          icon(PhosphorIconsRegular.copy),
        ],
      ),
    );
  }
}

/// Ligne « Sur l'écran d'accueil » de la feuille de partage.
class _ShareSheetRowMock extends StatelessWidget {
  const _ShareSheetRowMock();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AuryelColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuryelColors.goldLight, width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Sur l’écran d’accueil',
              style: AuryelText.body(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          const PhosphorIcon(
            PhosphorIconsRegular.plusSquare,
            size: 22,
            color: AuryelColors.goldLight,
          ),
        ],
      ),
    );
  }
}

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
        Text(
          'Installe Auryel sur ton téléphone : il s’ouvre comme une appli, '
          'depuis ton écran d’accueil.',
          style: AuryelText.body(
            fontSize: 14,
            height: 1.45,
            color: AuryelColors.textSecondary,
          ),
        ),
        const SizedBox(height: 14),
        if (canPrompt)
          AuryelGoldButton(label: 'Installer', onTap: onInstall)
        else
          const _InfoCard(
            icon: PhosphorIconsRegular.dotsThreeVertical,
            text:
                'Ouvre le menu de Chrome (⋮) puis « Installer l’application » '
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
          intro ??
              'Un tap suffit. Tu pourras les couper à tout moment dans les '
                  'réglages.',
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

/// Ouvre la page.
Future<void> openWebPushScreen(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const WebPushScreen()));
