String comparisonTitle(Map<String, dynamic> result) {
  if (result['status'] == 'inconclusive') return 'Karşılaştırma net değil';
  if ((result['boxes'] as List?)?.isNotEmpty ?? false) {
    return 'İncelenecek değişiklikler var';
  }
  if ((result['uncertainBoxes'] as List?)?.isNotEmpty ?? false) {
    return 'Kenar alanlarını elle kontrol et';
  }
  return 'İncelenen alanda belirgin fark işaretlenmedi';
}

String comparisonReviewNotice(Map<String, dynamic> result) {
  if ((result['uncertainBoxes'] as List?)?.isNotEmpty ?? false) {
    return 'Kırmızı: değişiklik adayı. Turuncu: yeterince değerlendirilemeyen kenar alanı. '
        'Turuncu alanları fotoğraflardan kendin kontrol et. Bu sonuç kesin hasar kararı değildir.';
  }
  return 'Kırmızı kutular incelenmesi gereken değişiklik adaylarıdır. '
      'Kutunun olmaması eşyanın hasarsız olduğunu garanti etmez; fotoğrafları kendin de incele.';
}
