import 'availability.dart';
import 'services/approximate_location.dart';
import 'services/api_client.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

class CategoryModel {
  CategoryModel({
    required this.id,
    required this.name,
    required this.slug,
    this.iconName,
  });

  final String id;
  final String name;
  final String slug;
  final String? iconName;

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
        id: json['id'] as String,
        name: json['name'] as String,
        slug: json['slug'] as String,
        iconName: json['iconName'] as String?,
      );
}

class ItemSummaryModel {
  ItemSummaryModel({
    required this.id,
    required this.ownerId,
    required this.categoryId,
    required this.categoryName,
    required this.title,
    required this.description,
    required this.dailyPrice,
    required this.depositAmount,
    required this.condition,
    this.ageInMonths,
    required this.city,
    required this.district,
    this.distanceKm,
    this.primaryImageUrl,
    required this.isAvailable,
    this.isActive = true,
    this.matchReason,
    this.aiExplanation,
    this.latitude,
    this.longitude,
  });

  final String id;
  final String ownerId;
  final String categoryId;
  final String categoryName;
  final String title;
  final String description;
  final double dailyPrice;
  final double depositAmount;
  final String condition;
  final int? ageInMonths;
  final String city;
  final String district;
  final double? distanceKm;
  final String? primaryImageUrl;
  final bool isAvailable;
  final bool isActive;
  final String? matchReason;
  final String? aiExplanation;
  final double? latitude;
  final double? longitude;
  ApproximatePoint? get mapPoint => latitude == null || longitude == null
      ? null
      : ApproximatePoint.fromCoordinates(latitude!, longitude!);

  factory ItemSummaryModel.fromJson(Map<String, dynamic> json) =>
      ItemSummaryModel(
        id: json['id'] as String,
        ownerId: json['ownerId'] as String,
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String? ?? 'Genel',
        title: json['title'] as String,
        description: json['description'] as String? ?? '',
        dailyPrice: (json['dailyPrice'] as num).toDouble(),
        depositAmount: (json['depositAmount'] as num).toDouble(),
        condition: json['condition'] as String? ?? 'İyi',
        ageInMonths: json['ageInMonths'] as int?,
        city: json['city'] as String? ?? '',
        district: json['district'] as String? ?? '',
        distanceKm: (json['distanceKm'] as num?)?.toDouble(),
        primaryImageUrl: json['primaryImageUrl'] as String?,
        isAvailable: json['isAvailable'] as bool? ?? true,
        isActive: json['isActive'] as bool? ?? true,
        matchReason: json['matchReason'] as String?,
        aiExplanation: json['aiExplanation'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
      );
}

class ItemDetailModel {
  ItemDetailModel({
    required this.id,
    required this.ownerId,
    required this.categoryId,
    required this.categoryName,
    required this.title,
    required this.description,
    required this.dailyPrice,
    required this.depositAmount,
    required this.condition,
    this.ageInMonths,
    required this.city,
    required this.district,
    required this.imageUrls,
    required this.unavailableRanges,
    this.canReserve = false,
    this.isActive = true,
    this.bookingStatus,
    this.blockedDates = const [],
  });

  final bool canReserve;
  final bool isActive;
  final String? bookingStatus;
  final List<UnavailablePeriod> blockedDates;
  final String id;
  final String ownerId;
  final String categoryId;
  final String categoryName;
  final String title;
  final String description;
  final double dailyPrice;
  final double depositAmount;
  final String condition;
  final int? ageInMonths;
  final String city;
  final String district;
  final List<String> imageUrls;
  final List<String> unavailableRanges;

  factory ItemDetailModel.fromJson(Map<String, dynamic> json) {
    final imgs = (json['images'] as List<dynamic>? ?? [])
        .map((e) => (e as Map<String, dynamic>)['url'] as String)
        .toList();
    final ranges = (json['unavailableRanges'] as List<dynamic>? ?? []).map((e) {
      final m = e as Map<String, dynamic>;
      return '${m['startDate']} - ${m['endDate']} (${m['reason']})';
    }).toList();

    return ItemDetailModel(
      id: json['id'] as String,
      canReserve: json['canReserve'] as bool? ?? false,
      isActive: json['isActive'] as bool? ?? true,
      bookingStatus: json['bookingStatus'] as String?,
      ownerId: json['ownerId'] as String,
      categoryId: json['categoryId'] as String,
      categoryName: json['categoryName'] as String? ?? 'Genel',
      title: json['title'] as String,
      description: json['description'] as String? ?? '',
      dailyPrice: (json['dailyPrice'] as num).toDouble(),
      depositAmount: (json['depositAmount'] as num).toDouble(),
      condition: json['condition'] as String? ?? 'İyi',
      ageInMonths: json['ageInMonths'] as int?,
      city: json['city'] as String? ?? '',
      district: json['district'] as String? ?? '',
      imageUrls: imgs,
      unavailableRanges: ranges,
      blockedDates: (json['unavailableRanges'] as List<dynamic>? ?? [])
          .map((e) => UnavailablePeriod(
              DateTime.parse(e['startDate'] as String),
              DateTime.parse(e['endDate'] as String)))
          .toList(),
    );
  }
}

class PriceSuggestionModel {
  PriceSuggestionModel({
    required this.suggestedDailyPrice,
    required this.minDailyPrice,
    required this.maxDailyPrice,
    required this.explanation,
  });

  final double suggestedDailyPrice;
  final double minDailyPrice;
  final double maxDailyPrice;
  final String explanation;

  factory PriceSuggestionModel.fromJson(Map<String, dynamic> json) =>
      PriceSuggestionModel(
        suggestedDailyPrice: (json['suggestedDailyPrice'] as num).toDouble(),
        minDailyPrice: (json['minDailyPrice'] as num).toDouble(),
        maxDailyPrice: (json['maxDailyPrice'] as num).toDouble(),
        explanation: json['explanation'] as String,
      );
}

class AiSearchResultModel {
  AiSearchResultModel({
    required this.summaryExplanation,
    required this.recommendedItems,
  });

  final String summaryExplanation;
  final List<ItemSummaryModel> recommendedItems;

  factory AiSearchResultModel.fromJson(Map<String, dynamic> json) =>
      AiSearchResultModel(
        summaryExplanation: json['summaryExplanation'] as String? ?? '',
        recommendedItems: (json['recommendedItems'] as List<dynamic>? ?? [])
            .map((e) => ItemSummaryModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ItemApi {
  ItemApi({String? baseUrl, ApiClient? session, http.Client? client})
      : _session = session ?? ApiClient(),
        _client = client ?? http.Client(),
        baseUrl = baseUrl ?? (session ?? ApiClient()).serverBaseUrl;

  Future<Map<String, dynamic>> ownerTrust(String ownerId) async {
    final response = await _client
        .get(Uri.parse('$baseUrl/api/community/users/$ownerId/trust'),
            headers: await _headers())
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) throw Exception('Güven puanı yüklenemedi.');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  final ApiClient _session;
  ApiClient get session => _session;
  final http.Client _client;
  final String baseUrl;
  Map<String, String> imageHeaders = {};
  Future<Map<String, String>> _headers() async {
    final headers = await _session.authorizationHeaders();
    imageHeaders = {
      if (headers['Authorization'] != null)
        'Authorization': headers['Authorization']!
    };
    return headers;
  }

  Future<Map<String, dynamic>> itemReviews(String id, {int page = 0}) async {
    final response = await _client
        .get(Uri.parse('$baseUrl/api/items/$id/reviews?page=$page'),
            headers: await _headers())
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) {
      throw Exception('Değerlendirmeler yüklenemedi.');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<List<ItemSummaryModel>> myItems() async {
    final res = await _client
        .get(Uri.parse('$baseUrl/api/items/mine'), headers: await _headers())
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('İlanlarınız yüklenemedi (${res.statusCode})');
    }
    return (jsonDecode(res.body) as List)
        .map((e) => ItemSummaryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  String resolveImageUrl(String? relativeUrl) {
    if (relativeUrl == null || relativeUrl.isEmpty) return '';
    if (relativeUrl.startsWith('http')) return relativeUrl;
    return '$baseUrl$relativeUrl';
  }

  Future<List<CategoryModel>> getCategories() async {
    final res = await _client
        .get(Uri.parse('$baseUrl/api/categories'))
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('Kategoriler alınamadı (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ItemSummaryModel>> searchItems({
    String? keyword,
    String? categoryId,
    double? minPrice,
    double? maxPrice,
    String? city,
    DateTime? startDate,
    DateTime? endDate,
    String? sortBy,
  }) async {
    final params = <String, String>{};
    if (keyword != null && keyword.trim().isNotEmpty) {
      params['keyword'] = keyword.trim();
    }
    if (categoryId != null && categoryId.isNotEmpty) {
      params['categoryId'] = categoryId;
    }
    if (minPrice != null) params['minPrice'] = minPrice.toString();
    if (maxPrice != null) params['maxPrice'] = maxPrice.toString();
    if (city != null && city.trim().isNotEmpty) params['city'] = city.trim();
    if (startDate != null) {
      params['startDate'] = startDate.toIso8601String().split('T').first;
    }
    if (endDate != null) {
      params['endDate'] = endDate.toIso8601String().split('T').first;
    }
    if (sortBy != null && sortBy.isNotEmpty) params['sortBy'] = sortBy;

    final uri =
        Uri.parse('$baseUrl/api/items').replace(queryParameters: params);
    final res = await _client.get(uri).timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('İlanlar yüklenemedi (${res.statusCode})');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list
        .map((e) => ItemSummaryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ItemDetailModel> getItemDetail(String id) async {
    final res = await _client
        .get(Uri.parse('$baseUrl/api/items/$id'), headers: await _headers())
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('İlan detayı bulunamadı');
    }
    return ItemDetailModel.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<ItemDetailModel> createItem({
    required String categoryId,
    required String title,
    required String description,
    required double dailyPrice,
    required double depositAmount,
    required String condition,
    int? ageInMonths,
    required String city,
    required String district,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/items'),
          headers: await _headers(),
          body: jsonEncode({
            'categoryId': categoryId,
            'title': title,
            'description': description,
            'dailyPrice': dailyPrice,
            'depositAmount': depositAmount,
            'condition': condition,
            'ageInMonths': ageInMonths,
            'city': city,
            'district': district,
          }),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('İlan oluşturulamadı: ${res.body}');
    }
    return ItemDetailModel.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<ItemDetailModel> updateItem({
    required String id,
    required String categoryId,
    required String title,
    required String description,
    required double dailyPrice,
    required double depositAmount,
    required String condition,
    int? ageInMonths,
    required String city,
    required String district,
    required bool isActive,
  }) async {
    final res = await _client
        .put(
          Uri.parse('$baseUrl/api/items/$id'),
          headers: await _headers(),
          body: jsonEncode({
            'categoryId': categoryId,
            'title': title,
            'description': description,
            'dailyPrice': dailyPrice,
            'depositAmount': depositAmount,
            'condition': condition,
            'ageInMonths': ageInMonths,
            'city': city,
            'district': district,
            'isActive': isActive,
          }),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('İlan güncellenemedi (${res.statusCode})');
    }
    return ItemDetailModel.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<void> setApproximateLocation(
      String id, ApproximatePoint? point) async {
    final safe = point == null
        ? null
        : ApproximatePoint.fromCoordinates(point.latitude, point.longitude);
    final response = await _client
        .put(Uri.parse('$baseUrl/api/items/$id/location'),
            headers: await _headers(),
            body: jsonEncode(
                {'latitude': safe?.latitude, 'longitude': safe?.longitude}))
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 204) {
      throw Exception('Yaklaşık bölge kaydedilemedi. Yeniden dene.');
    }
  }

  Future<List<ItemSummaryModel>> nearbyItems(
      {required ApproximatePoint point,
      double radiusKm = 10,
      String? keyword,
      String? categoryId,
      double? minPrice,
      double? maxPrice,
      String? city,
      DateTime? startDate,
      DateTime? endDate,
      String? sortBy}) async {
    final safe =
        ApproximatePoint.fromCoordinates(point.latitude, point.longitude);
    final params = <String, String>{
      'latitude': '${safe.latitude}',
      'longitude': '${safe.longitude}',
      'radiusKm': '$radiusKm',
      'sortBy': sortBy == null || sortBy.isEmpty ? 'distance' : sortBy,
      if (keyword != null && keyword.trim().isNotEmpty)
        'keyword': keyword.trim(),
      if (categoryId != null && categoryId.isNotEmpty) 'categoryId': categoryId,
      if (minPrice != null) 'minPrice': '$minPrice',
      if (maxPrice != null) 'maxPrice': '$maxPrice',
      if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
      if (startDate != null)
        'startDate': startDate.toIso8601String().split('T').first,
      if (endDate != null) 'endDate': endDate.toIso8601String().split('T').first
    };
    final response = await _client
        .get(Uri.parse('$baseUrl/api/items').replace(queryParameters: params))
        .timeout(const Duration(seconds: 90));
    if (response.statusCode != 200) {
      throw Exception('Yakındaki ilanlar yüklenemedi.');
    }
    return (jsonDecode(response.body) as List)
        .map((e) => ItemSummaryModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteItem(String id) async {
    final res = await _client
        .delete(Uri.parse('$baseUrl/api/items/$id'), headers: await _headers())
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 204 && res.statusCode != 200) {
      throw Exception('İlan silinemedi (${res.statusCode})');
    }
  }

  Future<void> uploadImages(String itemId, List<String> filePaths) async {
    if (filePaths.isEmpty) return;
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/items/$itemId/images'),
    );
    req.headers.addAll((await _headers())..remove('Content-Type'));
    for (final path in filePaths) {
      req.files.add(await http.MultipartFile.fromPath('files', path));
    }
    final streamed =
        await _client.send(req).timeout(const Duration(seconds: 120));
    if (streamed.statusCode != 200) {
      throw Exception('Fotoğraflar yüklenemedi');
    }
  }

  Future<PriceSuggestionModel> suggestPrice({
    required String categoryId,
    required String condition,
    int? ageInMonths,
  }) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/items/price-suggestion'),
          headers: await _headers(),
          body: jsonEncode({
            'categoryId': categoryId,
            'condition': condition,
            'ageInMonths': ageInMonths,
          }),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('Fiyat önerisi alınamadı');
    }
    return PriceSuggestionModel.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<AiSearchResultModel> aiSearch(String query, {String? city}) async {
    final res = await _client
        .post(
          Uri.parse('$baseUrl/api/items/ai-search'),
          headers: await _headers(),
          body: jsonEncode({'query': query, 'city': city}),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw Exception('AI arama başarısız');
    }
    return AiSearchResultModel.fromJson(
        jsonDecode(res.body) as Map<String, dynamic>);
  }
}
