import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:auryel/data/consultation_intro.dart';
import 'package:auryel/data/portrait_variant.dart';
import 'package:auryel/widgets/advisors_carousel.dart';

void main() {
  group('Lot 5 first consultation introduction', () {
    test('intro persistence is isolated by account and consultation', () async {
      SharedPreferences.setMockInitialValues({});
      final store = ConsultationIntroStore(
        prefs: await SharedPreferences.getInstance(),
      );

      expect(
        await store.isInstalled(
          userId: 'account-a',
          consultationId: 'thread-1',
        ),
        isFalse,
      );
      await store.markInstalled(
        userId: 'account-a',
        consultationId: 'thread-1',
      );
      expect(
        await store.isInstalled(
          userId: 'account-a',
          consultationId: 'thread-1',
        ),
        isTrue,
      );
      expect(
        await store.isInstalled(
          userId: 'account-b',
          consultationId: 'thread-1',
        ),
        isFalse,
      );
      expect(
        await store.isInstalled(
          userId: 'account-a',
          consultationId: 'thread-2',
        ),
        isFalse,
      );
    });

    test('intro is guide-specific and always asks the opening question', () {
      for (final advisor in kAdvisors) {
        final opening = ConsultationIntroStore.openingLine(advisor);
        expect(opening, contains(advisor.name));
        expect(ConsultationIntroStore.explorerLine, contains('Tarot'));
        expect(ConsultationIntroStore.questionLine, contains('amène'));
        expect(advisor.voicePath, contains(advisor.guideKey));
      }
    });

    test('portrait variant remains visual and belongs to its advisor', () {
      for (final advisor in kAdvisors) {
        final variant = portraitVariantFor(advisor.guideKey, null);
        expect(variant, isNotNull);
        expect(variant!.guideKey, advisor.guideKey);
        expect(variant.assetPath, advisor.assetPath);
      }
    });
  });
}
