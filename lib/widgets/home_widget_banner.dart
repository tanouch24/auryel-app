import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/thought_widget_sync.dart';
import '../theme/auryel_theme.dart';
import 'widget_install_prompt.dart';

/// Bandeau d'accueil « Ajouter le widget » (11/10/2026) : un bouton doré
/// clair qui pose le widget en un appui. Disparaît dès que le widget est
/// installé, ou si la personne le ferme. Android uniquement.
class HomeWidgetBanner extends StatefulWidget {
  const HomeWidgetBanner({
    super.key,
    this.guideName,
    this.forceVisible = false,
  });

  final String? guideName;

  /// Tests : affiche sans interroger la plateforme.
  final bool forceVisible;

  @override
  State<HomeWidgetBanner> createState() => _HomeWidgetBannerState();
}

class _HomeWidgetBannerState extends State<HomeWidgetBanner>
    with WidgetsBindingObserver {
  static const _dismissKey = 'home_widget_banner_dismissed';
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _visible = widget.forceVisible;
    if (!widget.forceVisible) _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Retour sur l'app après avoir posé le widget : le bandeau s'efface.
    if (state == AppLifecycleState.resumed && !widget.forceVisible) _check();
  }

  Future<void> _check() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_dismissKey) ?? false) {
        if (mounted && _visible) setState(() => _visible = false);
        return;
      }
      final installed = await HomeWidget.getInstalledWidgets();
      final has = installed.any(
        (w) => (w.androidClassName ?? '').contains('ThoughtWidgetProvider'),
      );
      if (mounted) setState(() => _visible = !has);
    } catch (_) {
      if (mounted) setState(() => _visible = false);
    }
  }

  Future<void> _add() async {
    var canPin = false;
    try {
      canPin = await HomeWidget.isRequestPinWidgetSupported() ?? false;
    } catch (_) {}
    if (!mounted) return;
    if (!canPin) {
      await WidgetInstallPrompt.show(context, guideName: widget.guideName);
      return;
    }
    try {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: ThoughtWidgetSync.qualifiedAndroidName,
      );
    } catch (_) {}
  }

  Future<void> _dismiss() async {
    setState(() => _visible = false);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_dismissKey, true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Container(
      key: const Key('home-widget-banner'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: AuryelColors.glassSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuryelColors.hairlineGold),
      ),
      child: Row(
        children: [
          const PhosphorIcon(
            PhosphorIconsLight.deviceMobile,
            size: 24,
            color: AuryelColors.goldLight,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Ta pensée du jour sur ton écran d’accueil',
              style: AuryelText.body(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AuryelColors.textCream,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Bouton doré bien visible : un appui pose le widget.
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('home-widget-add'),
              borderRadius: BorderRadius.circular(20),
              onTap: _add,
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  gradient: AuryelColors.goldMetalGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Ajouter',
                  style: AuryelText.button().copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('home-widget-dismiss'),
            tooltip: 'Fermer',
            visualDensity: VisualDensity.compact,
            onPressed: _dismiss,
            icon: const Icon(
              Icons.close,
              size: 18,
              color: AuryelColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
