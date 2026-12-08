import 'package:eudaemonia/features/synthesis/application/synthesis_admission.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2027, 1, 1);

  test('unlimited admission grants everything for every cause, at any time', () {
    const admission = UnlimitedAdmission();
    for (final cause in SynthesisRunCause.values) {
      expect(admission.admit(cause: cause, now: now), const GrantEverything(), reason: '$cause');
      expect(admission.admit(cause: cause, now: DateTime.utc(2099)), const GrantEverything(), reason: '$cause');
    }
    admission.newThoughtsCommitted(now: now);
    expect(admission.admit(cause: SynthesisRunCause.automatic, now: now), const GrantEverything());
  });

  test('grants compare by what they carry', () {
    expect(GrantCoveredThoughts(now), GrantCoveredThoughts(now));
    expect(GrantCoveredThoughts(now), isNot(GrantCoveredThoughts(now.add(const Duration(seconds: 1)))));
    expect(GrantRewritesOnly(now), GrantRewritesOnly(now));
    expect(GrantRewritesOnly(now), isNot(GrantCoveredThoughts(now)));
    expect(const GrantEverything(), isNot(GrantRewritesOnly(now)));
  });
}
