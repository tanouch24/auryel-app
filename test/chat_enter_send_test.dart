import 'package:auryel/screens/chat_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Web sur ordinateur : Entrée envoie, Maj+Entrée va à la ligne (19/10/2026).
void main() {
  test('seulement le web sur ordinateur', () {
    expect(isDesktopWeb(web: true, platform: TargetPlatform.macOS), isTrue);
    expect(isDesktopWeb(web: true, platform: TargetPlatform.windows), isTrue);
    expect(isDesktopWeb(web: true, platform: TargetPlatform.linux), isTrue);
    expect(isDesktopWeb(web: true, platform: TargetPlatform.android), isFalse);
    expect(isDesktopWeb(web: true, platform: TargetPlatform.iOS), isFalse);
    expect(isDesktopWeb(web: false, platform: TargetPlatform.macOS), isFalse);
    // Tests (VM) : jamais actif.
    expect(isDesktopWeb(), isFalse);
  });

  test('Entrée envoie, Maj+Entrée non, autres touches non', () {
    KeyDownEvent down(LogicalKeyboardKey k) => KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.enter,
      logicalKey: k,
      timeStamp: Duration.zero,
    );
    expect(
      isSendShortcut(down(LogicalKeyboardKey.enter), shift: false),
      isTrue,
    );
    expect(
      isSendShortcut(down(LogicalKeyboardKey.numpadEnter), shift: false),
      isTrue,
    );
    expect(
      isSendShortcut(down(LogicalKeyboardKey.enter), shift: true),
      isFalse,
    );
    expect(
      isSendShortcut(down(LogicalKeyboardKey.keyA), shift: false),
      isFalse,
    );
    expect(
      isSendShortcut(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
        shift: false,
      ),
      isFalse,
    );
  });
}
