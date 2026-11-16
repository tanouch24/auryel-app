// Lecture « amour » des 22 arcanes pour le parcours « Je cherche l'amour »
// (17/11/2026) : une ouverture, jamais de promesse certaine ni de date.
// Les 4 cartes délicates (Pendu, Mort, Diable, Maison Dieu) restent douces.
// Ni « tu es prête / prêt » : la personne peut être un homme ou une femme.

import 'tarot_deck.dart';

const Map<String, String> kCartesAmour = {
  'le_fou': 'Cette carte parle d’un nouveau départ en amour : une rencontre inattendue pourrait bousculer tes habitudes, pour le meilleur.',
  'le_bateleur': 'Cette carte parle d’initiative : tu as en toi tout ce qu’il faut pour provoquer une belle rencontre.',
  'la_papesse': 'Cette carte parle d’un lien qui se construit en douceur : ton intuition sait déjà reconnaître la bonne personne.',
  'l_imperatrice': 'Cette carte parle de séduction et de confiance en toi : ton charme rayonne, et il pourrait attirer quelqu’un de rare.',
  'l_empereur': 'Cette carte parle de stabilité : une relation solide et rassurante pourrait trouver sa place dans ta vie.',
  'le_pape': 'Cette carte parle d’un lien sincère, fondé sur la confiance et sur des valeurs partagées.',
  'l_amoureux': 'Cette carte parle d’un choix du cœur : une rencontre pourrait te faire hésiter, puis tout devenir évident.',
  'le_chariot': 'Cette carte parle d’élan : en sortant de tes habitudes, tu ouvres la route à une rencontre.',
  'la_justice': 'Cette carte parle d’équilibre : tu mérites un amour juste, où tu reçois autant que tu donnes.',
  'l_ermite': 'Cette carte parle d’un temps pour toi : en te retrouvant, tu te prépares à reconnaître la bonne personne.',
  'la_roue_de_fortune': 'Cette carte parle d’un tournant : le hasard pourrait mettre quelqu’un de précieux sur ton chemin.',
  'la_force': 'Cette carte parle de courage en amour : en te montrant sans masque, tu attires une relation vraie.',
  'le_pendu': 'Cette carte parle d’un regard nouveau : en changeant ta façon de voir l’amour, tu laisses entrer quelqu’un d’inattendu.',
  'la_mort': 'Cette carte parle d’une page qui se tourne : ce qui t’a pesé s’éloigne, et un vrai renouveau amoureux se prépare.',
  'temperance': 'Cette carte parle d’harmonie : une relation douce et apaisante pourrait prendre une place particulière dans ta vie.',
  'le_diable': 'Cette carte parle d’attirance : une rencontre magnétique pourrait réveiller en toi un désir que tu avais mis de côté.',
  'la_maison_dieu': 'Cette carte parle d’un déclic : ce qui ne te ressemblait plus laisse la place à une histoire plus vraie.',
  'l_etoile': 'Cette carte parle d’une ouverture possible, d’une rencontre qui pourrait prendre une place particulière dans ton histoire.',
  'la_lune': 'Cette carte parle de mystère : quelqu’un pense peut-être déjà à toi, et ton intuition le sent.',
  'le_soleil': 'Cette carte parle de joie partagée : une relation lumineuse et simple pourrait éclairer ta vie.',
  'le_jugement': 'Cette carte parle d’un appel du cœur : une rencontre pourrait donner un nouveau souffle à ta vie amoureuse.',
  'le_monde': 'Cette carte parle d’accomplissement : ton cœur s’ouvre à une histoire complète et épanouie.',
};

String texteCarteAmour(TarotArcana carte) =>
    kCartesAmour[carte.key] ?? carte.interpretation;
