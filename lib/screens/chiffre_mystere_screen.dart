import 'dart:async';

import 'package:flutter/material.dart';

import '../data/chiffre_mystere.dart';
import '../data/tirages_du_jour.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/explorer_share.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_decor.dart';
import 'consultation_screen.dart';
import 'onboarding/jeux/jeux_onboarding_screen.dart' show grilleNombre;
import 'onboarding/jeux/jeux_widgets.dart';
import '../config/app_mode.dart';

/// Chiffre mystère dans l'onglet Tirages (18/11/2026, Nathanyel) : gratuit,
/// sans IA, tout se passe sur le téléphone. « Pense à un chiffre entre 1 et
/// 31 » -> 5 grilles -> le chiffre -> ce qu'il évoque aujourd'hui + conseil.
class ChiffreMystereScreen extends StatefulWidget {
  const ChiffreMystereScreen({super.key, this.nombreInitial});

  /// Chiffre trouvé sur la page web (18/11/2026) : ouvre directement son sens.
  final int? nombreInitial;

  @override
  State<ChiffreMystereScreen> createState() => _ChiffreMystereScreenState();
}

enum _Phase { intro, grille, revelation, sens }

class _ChiffreMystereScreenState extends State<ChiffreMystereScreen> {
  _Phase _phase = _Phase.intro;
  int _grille = 0;
  int _nombre = 0;

  @override
  void initState() {
    super.initState();
    final n = widget.nombreInitial;
    if (n != null && n >= 1 && n <= 31) {
      _nombre = n;
      _phase = _Phase.sens;
    }
  }

  void _commencer() => setState(() {
    _grille = 0;
    _nombre = 0;
    _phase = _Phase.grille;
  });

  void _repondre(bool oui) {
    if (oui) _nombre += 1 << _grille;
    if (_grille < 4) {
      setState(() => _grille++);
      return;
    }
    // Tout « non » : le chiffre n'était pas entre 1 et 31, on recommence.
    setState(() => _phase = _nombre == 0 ? _Phase.intro : _Phase.revelation);
  }

  void _voirSens() {
    setState(() => _phase = _Phase.sens);
    unawaited(TiragesDuJour.marquer(TiragesDuJour.chiffreMystere));
  }

  void _parler(SensDuChiffre s) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConsultationScreen(
          showBack: true,
          pendingContext:
              'Mon chiffre mystère est le $_nombre (${reduireChiffre(_nombre)}, '
              '${s.theme}). Tu en penses quoi ?',
        ),
      ),
    );
  }

  Widget _contenu() {
    switch (_phase) {
      case _Phase.intro:
        return JeuEcran(
          surTitre: 'LE CHIFFRE MYSTÈRE',
          titre: 'Pense à un chiffre entre 1 et 31 et laisse-moi le deviner.',
          texte:
              'Garde-le pour toi. Je vais te montrer cinq grilles : dis-moi '
              'seulement s’il y apparaît.',
          bas: AuryelGoldButton(
            key: const Key('chiffre-commencer'),
            label: 'C’est fait',
            onTap: _commencer,
          ),
        );
      case _Phase.grille:
        return JeuEcran(
          surTitre: 'GRILLE ${_grille + 1} SUR 5',
          titre: 'Ton chiffre est-il dans cette grille ?',
          progression: JeuProgression(fait: _grille + 1, total: 5),
          centre: JeuGrille(nombres: grilleNombre(_grille)),
          bas: Row(
            children: [
              Expanded(
                child: JeuChoix(
                  key: const Key('chiffre-non'),
                  label: 'Non',
                  onTap: () => _repondre(false),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AuryelGoldButton(
                  key: const Key('chiffre-oui'),
                  label: 'Oui',
                  onTap: () => _repondre(true),
                ),
              ),
            ],
          ),
        );
      case _Phase.revelation:
        return JeuEcran(
          surTitre: 'TON CHIFFRE EST',
          centre: Text(
            '$_nombre',
            key: const Key('chiffre-nombre'),
            textAlign: TextAlign.center,
            style: jeuSerif(fontSize: 120, color: AuryelColors.goldLight),
          ),
          bas: Column(
            children: [
              AuryelGoldButton(
                key: const Key('chiffre-exact'),
                label: 'Exactement ! Que veut-il dire ?',
                onTap: _voirSens,
              ),
              const SizedBox(height: 10),
              JeuChoix(label: 'Réessayer', onTap: _commencer),
            ],
          ),
        );
      case _Phase.sens:
        final reduit = reduireChiffre(_nombre);
        final s = kSensDesChiffres[reduit]!;
        final detresse = ConsultationScope.maybeOf(context)?.distress ?? false;
        return ListView(
          key: const Key('chiffre-sens'),
          padding: EdgeInsets.zero,
          children: [
            Text(
              'TON CHIFFRE',
              textAlign: TextAlign.center,
              style: AuryelText.overline(color: AuryelColors.gold),
            ),
            Text(
              '$_nombre',
              textAlign: TextAlign.center,
              style: jeuSerif(fontSize: 84, color: AuryelColors.goldLight),
            ),
            if (_nombre > 9)
              Text(
                '${_nombre ~/ 10} + ${_nombre % 10} = $reduit · ${s.theme}',
                textAlign: TextAlign.center,
                style: AuryelText.body(color: AuryelColors.textSecondary),
              )
            else
              Text(
                s.theme,
                textAlign: TextAlign.center,
                style: AuryelText.body(color: AuryelColors.textSecondary),
              ),
            const SizedBox(height: 16),
            _Bloc(titre: 'CE QU’IL ÉVOQUE AUJOURD’HUI', texte: s.message),
            const SizedBox(height: 10),
            _Bloc(
              titre: 'CONSEIL',
              texte: coachText(
                '${s.conseil}\n\nPour savoir ce que ce chiffre dit de ta '
                'situation, développe-le avec ton guide.',
              ),
            ),
            const SizedBox(height: 18),
            if (!detresse) ...[
              BoutonPartagerResultat(
                content: ExplorerShareContent(
                  experienceType: 'chiffre_mystere',
                  label: 'CHIFFRE MYSTÈRE · $_nombre',
                  phrase: ExplorerShareContent.shorten(s.message),
                  invitation: 'Et toi, quel est ton chiffre mystère ?',
                ),
              ),
              const SizedBox(height: 10),
            ],
            AuryelGoldButton(
              key: const Key('chiffre-talk'),
              label: coachText('En parler à mon guide'),
              onTap: () => _parler(s),
            ),
            const SizedBox(height: 10),
            Text(
              'Un éclairage symbolique pour réfléchir, jamais une certitude.',
              textAlign: TextAlign.center,
              style: AuryelText.body(
                fontSize: 11.5,
                color: AuryelColors.textMuted,
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AuryelColors.backgroundDeep,
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    body: Stack(
      children: [
        const Positioned.fill(child: NightSkyBackground()),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: _contenu(),
          ),
        ),
      ],
    ),
  );
}

class _Bloc extends StatelessWidget {
  const _Bloc({required this.titre, required this.texte});

  final String titre;
  final String texte;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    decoration: BoxDecoration(
      color: AuryelColors.glassSurface,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AuryelColors.hairlineGold),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titre,
          style: AuryelText.overline(color: AuryelColors.goldLight)
              .copyWith(fontSize: 10, letterSpacing: 2.2),
        ),
        const SizedBox(height: 6),
        Text(
          texte,
          style: AuryelText.body(
            fontSize: 14.5,
            height: 1.5,
            color: AuryelColors.textCream,
          ),
        ),
      ],
    ),
  );
}
