import 'dart:async';

// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/screens/machine_arcanes_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sur iPhone, le réglage audio d'un lecteur vaut pour TOUTE l'appli.
final _categories = <AVAudioSessionCategory>[];

class _Lecteurs implements AudioplayersPlatformInterface {
  @override
  Stream<AudioEvent> getEventStream(String playerId) => const Stream.empty();

  @override
  Future<void> setAudioContext(String playerId, AudioContext ctx) async =>
      _categories.add(ctx.iOS.category);

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

class _Global implements GlobalAudioplayersPlatformInterface {
  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  Future<void> setGlobalAudioContext(AudioContext ctx) async =>
      _categories.add(ctx.iOS.category);

  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
}

void main() {
  testWidgets('iPhone : quitter la machine rend le son normal à l’appli', (
    t,
  ) async {
    AudioplayersPlatformInterface.instance = _Lecteurs();
    GlobalAudioplayersPlatformInterface.instance = _Global();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

    await t.pumpWidget(
      MaterialApp(
        home: MachineArcanesScreen(
          chargerEtat: () async =>
              const MachineEtat(disponible: true, jetons: 0, echanges: []),
          onTirer: () => Completer<MachineResultat>().future,
          onEchanger: (_, _) => Completer<MachineEchangeResultat>().future,
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 50));
    expect(_categories.last, AVAudioSessionCategory.ambient);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 50));

    expect(_categories.last, AVAudioSessionCategory.playback);
    debugDefaultTargetPlatformOverride = null;
  });
}
