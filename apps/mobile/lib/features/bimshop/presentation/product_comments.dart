import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/util/date_fr.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/visitor_gate_sheet.dart';
import '../data/bimshop_api.dart';

final _ownShopProvider = FutureProvider.autoDispose.family<bool, String>((ref, slug) async {
  if (ref.watch(sessionProvider) is! SessionSignedIn) return false;
  return (await ref.watch(bimShopApiProvider).shopState(slug)).own;
});

/// V1-1011-S (décision du fondateur) — Commentaires sous une publication du BimShop. Un commentaire ne se supprime
/// pas. La boutique peut en signaler un : il est masqué en attendant la vérification de l'équipe BIM, qui le supprime
/// ou le maintient (il peut prévenir d'une arnaque ou d'un produit dangereux).
class ProductComments extends ConsumerStatefulWidget {
  const ProductComments({super.key, required this.productId, required this.shopSlug});

  final String productId;
  final String shopSlug;

  @override
  ConsumerState<ProductComments> createState() => _ProductCommentsState();
}

class _ProductCommentsState extends ConsumerState<ProductComments> {
  final _text = TextEditingController();
  bool _sending = false;
  bool _all = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (ref.read(sessionProvider) is! SessionSignedIn) {
      await showVisitorGate(context, ref);
      return;
    }
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(bimShopApiProvider).addComment(widget.productId, text);
      _text.clear();
      ref.invalidate(shopCommentsProvider(widget.productId));
      if (mounted) FocusScope.of(context).unfocus();
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _report(ShopComment c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Signaler ce commentaire ?'),
        content: const Text('Il sera masqué tout de suite. L’équipe BIM vérifiera ce qu’il dit, puis le supprimera ou le remettra en ligne.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(key: const ValueKey('comment-report-confirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Signaler')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(bimShopApiProvider).reportComment(c.id);
      ref.invalidate(shopCommentsProvider(widget.productId));
      if (mounted) showBimSnack(context, 'Commentaire masqué. L’équipe BIM va le vérifier.');
    } on ApiException catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final async = ref.watch(shopCommentsProvider(widget.productId));
    final own = ref.watch(_ownShopProvider(widget.shopSlug)).valueOrNull ?? false;
    // Erreur de chargement : la fiche reste utilisable, la section se fait discrète.
    final items = async.valueOrNull?.items ?? const <ShopComment>[];
    final shown = _all ? items : items.take(3).toList();
    return Column(
      key: const ValueKey('product-comments'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(items.isEmpty ? 'Commentaires' : 'Commentaires (${items.length}${async.valueOrNull?.nextCursor != null ? '+' : ''})', style: theme.textTheme.titleMedium),
        const SizedBox(height: BimSpacing.sm),
        if (async.isLoading && items.isEmpty) const LinearProgressIndicator(minHeight: 2),
        if (!async.isLoading && items.isEmpty) Text('Sois la première personne à commenter.', style: theme.textTheme.bodySmall),
        for (final c in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: BimSpacing.sm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '${c.fullName.isEmpty ? '@${c.username}' : c.fullName}  ', style: const TextStyle(fontWeight: FontWeight.w600)),
                        TextSpan(text: c.text),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: BimSpacing.sm),
                Text(chatDayLabel(c.createdAt.toLocal()), style: theme.textTheme.bodySmall),
                if (c.reviewed)
                  Tooltip(message: 'Vérifié par l’équipe BIM', child: Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.verified_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant))),
                if (own && !c.reviewed)
                  SizedBox(
                    width: 32,
                    height: 24,
                    child: IconButton(
                      key: ValueKey('comment-report-${c.id}'),
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      tooltip: 'Signaler ce commentaire',
                      icon: const Icon(Icons.flag_outlined),
                      onPressed: () => _report(c),
                    ),
                  ),
              ],
            ),
          ),
        if (!_all && items.length > 3) TextButton(onPressed: () => setState(() => _all = true), child: Text('Voir les ${items.length} commentaires')),
        const SizedBox(height: BimSpacing.xs),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('comment-input'),
                controller: _text,
                maxLength: 500,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(hintText: 'Ajouter un commentaire…', counterText: '', isDense: true),
              ),
            ),
            IconButton(
              key: const ValueKey('comment-send'),
              tooltip: 'Publier le commentaire',
              icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded, color: BimColors.red),
              onPressed: _sending ? null : _send,
            ),
          ],
        ),
        Text('Un commentaire ne peut pas être supprimé : reste correct et précis.', style: theme.textTheme.bodySmall),
      ],
    );
  }
}
