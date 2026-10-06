import 'package:flutter_test/flutter_test.dart';

import 'package:auryel/api/rewards_api.dart';
import 'package:auryel/data/explorer_experience.dart';

void main() {
  test('server daily quota status is parsed as global and non-rewarded', () {
    final status = ExplorerGenerationStatus.fromJson(const {
      'experience_type': 'crystal_ball',
      'is_premium': false,
      'quota_scope': 'global_daily',
      'daily_generation_count': 1,
      'daily_generation_available': false,
      'daily_quota_exhausted': true,
      'can_generate': false,
      'reward_required': false,
    });

    expect(status.dailyQuotaExhausted, isTrue);
    expect(status.canGenerate, isFalse);
    expect(status.rewardRequired, isFalse);
  });

  test('Crystal Ball is available while future experiences remain gated', () {
    final crystal = kExplorerExperiences.firstWhere(
      (item) => item.sourceType == 'crystal_ball',
    );
    final future = kExplorerExperiences.where(
      (item) => item.sourceType != 'tarot' && item.sourceType != 'crystal_ball',
    );

    expect(crystal.isAvailable, isTrue);
    expect(
      future,
      everyElement(predicate<ExplorerExperience>((item) => !item.isAvailable)),
    );
  });
}
