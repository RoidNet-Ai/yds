import 'package:flutter_test/flutter_test.dart';
import 'package:yds/core/l10n/strings.dart';

void main() {
  test('dual after preposition uses oblique form', () {
    final ar = Strings('ar');
    // goalPlan: '... في نحو {days}.' -> يومين (oblique), not يومان
    final goal = ar.t('goalPlan', {'n': '5', 'total': '100', 'days': '2'});
    expect(goal.contains('يومين'), isTrue, reason: goal);
    expect(goal.contains('يومان'), isFalse, reason: goal);
    // examResumeBody: '... نحو {min}.' -> دقيقتين
    final res = ar.t('examResumeBody', {
      'done': '3',
      'total': '10',
      'min': '2',
    });
    expect(res.contains('دقيقتين'), isTrue, reason: res);
    // without a preposition the nominative dual stays
    final left = ar.t('planDaysLeft', {'n': '2'});
    expect(left.contains('يومان'), isTrue, reason: left);
  });
}
