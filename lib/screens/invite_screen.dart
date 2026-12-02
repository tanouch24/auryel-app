// Parrainage (11/11/2026, plan 90 jours étape 8) : « Ton amie reçoit
// 3 réponses, tu en gagnes 3 quand elle commence. » Partage par la feuille
// du téléphone (aucun accès aux contacts), au plus 3 récompenses par mois,
// jamais de bonus contre un avis. Le serveur décide de tout.

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../api/api_client.dart';
import '../api/rewards_api.dart';
import '../state/auth_controller.dart';
import '../state/consultation_controller.dart';
import '../theme/auryel_theme.dart';
import '../widgets/gold_button.dart';
import '../widgets/premium_page_scaffold.dart';
import '../config/app_mode.dart';

typedef PartageInvitation = Future<void> Function(String texte);

Future<void> _partager(String texte) =>
    SharePlus.instance.share(ShareParams(text: texte));

class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, this.partage});

  /// Injecté par les tests.
  final PartageInvitation? partage;

  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  InviteStatus? _statut;
  bool _erreur = false;
  final _code = TextEditingController();
  String? _messageCode;
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _charger());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    final auth = AuthScope.maybeOf(context);
    final api = auth?.rewardsApi;
    try {
      final token = await auth?.currentToken();
      if (api == null || token == null || token.isEmpty) throw StateError('');
      final s = await api.getInvite(token);
      if (mounted) setState(() => _statut = s);
    } catch (_) {
      if (mounted) setState(() => _erreur = true);
    }
  }

  Future<void> _appliquer() async {
    final code = _code.text.trim().toUpperCase();
    if (code.length != 6 || _envoi) return;
    setState(() {
      _envoi = true;
      _messageCode = null;
    });
    final auth = AuthScope.of(context);
    final consultation = ConsultationScope.maybeOf(context);
    String message;
    try {
      final token = await auth.currentToken();
      final api = auth.rewardsApi;
      if (api == null || token == null || token.isEmpty) throw StateError('');
      final n = await api.applyInvite(token, code);
      message = 'Code accepté : $n réponses offertes.';
      _code.clear();
      await consultation?.refresh();
    } on ApiException catch (e) {
      message = switch (e.code) {
        'own_code' => 'C’est ton propre code.',
        'already_invited' => 'Un code d’invitation a déjà été utilisé.',
        'too_late' =>
          'Le code d’une amie s’utilise dans les 7 jours après l’inscription.',
        'invalid_code' => 'Ce code n’existe pas.',
        _ when e.statusCode == 404 => 'Ce code n’existe pas.',
        _ when e.statusCode >= 500 =>
          'Le service ne répond pas pour le moment. Réessaie dans un instant.',
        _ => 'Le code n’a pas pu être vérifié. Réessaie.',
      };
    } on StateError {
      message = 'Connecte-toi pour utiliser un code.';
    } catch (_) {
      message = 'Pas de connexion internet. Réessaie.';
    }
    if (!mounted) return;
    setState(() {
      _envoi = false;
      _messageCode = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _statut;
    return PremiumPageScaffold(
      title: 'Inviter une amie',
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
        children: [
          Text(
            'Ton amie reçoit ${s?.friendReplies ?? 3} réponses offertes, tu en '
            'gagnes ${s?.inviterReplies ?? 3} quand elle commence.',
            key: const Key('invite-regle'),
            style: AuryelText.displaySerif(fontSize: 24, height: 1.2),
          ),
          const SizedBox(height: 12),
          Text(
            'Tu choisis à qui envoyer ton lien : l’appli n’accède jamais à '
            'tes contacts. Au plus ${s?.monthlyCap ?? 3} récompenses par '
            'mois.',
            style: AuryelText.bodySecondary(),
          ),
          const SizedBox(height: 20),
          if (s != null) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AuryelColors.glassSurface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AuryelColors.hairlineGold),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Ton code', style: AuryelText.bodySecondary()),
                        Text(
                          s.code,
                          key: const Key('invite-code'),
                          style: AuryelText.body(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 3,
                            color: AuryelColors.goldLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'Ce mois-ci : ${s.rewardsThisMonth} / ${s.monthlyCap}',
                    key: const Key('invite-compteur'),
                    style: AuryelText.bodySecondary(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AuryelGoldButton(
              key: const Key('invite-partager'),
              label: 'Partager mon lien',
              onTap: () => (widget.partage ?? _partager)(
                coachText(
                  'Je te fais découvrir Auryel, mon guide personnel : '
                  '${s.friendReplies} réponses offertes avec mon code '
                  '${s.code} → ${s.lienPartage}',
                ),
              ),
            ),
          ] else if (_erreur)
            Text(
              'Ton lien n’a pas pu être chargé. Réessaie plus tard.',
              style: AuryelText.bodySecondary(),
            )
          else
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(color: AuryelColors.goldLight),
              ),
            ),
          const SizedBox(height: 30),
          Text(
            'Une amie t’a invitée ?',
            style: AuryelText.body(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AuryelColors.textCream,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('invite-champ-code'),
                  controller: _code,
                  maxLength: 6,
                  textCapitalization: TextCapitalization.characters,
                  style: AuryelText.bodyText(),
                  decoration: const InputDecoration(
                    hintText: 'Son code',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('invite-valider-code'),
                onPressed: _envoi ? null : _appliquer,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AuryelColors.gold),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  'Valider',
                  style: AuryelText.body(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AuryelColors.goldLight,
                  ),
                ),
              ),
            ],
          ),
          if (_messageCode != null) ...[
            const SizedBox(height: 8),
            Text(
              _messageCode!,
              key: const Key('invite-message-code'),
              style: AuryelText.body(
                fontSize: 14,
                color: AuryelColors.goldLight,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
