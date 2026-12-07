import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';

/// Lot 5-C — BimShop (écrans 32, 33, 34, 54). Parcourir est public ; aucune commande ni paiement ici.

/// V1 (19/10/2026) — Étoiles de la boutique (jamais d'un article) : moyenne affichée à partir de 3 avis.
class ShopRating {
  const ShopRating({required this.average, required this.reviews});

  /// Nul tant que la boutique a moins de 3 avis (« Nouvelle boutique »).
  final double? average;
  final int reviews;

  static ShopRating? fromJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    return ShopRating(average: (j['average'] as num?)?.toDouble(), reviews: (j['reviews'] ?? 0) as int);
  }
}

class ShopRef {
  const ShopRef({required this.id, required this.name, required this.slug, required this.verified, this.certified = false, this.city, this.commune, this.logoUrl, this.rating});

  final String id;
  final String name;
  final String slug;
  /// Boutique validée par l'équipe (identité contrôlée) : plus affiché comme badge.
  final bool verified;

  /// V1-1910-C : propriétaire Premium → badge de certification (et pas d'étoiles).
  final bool certified;
  final String? city;
  final String? commune;
  final String? logoUrl;
  /// Fiche article et profil de la boutique seulement (pas sur les cartes).
  final ShopRating? rating;

  String get place => [commune, city].whereType<String>().where((s) => s.isNotEmpty).join(', ');

  factory ShopRef.fromJson(Map<String, dynamic> j) => ShopRef(
        id: j['id'] as String,
        name: j['name'] as String,
        slug: j['slug'] as String,
        verified: (j['verified'] ?? false) as bool,
        certified: (j['certified'] ?? false) as bool,
        city: j['city'] as String?,
        commune: j['commune'] as String?,
        logoUrl: j['logoUrl'] as String?,
        rating: ShopRating.fromJson(j['rating']),
      );
}

/// V1 (19/10/2026) — Vidéo d'un article : 60 s au plus, carrée ou portrait.
class ShopVideo {
  const ShopVideo({required this.url, required this.width, required this.height, required this.durationMs});

  final String? url;
  final int width;
  final int height;
  final int durationMs;

  static ShopVideo? fromJson(Object? j) {
    if (j is! Map<String, dynamic>) return null;
    return ShopVideo(url: j['url'] as String?, width: (j['width'] ?? 1) as int, height: (j['height'] ?? 1) as int, durationMs: (j['durationMs'] ?? 0) as int);
  }
}

/// V1 — Compteurs publics d'un article : recommandations, j'aime, avis (jamais de note moyenne, A17).
class ShopCounts {
  const ShopCounts({this.recommendations = 0, this.likes = 0, this.reviews = 0, this.comments = 0, this.shares = 0, this.hasComments = false});

  final int recommendations;
  final int likes;
  final int reviews;
  /// V1-1011-S : commentaires visibles et partages (compteurs 💬 et ↗ sur la photo).
  final int comments;
  final int shares;
  /// Le serveur envoie les commentaires (sinon, 💬 compte les avis, comme avant).
  final bool hasComments;

  /// Nombre affiché à côté de la bulle : les commentaires, ou les avis avec un serveur plus ancien.
  int get talk => hasComments ? comments : reviews;

  bool get isEmpty => recommendations == 0 && likes == 0 && reviews == 0;

  ShopCounts copyWith({int? recommendations, int? likes, int? reviews, int? comments, int? shares}) => ShopCounts(
        recommendations: recommendations ?? this.recommendations,
        likes: likes ?? this.likes,
        reviews: reviews ?? this.reviews,
        comments: comments ?? this.comments,
        shares: shares ?? this.shares,
        hasComments: hasComments || comments != null,
      );

  factory ShopCounts.fromJson(Object? j, {Object? social}) {
    final s = social is Map<String, dynamic> ? social : null;
    if (j is! Map<String, dynamic>) return ShopCounts(comments: (s?['comments'] ?? 0) as int, shares: (s?['shares'] ?? 0) as int, hasComments: s != null);
    return ShopCounts(
      recommendations: (j['recommendations'] ?? 0) as int,
      likes: (j['likes'] ?? 0) as int,
      reviews: (j['reviews'] ?? 0) as int,
      comments: (s?['comments'] ?? 0) as int,
      shares: (s?['shares'] ?? 0) as int,
      hasComments: s != null,
    );
  }
}

/// V1-1011-S — Commentaire public sous un article (ne se supprime pas).
class ShopComment {
  const ShopComment({required this.id, required this.text, required this.createdAt, required this.username, required this.fullName, this.reviewed = false});

  factory ShopComment.fromJson(Map<String, dynamic> j) {
    final a = (j['author'] ?? const <String, dynamic>{}) as Map<String, dynamic>;
    return ShopComment(
      id: j['id'] as String,
      text: j['text'] as String,
      createdAt: DateTime.parse(j['createdAt'] as String),
      username: (a['username'] ?? '') as String,
      fullName: (a['fullName'] ?? '') as String,
      reviewed: (j['reviewed'] ?? false) as bool,
    );
  }

  final String id;
  final String text;
  final DateTime createdAt;
  final String username;
  final String fullName;
  /// Signalé par la boutique puis maintenu par l'équipe BIM après vérification.
  final bool reviewed;
}

/// Nombre court (« 986 », « 2,4 k », « 10 k »), comme sur la maquette 32.
String shopCount(int n) {
  if (n < 1000) return '$n';
  if (n < 1000000) {
    final k = n / 1000;
    return k < 10 ? '${k.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '')} k' : '${k.floor()} k';
  }
  final m = n / 1000000;
  return m < 10 ? '${m.toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '')} M' : '${m.floor()} M';
}

class ShopCard {
  const ShopCard({
    required this.id,
    required this.kind,
    required this.title,
    required this.priceFcfa,
    required this.available,
    required this.shop,
    this.compareAtFcfa,
    this.imageUrl,
    this.imageWidth,
    this.imageHeight,
    this.video,
    this.counts = const ShopCounts(),
  });

  final String id;
  final String kind;
  final String title;
  final int priceFcfa;
  final int? compareAtFcfa;
  final String? imageUrl;
  /// V1 : taille de la première photo (mosaïque façon Pinterest : carré ou portrait).
  final int? imageWidth;
  final int? imageHeight;
  final ShopVideo? video;
  final ShopCounts counts;
  final bool available;
  final ShopRef shop;

  /// Rapport largeur / hauteur affiché dans la mosaïque. V1-1011-S : la publication garde ses proportions (portrait,
  /// carré, paysage, vidéo verticale) ; seuls les formats extrêmes sont bornés (9:16 à 1,91:1). 4:5 sans taille connue.
  double get mediaAspect {
    final w = video?.width ?? imageWidth;
    final h = video?.height ?? imageHeight;
    if (w == null || h == null || w <= 0 || h <= 0) return 4 / 5;
    return (w / h).clamp(9 / 16, 1.91);
  }

  factory ShopCard.fromJson(Map<String, dynamic> j) => ShopCard(
        id: j['id'] as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        priceFcfa: j['priceFcfa'] as int,
        compareAtFcfa: j['compareAtFcfa'] as int?,
        imageUrl: j['imageUrl'] as String?,
        imageWidth: j['imageWidth'] as int?,
        imageHeight: j['imageHeight'] as int?,
        video: ShopVideo.fromJson(j['video']),
        counts: ShopCounts.fromJson(j['counts'], social: j['social']),
        available: (j['available'] ?? false) as bool,
        shop: ShopRef.fromJson(j['shop'] as Map<String, dynamic>),
      );
}

class ShopProduct {
  const ShopProduct({
    required this.id,
    required this.kind,
    required this.title,
    required this.priceFcfa,
    required this.available,
    required this.photos,
    required this.variants,
    required this.shop,
    required this.moreFromShop,
    this.reference = '',
    this.description,
    this.compareAtFcfa,
    this.durationMinutes,
    this.categoryLabel,
    this.video,
    this.counts = const ShopCounts(),
    this.photoAspect = 4 / 5,
    this.downloadAllowed = false,
  });

  /// V1-1011-S : photos téléchargeables avec le filigrane BIM (jamais les vidéos).
  final bool downloadAllowed;

  final String id;
  /// 7-A : référence BIM-… (stable, attribuée par BIM).
  final String reference;
  final String kind;
  final String title;
  final String? description;
  final int priceFcfa;
  final int? compareAtFcfa;
  final int? durationMinutes;
  final String? categoryLabel;
  final bool available;
  final List<String?> photos;
  /// V1 : forme de la première photo (carré ou portrait), pour la galerie de la fiche.
  final double photoAspect;
  final List<({String id, String label, bool available})> variants;
  final ShopRef shop;
  final List<ShopCard> moreFromShop;
  /// V1 : vidéo de l'article (bouton « Vidéo » de la maquette 34) et compteurs.
  final ShopVideo? video;
  final ShopCounts counts;

  factory ShopProduct.fromJson(Map<String, dynamic> j) => ShopProduct(
        id: j['id'] as String,
        reference: (j['reference'] ?? '') as String,
        kind: j['kind'] as String,
        title: j['title'] as String,
        description: j['description'] as String?,
        priceFcfa: j['priceFcfa'] as int,
        compareAtFcfa: j['compareAtFcfa'] as int?,
        durationMinutes: j['durationMinutes'] as int?,
        categoryLabel: (j['category'] as Map<String, dynamic>?)?['label'] as String?,
        available: (j['available'] ?? false) as bool,
        photos: [for (final p in (j['photos'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) p['url'] as String?],
        variants: [
          for (final v in (j['variants'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>())
            (id: v['id'] as String, label: v['label'] as String, available: (v['available'] ?? false) as bool),
        ],
        shop: ShopRef.fromJson(j['shop'] as Map<String, dynamic>),
        moreFromShop: [for (final c in (j['moreFromShop'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) ShopCard.fromJson(c)],
        video: ShopVideo.fromJson(j['video']),
        counts: ShopCounts.fromJson(j['counts'], social: j['social']),
        downloadAllowed: (j['downloadAllowed'] ?? false) as bool,
        photoAspect: switch ((j['photos'] as List<dynamic>? ?? const []).firstOrNull) {
          {'width': final int w, 'height': final int h} when w > 0 && h > 0 => (w / h).clamp(9 / 16, 1.91),
          _ => 4 / 5,
        },
      );
}

class PublicShop {
  const PublicShop({required this.shop, required this.followers, required this.productCount, required this.items, this.description, this.nextCursor});

  final ShopRef shop;
  final String? description;
  final int followers;
  final int productCount;
  final List<ShopCard> items;
  final String? nextCursor;

  factory PublicShop.fromJson(Map<String, dynamic> j) {
    final c = (j['counts'] ?? const <String, dynamic>{}) as Map<String, dynamic>;
    return PublicShop(
      shop: ShopRef.fromJson(j),
      description: j['description'] as String?,
      followers: (c['followers'] ?? 0) as int,
      productCount: (c['products'] ?? 0) as int,
      items: [for (final p in (j['items'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) ShopCard.fromJson(p)],
      nextCursor: j['nextCursor'] as String?,
    );
  }
}

class Rubrique {
  const Rubrique({required this.code, required this.label, required this.products, this.children = const []});

  final String code;
  final String label;
  final int products;
  final List<Rubrique> children;

  factory Rubrique.fromJson(Map<String, dynamic> j) => Rubrique(
        code: j['code'] as String,
        label: j['label'] as String,
        products: (j['products'] ?? 0) as int,
        children: [for (final c in (j['children'] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>()) Rubrique.fromJson(c)],
      );
}

/// Filtres de l'écran 32 (rubrique, recherche, tri).
class BimShopQuery {
  const BimShopQuery({this.category, this.categoryLabel, this.q = '', this.sort = 'recent'});

  final String? category;
  final String? categoryLabel;
  final String q;
  final String sort;

  BimShopQuery copyWith({String? category, String? categoryLabel, bool clearCategory = false, String? q, String? sort}) => BimShopQuery(
        category: clearCategory ? null : (category ?? this.category),
        categoryLabel: clearCategory ? null : (categoryLabel ?? this.categoryLabel),
        q: q ?? this.q,
        sort: sort ?? this.sort,
      );

  @override
  bool operator ==(Object other) => other is BimShopQuery && other.category == category && other.q == q && other.sort == sort;

  @override
  int get hashCode => Object.hash(category, q, sort);
}

class BimShopApi {
  BimShopApi(this._api);
  final ApiClient _api;

  Future<({List<ShopCard> items, String? nextCursor})> browse(BimShopQuery query, {String? cursor}) async {
    final r = await _api.get('/v1/bimshop/products', query: {
      if (query.category != null) 'category': query.category,
      if (query.q.trim().isNotEmpty) 'q': query.q.trim(),
      'sort': query.sort,
      if (cursor != null) 'cursor': cursor,
    },);
    return (items: [for (final p in (r['items'] as List<dynamic>).cast<Map<String, dynamic>>()) ShopCard.fromJson(p)], nextCursor: r['nextCursor'] as String?);
  }

  Future<List<Rubrique>> categories() async {
    final r = await _api.get('/v1/bimshop/categories');
    return [for (final c in (r['items'] as List<dynamic>).cast<Map<String, dynamic>>()) Rubrique.fromJson(c)];
  }

  Future<ShopProduct> product(String id) async => ShopProduct.fromJson(await _api.get('/v1/bimshop/products/$id'));
  Future<PublicShop> shop(String slug, {String? cursor}) async =>
      PublicShop.fromJson(await _api.get('/v1/bimshop/shops/$slug', query: {if (cursor != null) 'cursor': cursor}));

  Future<({bool favorite, bool followingShop, bool recommended})> productState(String id) async {
    final r = await _api.get('/v1/bimshop/products/$id/me');
    return (favorite: (r['favorite'] ?? false) as bool, followingShop: (r['followingShop'] ?? false) as bool, recommended: (r['recommended'] ?? false) as bool);
  }

  /// V1 : recommander un article (pouce) ; renvoie les compteurs à jour.
  Future<ShopCounts> setRecommendation(String id, bool on) async {
    final r = on ? await _api.put('/v1/bimshop/products/$id/recommend') : await _api.delete('/v1/bimshop/products/$id/recommend');
    return ShopCounts.fromJson(r['counts']);
  }

  Future<({bool following, bool own})> shopState(String slug) async {
    final r = await _api.get('/v1/bimshop/shops/$slug/me');
    return (following: (r['following'] ?? false) as bool, own: (r['own'] ?? false) as bool);
  }

  Future<void> setFavorite(String id, bool on) => on ? _api.put('/v1/bimshop/products/$id/favorite') : _api.delete('/v1/bimshop/products/$id/favorite');
  Future<void> setFollow(String slug, bool on) => on ? _api.put('/v1/bimshop/shops/$slug/follow') : _api.delete('/v1/bimshop/shops/$slug/follow');

  // V1-1011-S — commentaires, partages, téléchargement des photos, signalement.

  Future<({List<ShopComment> items, String? nextCursor})> comments(String id, {String? cursor}) async {
    final r = await _api.get('/v1/bimshop/products/$id/comments', query: {if (cursor != null) 'cursor': cursor});
    return (items: [for (final c in (r['items'] as List<dynamic>).cast<Map<String, dynamic>>()) ShopComment.fromJson(c)], nextCursor: r['nextCursor'] as String?);
  }

  Future<void> addComment(String id, String text) => _api.post('/v1/bimshop/products/$id/comments', body: {'text': text});
  Future<void> reportComment(String commentId, {String? reason}) => _api.post('/v1/bimshop/comments/$commentId/report', body: {if (reason != null) 'reason': reason});

  /// Compte un partage (une fois par personne) ; renvoie le total.
  Future<int> countShare(String id) async => ((await _api.post('/v1/bimshop/products/$id/shares'))['shares'] ?? 0) as int;

  /// Photo avec le filigrane BIM (symbole B et nom de la boutique), en JPEG.
  Future<List<int>> downloadPhoto(String id, {int position = 0}) async {
    final r = await _api.dio.get<List<int>>('/v1/bimshop/products/$id/photos/$position/download', options: Options(responseType: ResponseType.bytes));
    return r.data ?? const [];
  }

  Future<void> reportProduct(String id, String reason) => _api.post('/v1/content-reports', body: {'targetType': 'product', 'targetId': id, 'reason': reason});

  Future<List<ShopCard>> favorites() async {
    final r = await _api.get('/v1/bimshop/favorites');
    return [for (final p in (r['items'] as List<dynamic>).cast<Map<String, dynamic>>()) ShopCard.fromJson(p)];
  }
}

final bimShopApiProvider = Provider<BimShopApi>((ref) => BimShopApi(ref.watch(apiClientProvider)));
final bimShopQueryProvider = StateProvider<BimShopQuery>((ref) => const BimShopQuery());
final rubriquesProvider = FutureProvider.autoDispose<List<Rubrique>>((ref) => ref.watch(bimShopApiProvider).categories());
final shopProductProvider = FutureProvider.autoDispose.family<ShopProduct, String>((ref, id) => ref.watch(bimShopApiProvider).product(id));
final publicShopProvider = FutureProvider.autoDispose.family<PublicShop, String>((ref, slug) => ref.watch(bimShopApiProvider).shop(slug));
final shopFavoritesProvider = FutureProvider.autoDispose<List<ShopCard>>((ref) => ref.watch(bimShopApiProvider).favorites());
final shopCommentsProvider = FutureProvider.autoDispose.family<({List<ShopComment> items, String? nextCursor}), String>((ref, id) => ref.watch(bimShopApiProvider).comments(id));

/// Résultats de l'écran 32 : articles chargés et page suivante (mêmes principes que le fil, lot 4).
class BimShopPage {
  const BimShopPage({required this.items, this.nextCursor, this.loadingMore = false, this.pageError = false});

  final List<ShopCard> items;
  final String? nextCursor;
  final bool loadingMore;
  final bool pageError;

  bool get hasMore => nextCursor != null;
}

class BimShopController extends AutoDisposeAsyncNotifier<BimShopPage> {
  /// Change à chaque nouvelle recherche (filtres, actualisation) : une page suivante demandée pour l'ancienne
  /// recherche et arrivée en retard est ignorée au lieu d'écraser les nouveaux résultats.
  int _generation = 0;

  @override
  Future<BimShopPage> build() async {
    ref.onDispose(() => _generation++);
    final page = await ref.watch(bimShopApiProvider).browse(ref.watch(bimShopQueryProvider));
    return BimShopPage(items: page.items, nextCursor: page.nextCursor);
  }

  /// Page suivante ; après un échec, seul un « Réessayer » explicite relance (audit, M-5 / M-17).
  Future<void> loadMore({bool retry = false}) async {
    final s = state.valueOrNull;
    if (s == null || !s.hasMore || s.loadingMore || (s.pageError && !retry)) return;
    final generation = _generation;
    state = AsyncData(BimShopPage(items: s.items, nextCursor: s.nextCursor, loadingMore: true));
    try {
      final page = await ref.read(bimShopApiProvider).browse(ref.read(bimShopQueryProvider), cursor: s.nextCursor);
      if (generation != _generation) return;
      // Un article peut revenir sur la page suivante (prix changé entre deux pages) : jamais en double.
      final seen = {for (final c in s.items) c.id};
      state = AsyncData(BimShopPage(items: [...s.items, ...page.items.where((c) => seen.add(c.id))], nextCursor: page.nextCursor));
    } catch (_) {
      if (generation != _generation) return;
      state = AsyncData(BimShopPage(items: s.items, nextCursor: s.nextCursor, pageError: true));
    }
  }
}

final bimShopResultsProvider = AsyncNotifierProvider.autoDispose<BimShopController, BimShopPage>(BimShopController.new);
