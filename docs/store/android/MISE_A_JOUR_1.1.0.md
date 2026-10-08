# Mise à jour Auryel 1.1.0 (11) — à faire le matin du 09/10/2026

## 1. Texte « Quoi de neuf » pour la Play Console (fr-FR, max 500 caractères)

```
Nouveau : ton guide se présente à toi, avec sa voix, dès ton arrivée.
• Un accueil plus simple : ton prénom et ta date de naissance suffisent
• Des conversations plus naturelles avec ton guide
• Tes échanges sont conservés quand tu reviens
• Ton guide peut t'écrire chaque matin (active les notifications)
• Accueil, Explorer, Réveil et Profil redessinés
• Correction : l'app ne reste plus bloquée sur la vidéo au premier lancement
```

## 2. Ce que tu dois faire, dans l'ordre

1. **Tester sur ton Samsung** (la version est déjà installée) : refais l'onboarding avec une nouvelle adresse e-mail
   jusqu'à la fiche du guide, puis discute un peu avec lui.
2. **Comparer les anciennes et nouvelles réponses du guide** (facultatif mais recommandé) : dans un terminal, lance la
   commande ci-dessous. Elle envoie 10 questions à l'IA avec l'ancien et le nouveau texte, sans toucher à la base.
   Puis demande à Claude de te montrer le résultat.

   ```bash
   cd ~/Developer/auryel-1 && railway run --service web python3 ~/Developer/auryel-release/compare_prompts/call.py ~/Developer/auryel-release/compare_prompts
   ```
3. **Donner ton « go » pour déployer le serveur** (branche `feat/report-explorer`) — à faire AVANT de publier l'app,
   car le nouveau parcours et les nouveaux prompts sont côté serveur.
4. **Play Console** → Production → Créer une version → envoyer
   `~/Developer/auryel-release/auryel-1.1.0+11.aab` → coller le texte « Quoi de neuf » → envoyer en examen.
5. **Data Safety / politique de confidentialité** : l'écran d'accord IA cite OpenAI et Groq ; le serveur peut aussi
   utiliser OpenRouter en secours. À ajouter à la politique (ou retirer OpenRouter du serveur) avant publication.

## 3. Ce qui a été fait (commits locaux, rien n'est poussé)

### App — `~/Developer/auryel-app`, branche `release/premium-sortie`
| Commit | Contenu |
|---|---|
| 711bf63 | Vidéo d'accueil qui ne bloque plus ; fenêtre de consentement pub reportée après l'onboarding |
| 5d5e706 | Fiche du guide (vocal, « Démarrer mes 20 minutes gratuites » / « Découvrir Auryel », notifications) ; historique conservé |
| 4e6cf8e | Bandeau des 5 dernières minutes, fin du temps et page Premium centrées sur le guide |
| 59e1dca | Accueil : « Continuer avec Premium » quand le temps gratuit est bas |
| 63dc56d | Profil épuré et premium, invitation à activer les notifications |
| 171b7a3 | Onboarding : plus de questionnaire besoin/ton, guide attribué avec prénom + date de naissance |
| 1502b23 | Version 1.1.0+11 |

Tests : 1 345 verts. AAB signé avec la clé d'upload (vérifié).

### Serveur — `~/Developer/auryel-1-crystal-global`, branche `feat/report-explorer`
| Commit | Contenu |
|---|---|
| 25141d6 | Push du guide le lendemain de la fin des minutes offertes (une seule fois) |
| 0da91e2 | Nouveaux prompts validés : ~1 100 mots au lieu de ~3 900, une fiche par guide |

Tests liés aux prompts et aux push : verts. Deux échecs préexistants, identiques avant les changements
(`test_guides` QW-1 relances détresse, `test_app_profile` IndexError) — à regarder séparément.

## 4. À savoir
- Le projet vit maintenant dans `~/Developer/auryel-app` (la copie du Bureau est périmée).
- Le diagnostic notifications : le serveur envoie bien (cron Railway toutes les 15 min), mais la version 10 ne
  demandait jamais l'autorisation. La 1.1.0 la demande sur la fiche du guide, après 2 réponses du guide, et dans le Profil.
