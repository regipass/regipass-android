import 'package:flutter_test/flutter_test.dart';
import 'package:regipass/services/account_deletion_service.dart';

void main() {
  test('review-requested cevabı incelemeye alındı sayılır, silme zamanı yok', () {
    final AccountDeletionResult r =
        AccountDeletionResult.fromData(<String, dynamic>{'status': 'review-requested'});
    expect(r.reviewRequested, isTrue);
    expect(r.purgeAfterMs, isNull);
  });

  test('scheduled cevabı silme zamanını taşır', () {
    final AccountDeletionResult r = AccountDeletionResult.fromData(
        <String, dynamic>{'status': 'scheduled', 'purgeAfterMs': 123});
    expect(r.reviewRequested, isFalse);
    expect(r.purgeAfterMs, 123);
  });
}
