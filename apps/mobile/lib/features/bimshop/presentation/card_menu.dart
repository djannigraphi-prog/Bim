import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/visitor_gate_sheet.dart';
import '../../social/presentation/moderation_sheets.dart';
import '../data/bimshop_api.dart';
import 'share_sheet.dart';

/// Enregistrement d'une photo téléchargée : la feuille du téléphone (« Enregistrer l'image », « Enregistrer dans
/// Fichiers »…) ; remplaçable dans les tests.
final savePhotoProvider = Provider<Future<void> Function(List<int> bytes, String name, Rect? origin)>(
  (ref) => (bytes, name, origin) async {
    await SharePlus.instance.share(
      ShareParams(files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: 'image/jpeg', name: name)], fileNameOverrides: [name], sharePositionOrigin: origin),
    );
  },
);

/// V1-1011-S — Télécharger une photo du BimShop : toujours la version avec le filigrane BIM (symbole B et nom de la
/// boutique), préparée par le serveur. Les vidéos ne se téléchargent pas en V1 (décision du fondateur).
Future<void> downloadShopPhoto(BuildContext context, WidgetRef ref, String productId, {int position = 0, Rect? origin}) async {
  showBimSnack(context, 'Préparation de la photo…');
  try {
    final bytes = await ref.read(bimShopApiProvider).downloadPhoto(productId, position: position);
    if (bytes.isEmpty) throw ApiException.unknown;
    await ref.read(savePhotoProvider)(bytes, 'BIM-$productId-${position + 1}.jpg', origin);
  } on ApiException catch (e) {
    if (context.mounted) showApiError(context, e);
  } catch (_) {
    if (context.mounted) showBimSnack(context, 'La photo n’a pas pu être téléchargée. Réessaie.');
  }
}

/// Menu ⋯ d'une publication de la mosaïque : télécharger la photo, partager, voir la boutique, signaler.
Future<void> showShopCardMenu(BuildContext context, WidgetRef ref, ShopCard card) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (card.imageUrl != null)
            ListTile(
              key: const ValueKey('card-menu-download'),
              leading: const Icon(Icons.download_rounded),
              title: const Text('Télécharger la photo'),
              subtitle: const Text('Avec le filigrane BIM et le nom de la boutique'),
              onTap: () => Navigator.pop(ctx, 'download'),
            ),
          ListTile(key: const ValueKey('card-menu-share'), leading: const Icon(Icons.ios_share_rounded), title: const Text('Partager'), onTap: () => Navigator.pop(ctx, 'share')),
          ListTile(key: const ValueKey('card-menu-shop'), leading: const Icon(Icons.storefront_outlined), title: Text('Voir la boutique ${card.shop.name}'), onTap: () => Navigator.pop(ctx, 'shop')),
          ListTile(
            key: const ValueKey('card-menu-report'),
            leading: Icon(Icons.flag_outlined, color: Theme.of(ctx).colorScheme.error),
            title: Text('Signaler la publication', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
            onTap: () => Navigator.pop(ctx, 'report'),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'download':
      await downloadShopPhoto(context, ref, card.id);
    case 'share':
      await showShareProductSheet(context, ref, card);
    case 'shop':
      await context.push('/bimshop/shops/${card.shop.slug}');
    case 'report':
      if (ref.read(sessionProvider) is! SessionSignedIn) {
        await showVisitorGate(context, ref);
        return;
      }
      await showReportContentSheet(context, ref, targetType: 'product', targetId: card.id);
  }
}
