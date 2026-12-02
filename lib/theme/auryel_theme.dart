import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

/// Tokens de design Auryel — couleurs, dégradés, typographies.
/// Tout écran doit consommer ces tokens plutôt que des valeurs en dur.
class AuryelColors {
  AuryelColors._();

  // Fond
  static const Color backgroundDeep = Color(0xFF120E17);
  static const Color backgroundMid = Color(0xFF171120);
  static const Color backgroundLow = Color(0xFF100C16);

  // Surfaces
  static const Color surface = Color(0xFF1C1626);
  static const Color surfaceLight = Color(0xFF241C30);

  // Or
  static const Color gold = Color(0xFFC6A24E);
  static const Color goldLight = Color(0xFFE4CE88);
  static const Color goldDark = Color(0xFFA9863A);

  // Texte
  static const Color textCream = Color(0xFFF0E9DA);
  static const Color textSecondary = Color(0xFFECE4D4);
  // 11/11/2026 (lisibilité, audit DeepSeek) : gris secondaire éclairci
  // (avant 0xFF9A8FA6) pour un meilleur contraste sur le fond nuit.
  static const Color textMuted = Color(0xFFB7ADC2);

  // Liseré
  static const Color warmBorder = Color(0xFF3A2E20);

  // Direction « premium » (halo, liserés fins, surfaces translucides)
  /// Halo violet derrière le portrait du guide (à utiliser en dégradé radial).
  static const Color haloViolet = Color(0xFF3B2A7A);

  /// Liseré or fin (arche, séparateurs, carte active).
  static const Color hairlineGold = Color(0x59C6A24E); // gold @ 35 %

  /// Surface translucide des cartes posées sur le fond.
  static const Color glassSurface = Color(0x0AFFFFFF); // blanc @ 4 %

  /// Bord des cartes inactives.
  static const Color glassBorder = Color(0x14FFFFFF); // blanc @ 8 %

  /// Point « répond tout de suite » d'un guide (vert sauge, discret).
  static const Color available = Color(0xFF7FC79A);

  /// Bouton or « métal » : dégradé vertical clair → or.
  static const LinearGradient goldMetalGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF1D998), Color(0xFFD4AE5E), Color(0xFFBF9645)],
    stops: [0, 0.55, 1],
  );

  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE7D08A), Color(0xFFC6A24E), Color(0xFFA9863A)],
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [backgroundDeep, backgroundMid, backgroundLow],
  );
}

/// Typographie Auryel — **Inter** pour toute l'interface (corps, UI,
/// navigation, boutons, dialogues) + **Cormorant Garamond** pour l'AFFICHAGE
/// uniquement (nom du guide, citations, grande heure du réveil) via
/// [guideName], [quote] et [displaySerif]. Décision du 08/10/2026.
///
/// Les fichiers de police sont EMBARQUÉS dans l'app (`fonts/Inter/*.ttf`,
/// déclarés dans `pubspec.yaml`) sous licence SIL Open Font License 1.1 —
/// aucun chargement réseau au runtime, aucune dépendance à `google_fonts`.
///
/// Graisses disponibles : 400 (Regular) · 500 (Medium) · 600 (SemiBold) ·
/// 700 (Bold). Toute autre valeur est arrondie par le moteur à la plus proche.
class AuryelText {
  AuryelText._();

  /// Nom de famille EXACT déclaré dans `pubspec.yaml`.
  static const String fontFamily = 'Inter';

  /// Repli système si la police embarquée venait à manquer (ne devrait jamais
  /// arriver — elle est dans le bundle) : jamais du réseau.
  static const List<String> fontFamilyFallback = <String>[
    'Roboto', // Android
    'SF Pro Text', // iOS
    'Segoe UI', // desktop
    'sans-serif',
  ];

  /// Lisibilité (11/11/2026, audit DeepSeek) : les petits textes gagnent en
  /// taille sans toucher aux titres ni aux pastilles minuscules (< 9) :
  /// < 12 -> 12,5 ; 12 à 14 -> +1.
  static double lisible(double fontSize) {
    if (fontSize < 9) return fontSize;
    if (fontSize < 12) return 12.5;
    if (fontSize < 14) return fontSize + 1;
    return fontSize;
  }

  static TextStyle _inter({
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    FontStyle fontStyle = FontStyle.normal,
    double? letterSpacing,
    double? height,
    // CORRECTIF UX FINAL — garantie EXPLICITE, au niveau du style partagé :
    // aucun texte Auryel n'est souligné par défaut (le rendu était déjà
    // identique avec `decoration` implicitement `null`, mais l'expliciter ici
    // élimine toute ambiguïté et toute régression future, app entière).
    TextDecoration decoration = TextDecoration.none,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      fontSize: lisible(fontSize),
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      decoration: decoration,
    );
  }

  // ---------------------------------------------------------------------------
  // API historique — conservée pour ne pas toucher tous les call sites.
  // `display` ET `body` rendent désormais la MÊME famille (Inter) : la seule
  // différence est le défaut de taille/graisse.
  // ---------------------------------------------------------------------------

  /// Titres / éléments d'affichage. (Anciennement un serif — désormais Inter.)
  static TextStyle display({
    double fontSize = 28,
    FontWeight fontWeight = FontWeight.w600,
    FontStyle fontStyle = FontStyle.normal,
    Color color = AuryelColors.textCream,
    double? letterSpacing,
    double? height,
  }) {
    return _inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Corps de texte / UI.
  static TextStyle body({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w400,
    Color color = AuryelColors.textSecondary,
    double? letterSpacing,
    double? height,
  }) {
    return _inter(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  // ---------------------------------------------------------------------------
  // Échelle SÉMANTIQUE Auryel — à privilégier pour tout nouveau code. Une seule
  // hiérarchie, cohérente d'un écran à l'autre. (cf. UX-B §3)
  // ---------------------------------------------------------------------------

  /// Grand titre d'écran — 28 / 700.
  static TextStyle screenTitle({Color color = AuryelColors.textCream}) =>
      _inter(
        fontSize: 28,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.15,
      );

  /// Titre de section — 21 / 600.
  static TextStyle sectionTitle({Color color = AuryelColors.textCream}) =>
      _inter(
        fontSize: 21,
        fontWeight: FontWeight.w600,
        color: color,
        height: 1.2,
      );

  /// Titre de carte / bloc — 17 / 600.
  static TextStyle cardTitle({Color color = AuryelColors.textCream}) => _inter(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    color: color,
    height: 1.25,
  );

  /// Texte principal — 15.5 / 400.
  static TextStyle bodyText({Color color = AuryelColors.textSecondary}) =>
      _inter(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.5,
      );

  /// Texte secondaire — 15 / 400 (13.5 avant le 11/11/2026, lisibilité).
  static TextStyle bodySecondary({Color color = AuryelColors.textMuted}) =>
      _inter(
        fontSize: 15,
        fontWeight: FontWeight.w400,
        color: color,
        height: 1.45,
      );

  /// Libellé de bouton — 15.5 / 600.
  static TextStyle button({Color color = AuryelColors.backgroundDeep}) =>
      _inter(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        color: color,
        letterSpacing: 0.2,
      );

  /// Libellé de navigation basse — 11.5 / 600.
  static TextStyle navLabel({required Color color, bool active = false}) =>
      _inter(
        fontSize: 11.5,
        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
        color: color,
        letterSpacing: 0.2,
      );

  // ---------------------------------------------------------------------------
  // Serif d'AFFICHAGE — Cormorant Garamond (police variable, axe `wght`).
  // Réservé aux moments « signature » ; jamais pour l'UI ou le corps de texte.
  // ---------------------------------------------------------------------------

  /// Nom de famille EXACT déclaré dans `pubspec.yaml`.
  static const String serifFamily = 'CormorantGaramond';

  static TextStyle _serif({
    required double fontSize,
    required int weight,
    required Color color,
    FontStyle fontStyle = FontStyle.normal,
    double? letterSpacing,
    double? height,
  }) {
    return TextStyle(
      fontFamily: serifFamily,
      fontFamilyFallback: const <String>['Georgia', 'serif'],
      fontSize: fontSize,
      // Police variable : la graisse passe par l'axe `wght` (fiable sur
      // Android et iOS), `fontWeight` reste aligné pour la sémantique.
      fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
      fontVariations: <FontVariation>[FontVariation('wght', weight.toDouble())],
      fontStyle: fontStyle,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
      decoration: TextDecoration.none,
    );
  }

  /// Nom du guide en grand — 52 / 500.
  static TextStyle guideName({
    double fontSize = 52,
    Color color = AuryelColors.textCream,
  }) => _serif(fontSize: fontSize, weight: 500, color: color, height: 1.0);

  /// Citation / message du guide — italique 20 / 400.
  static TextStyle quote({
    double fontSize = 20,
    Color color = AuryelColors.textSecondary,
  }) => _serif(
    fontSize: fontSize,
    weight: 400,
    color: color,
    fontStyle: FontStyle.italic,
    height: 1.28,
  );

  /// Titre / chiffre d'affichage en serif (grande heure, titre signature).
  static TextStyle displaySerif({
    double fontSize = 36,
    int weight = 500,
    Color color = AuryelColors.textCream,
    double? letterSpacing,
    double? height,
  }) => _serif(
    fontSize: fontSize,
    weight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height ?? 1.05,
  );

  /// Sur-titre / étiquette capitale (« PRÉSENTATION VOCALE ») — 11 / 600 espacé.
  static TextStyle overline({Color color = AuryelColors.textMuted}) => _inter(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    color: color,
    letterSpacing: 1.4,
  );
}

class AuryelTheme {
  AuryelTheme._();

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = base.textTheme.apply(
      fontFamily: AuryelText.fontFamily,
      fontFamilyFallback: AuryelText.fontFamilyFallback,
      bodyColor: AuryelColors.textSecondary,
      displayColor: AuryelColors.textCream,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AuryelColors.backgroundDeep,
      // Famille par défaut de TOUT texte qui n'a pas de style explicite
      // (dialogues Material, snackbars, tooltips…) : Inter, embarquée.
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      colorScheme: base.colorScheme.copyWith(
        surface: AuryelColors.surface,
        primary: AuryelColors.gold,
        secondary: AuryelColors.goldLight,
        onSurface: AuryelColors.textCream,
      ),
      dividerColor: AuryelColors.warmBorder,
      // 02/12/2026 : une seule flèche de retour dans toute l'appli, la même
      // sur iPhone et Android (avant : chevron « < » sur iPhone, « ← » ailleurs).
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const PhosphorIcon(
          PhosphorIconsRegular.arrowLeft,
          size: 21,
          color: AuryelColors.textMuted,
        ),
      ),
      // Boutons Material de toute l'app alignés sur la direction premium :
      // pilules, or plein pour l'action principale, liseré or fin sinon.
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AuryelColors.goldLight,
          foregroundColor: AuryelColors.backgroundDeep,
          disabledBackgroundColor: AuryelColors.surfaceLight,
          disabledForegroundColor: AuryelColors.textMuted,
          minimumSize: const Size(64, 54),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: const StadiumBorder(),
          elevation: 0,
          textStyle: AuryelText.body(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: AuryelColors.backgroundDeep,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AuryelColors.goldLight,
          minimumSize: const Size(64, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: const StadiumBorder(),
          side: const BorderSide(color: AuryelColors.hairlineGold),
          textStyle: AuryelText.body(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AuryelColors.goldLight,
          minimumSize: const Size(44, 44),
          textStyle: AuryelText.body(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      splashColor: AuryelColors.gold.withValues(alpha: 0.08),
      highlightColor: Colors.transparent,
    );
  }
}
