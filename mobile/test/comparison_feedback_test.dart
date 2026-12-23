import 'package:flutter_test/flutter_test.dart';
import 'package:sharespace_mobile/comparison_feedback.dart';

void main() {
  test('uncertain borders are not described as a clean comparison', () {
    final result = <String, dynamic>{
      'status': 'review_required',
      'boxes': [],
      'uncertainBoxes': [{}]
    };
    expect(comparisonTitle(result), 'Kenar alanlarını elle kontrol et');
    expect(comparisonReviewNotice(result), contains('Turuncu'));
    expect(comparisonReviewNotice(result),
        contains('kesin hasar kararı değildir'));
  });
  test('overall similarity does not override inconclusive status', () {
    expect(
        comparisonTitle(
            {'status': 'inconclusive', 'overallAppearance': 'similar'}),
        'Karşılaştırma net değil');
  });
  test('change candidates and empty results remain review advice', () {
    expect(
        comparisonTitle({
          'status': 'review_required',
          'boxes': [{}]
        }),
        'İncelenecek değişiklikler var');
    expect(comparisonReviewNotice({'boxes': []}), contains('garanti etmez'));
  });
}
