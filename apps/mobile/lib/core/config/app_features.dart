import 'dart:io' show Platform;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';

/// V1 « Projet + BimShop » (V1-1011) : fonctionnalités ouvertes ou masquées, décidées sur le serveur (réglage
/// app.features, GET /v1/app/config). Masquée = absente de l'app ; rien n'est supprimé, la rouvrir suffit.
/// Tant que le serveur n'a pas répondu (ou hors ligne), l'app part de la V1 : jamais une fonctionnalité fermée à
/// l'écran.
class AppFeatures {
  const AppFeatures({
    required this.feed,
    required this.stories,
    required this.reels,
    required this.lives,
    required this.coins,
    required this.smsCodes,
    required this.emailCodes,
  });

  /// Fil d'actualité et publications.
  final bool feed;
  final bool stories;
  final bool reels;
  final bool lives;

  /// Pièces (achat, cadeaux, retraits).
  final bool coins;

  /// Canaux disponibles pour les codes de confirmation.
  final bool smsCodes;
  final bool emailCodes;

  static const v1 = AppFeatures(feed: false, stories: false, reels: false, lives: false, coins: false, smsCodes: false, emailCodes: true);
  static const allOpen = AppFeatures(feed: true, stories: true, reels: true, lives: true, coins: true, smsCodes: true, emailCodes: true);

  factory AppFeatures.fromJson(Map<String, dynamic> json) {
    final f = (json['features'] as Map<String, dynamic>?) ?? const {};
    final v = (json['verification'] as Map<String, dynamic>?) ?? const {};
    bool open(String k) => f[k] != false;
    return AppFeatures(
      feed: open('feed'),
      stories: open('stories'),
      reels: open('reels'),
      lives: open('lives'),
      coins: open('coins'),
      smsCodes: v['sms'] != false,
      emailCodes: v['email'] != false,
    );
  }
}

/// Valeur par défaut : la V1. Sous `flutter test`, tout reste ouvert pour que les tests des écrans masqués
/// continuent de les vérifier (les tests de la V1 fixent la valeur explicitement).
final bool _inTests = Platform.environment.containsKey('FLUTTER_TEST');
final AppFeatures defaultAppFeatures = _inTests ? AppFeatures.allOpen : AppFeatures.v1;

final appFeaturesLoader = FutureProvider<AppFeatures>((ref) async {
  if (_inTests) return defaultAppFeatures;
  try {
    final res = await ref.watch(apiClientProvider).get('/v1/app/config');
    return AppFeatures.fromJson(res);
  } on Exception {
    return defaultAppFeatures;
  }
});

/// Valeur à utiliser dans les écrans (V1 tant que le serveur n'a pas répondu).
final appFeaturesProvider = Provider<AppFeatures>((ref) => ref.watch(appFeaturesLoader).valueOrNull ?? defaultAppFeatures);
