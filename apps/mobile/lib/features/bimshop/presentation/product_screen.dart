import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/bim_button.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/step_header.dart';
import '../../../core/widgets/certified_badge.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/visitor_gate_sheet.dart';
import '../../messaging/presentation/messages_view.dart' show openShopConversation;
import '../../orders/data/orders_api.dart';
import '../../orders/presentation/checkout_screen.dart';
import '../../orders/presentation/order_screens.dart' show stars;
import '../data/bimshop_api.dart';
import '../../social/presentation/moderation_sheets.dart';
import 'bimshop_widgets.dart';
import 'card_menu.dart';
import 'product_comments.dart';
import 'share_sheet.dart' show shareOrigin;

final _productStateProvider = FutureProvider.autoDispose.family<({bool favorite, bool followingShop, bool recommended}), String>((ref, id) => ref.watch(bimShopApiProvider).productState(id));

/// Lot 5-C — Écran 34, fiche article : photos, prix (prix barré), tailles disponibles, boutique, autres articles.
/// Lot 7-B : « Commander » ouvre le récapitulatif (mode, frais calculés par le serveur) ; aucun paiement dans l'app.
class ShopProductScreen extends ConsumerStatefulWidget {
  const ShopProductScreen({super.key, required this.productId});

  final String productId;

  @override
  ConsumerState<ShopProductScreen> createState() => _ShopProductScreenState();
}

class _ShopProductScreenState extends ConsumerState<ShopProductScreen> {
  String? _variant;
  int _photo = 0;
  bool? _favorite;
  bool? _recommended;
  ShopCounts? _counts;
  int _likesDelta = 0;

  bool get _signedIn => ref.read(sessionProvider) is SessionSignedIn;

  /// Espace boutique actif : on n'écrit pas à une boutique en son nom (la messagerie cliente est dans l'espace utilisateur).
  bool get _merchantSpace => switch (ref.read(sessionProvider)) {
        SessionSignedIn(:final me) => me.activeSpaceType == 'merchant',
        _ => false,
      };

  Future<void> _toggleFavorite(bool current) async {
    if (!_signedIn) {
      await showVisitorGate(context, ref);
      return;
    }
    setState(() {
      _favorite = !current;
      _likesDelta += current ? -1 : 1;
    });
    try {
      await ref.read(bimShopApiProvider).setFavorite(widget.productId, !current);
      if (mounted) ref.invalidate(shopFavoritesProvider);
      if (mounted) showBimSnack(context, current ? 'Retiré de tes articles mis de côté' : 'Mis de côté');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _favorite = current;
          _likesDelta += current ? 1 : -1;
        });
        showApiError(context, e);
      }
    }
  }

  /// V1 : recommander l'article (pouce) ; les compteurs viennent du serveur.
  Future<void> _toggleRecommend(bool current) async {
    if (!_signedIn) {
      await showVisitorGate(context, ref);
      return;
    }
    setState(() => _recommended = !current);
    try {
      final counts = await ref.read(bimShopApiProvider).setRecommendation(widget.productId, !current);
      if (!mounted) return;
      setState(() {
        _counts = counts;
        _likesDelta = 0;
      });
      showBimSnack(context, current ? 'Recommandation retirée' : 'Merci pour ta recommandation');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _recommended = current);
        showApiError(context, e);
      }
    }
  }

  /// V1-1011-S — Menu ⋮ de la fiche : télécharger la photo affichée (avec filigrane BIM), signaler la publication.
  Future<void> _menu(ShopProduct p, Rect? origin) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (p.downloadAllowed)
              ListTile(
                key: const ValueKey('product-menu-download'),
                leading: const Icon(Icons.download_rounded),
                title: const Text('Télécharger la photo'),
                subtitle: const Text('Avec le filigrane BIM et le nom de la boutique'),
                onTap: () => Navigator.pop(ctx, 'download'),
              ),
            ListTile(
              key: const ValueKey('product-menu-report'),
              leading: Icon(Icons.flag_outlined, color: Theme.of(ctx).colorScheme.error),
              title: Text('Signaler la publication', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
              onTap: () => Navigator.pop(ctx, 'report'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'download') {
      await downloadShopPhoto(context, ref, p.id, position: _photo, origin: origin);
    } else if (ref.read(sessionProvider) is! SessionSignedIn) {
      await showVisitorGate(context, ref);
    } else {
      await showReportContentSheet(context, ref, targetType: 'product', targetId: p.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(shopProductProvider(widget.productId));
    final signedIn = ref.watch(sessionProvider) is SessionSignedIn;
    final state = signedIn ? ref.watch(_productStateProvider(widget.productId)).valueOrNull : null;
    final favorite = _favorite ?? state?.favorite ?? false;
    return Scaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(BimSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Peni(pose: PeniPose.sad, size: 100),
                  const SizedBox(height: BimSpacing.md),
                  Text(e is ApiException ? e.message : ApiException.unknown.message, textAlign: TextAlign.center),
                  const SizedBox(height: BimSpacing.md),
                  const BimBackButton(),
                ],
              ),
            ),
          ),
          data: (p) => _body(context, p, favorite, _recommended ?? state?.recommended ?? false),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, ShopProduct p, bool favorite, bool recommended) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = _counts ?? p.counts;
    final counts = base.copyWith(likes: (base.likes + _likesDelta).clamp(0, 1 << 31));
    final needsVariant = p.kind != 'service' && p.variants.length > 1;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Stack(
                children: [
                  AspectRatio(
                    // V1 : photos carrées ou portrait, affichées dans leur forme (comme dans la mosaïque).
                    aspectRatio: p.photoAspect,
                    child: p.photos.isEmpty
                        ? ColoredBox(color: scheme.surfaceContainerHighest, child: const Icon(Icons.image_outlined, size: 48))
                        : PageView(
                            onPageChanged: (i) => setState(() => _photo = i),
                            children: [
                              for (final url in p.photos)
                                url == null
                                    ? ColoredBox(color: scheme.surfaceContainerHighest, child: const Icon(Icons.image_outlined, size: 48))
                                    : Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined)),
                            ],
                          ),
                  ),
                  const Positioned(
                    left: BimSpacing.sm,
                    top: BimSpacing.sm,
                    child: BimBackButton(),
                  ),
                  Positioned(
                    right: BimSpacing.sm,
                    top: BimSpacing.sm,
                    // Le bouton garde sa taille de toucher (48 px) : un cercle de 40 px le masquait.
                    // Maquette 34 : bouton carré arrondi, comme le retour.
                    child: Row(
                      children: [
                        Material(
                          color: scheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: IconButton(
                            key: const ValueKey('favorite'),
                            tooltip: favorite ? 'Retirer des articles mis de côté' : 'Mettre de côté',
                            icon: Icon(favorite ? Icons.favorite : Icons.favorite_border, color: favorite ? BimColors.red : null),
                            onPressed: () => _toggleFavorite(favorite),
                          ),
                        ),
                        const SizedBox(width: BimSpacing.xs),
                        // V1-1011-S : menu ⋮ (télécharger la photo avec filigrane, signaler).
                        Material(
                          color: scheme.surfaceContainerLow,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: Builder(
                            builder: (button) => IconButton(
                              key: const ValueKey('product-menu'),
                              tooltip: 'Plus d’options',
                              icon: const Icon(Icons.more_horiz_rounded),
                              onPressed: () => _menu(p, shareOrigin(button)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (p.video?.url != null)
                    Positioned(
                      right: BimSpacing.md,
                      bottom: BimSpacing.md,
                      child: FilledButton.icon(
                        key: const ValueKey('product-video'),
                        style: FilledButton.styleFrom(backgroundColor: const Color(0xCC000000), foregroundColor: Colors.white),
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => _VideoScreen(url: p.video!.url!))),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Vidéo'),
                      ),
                    ),
                  if (p.photos.length > 1)
                    Positioned(
                      bottom: BimSpacing.sm,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 0; i < p.photos.length; i++)
                            Container(
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: i == _photo ? BimColors.red : Colors.white70),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(BimSpacing.screen),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (p.categoryLabel != null) Text(p.categoryLabel!, style: theme.textTheme.bodySmall),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(p.title, style: theme.textTheme.headlineMedium?.copyWith(fontSize: 20))),
                        // Maquette 34 : remise en pourcentage.
                        if (p.compareAtFcfa != null)
                          Container(
                            key: const ValueKey('product-discount'),
                            margin: const EdgeInsets.only(left: BimSpacing.sm, top: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: BimColors.red, borderRadius: BorderRadius.circular(BimRadius.chip)),
                            child: Text('– ${(100 - p.priceFcfa * 100 / p.compareAtFcfa!).round()} %', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                    if (p.reference.isNotEmpty) Text('Réf. ${p.reference}', key: const ValueKey('product-reference'), style: theme.textTheme.bodySmall),
                    const SizedBox(height: BimSpacing.xs),
                    Wrap(
                      spacing: BimSpacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(formatPriceF(p.priceFcfa), key: const ValueKey('product-price'), style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22, fontWeight: FontWeight.w800)),
                        if (p.compareAtFcfa != null) Text(formatPriceF(p.compareAtFcfa!), style: theme.textTheme.bodyLarge?.copyWith(decoration: TextDecoration.lineThrough, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                    const SizedBox(height: BimSpacing.sm),
                    // V1 (maquette 34) : recommandations, j'aime, avis ; jamais de note moyenne (A17).
                    Wrap(
                      spacing: BimSpacing.lg,
                      runSpacing: BimSpacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        InkWell(
                          key: const ValueKey('product-recommend'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _toggleRecommend(recommended),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(recommended ? Icons.thumb_up : Icons.thumb_up_outlined, size: 22),
                                const SizedBox(width: 6),
                                Text('${shopCount(counts.recommendations)} recommandation${counts.recommendations > 1 ? 's' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                        Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.favorite, size: 22, color: BimColors.red), const SizedBox(width: 6), Text(shopCount(counts.likes), key: const ValueKey('product-likes'), style: const TextStyle(fontWeight: FontWeight.w600))]),
                        Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.chat_bubble_outline_rounded, size: 22), const SizedBox(width: 6), Text('${shopCount(counts.reviews)} avis', style: const TextStyle(fontWeight: FontWeight.w600))]),
                      ],
                    ),
                    const SizedBox(height: BimSpacing.xs),
                    Text(
                      p.kind == 'service'
                          ? (p.durationMinutes == null ? 'Prestation' : 'Prestation · ${_duration(p.durationMinutes!)}')
                          : (p.available ? 'Disponible' : 'Épuisé pour le moment'),
                      style: TextStyle(color: p.available ? BimColors.success : BimColors.red, fontWeight: FontWeight.w600),
                    ),
                    if (needsVariant) ...[
                      const SizedBox(height: BimSpacing.lg),
                      Text('Taille ou modèle', style: theme.textTheme.titleMedium),
                      const SizedBox(height: BimSpacing.sm),
                      Wrap(
                        spacing: BimSpacing.sm,
                        runSpacing: BimSpacing.sm,
                        children: [
                          for (final v in p.variants)
                            // Maquette 34 : pastilles arrondies, la taille choisie en noir.
                            ChoiceChip(
                              label: Text(v.label, style: TextStyle(decoration: v.available ? null : TextDecoration.lineThrough, fontWeight: FontWeight.w600, color: _variant == v.id ? scheme.surface : null)),
                              selected: _variant == v.id,
                              showCheckmark: false,
                              selectedColor: scheme.onSurface,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              side: BorderSide(color: scheme.outline, width: 1.5),
                              onSelected: v.available ? (_) => setState(() => _variant = v.id) : null,
                            ),
                        ],
                      ),
                    ],
                    if ((p.description ?? '').isNotEmpty) ...[
                      const SizedBox(height: BimSpacing.lg),
                      Text(p.description!, style: theme.textTheme.bodyLarge),
                    ],
                    const SizedBox(height: BimSpacing.lg),
                    InkWell(
                      key: const ValueKey('product-shop'),
                      borderRadius: BorderRadius.circular(BimRadius.card),
                      onTap: () => context.push('/bimshop/shops/${p.shop.slug}'),
                      child: Container(
                        padding: const EdgeInsets.all(BimSpacing.md),
                        decoration: BoxDecoration(color: scheme.surfaceContainerLow, borderRadius: BorderRadius.circular(BimRadius.card)),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: BimColors.redSoft,
                              foregroundImage: p.shop.logoUrl == null ? null : NetworkImage(p.shop.logoUrl!),
                              child: const Icon(Icons.storefront_outlined, color: BimColors.red),
                            ),
                            const SizedBox(width: BimSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(child: Text(p.shop.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                                      if (p.shop.certified) const Padding(padding: EdgeInsets.only(left: 4), child: CertifiedBadge()),
                                    ],
                                  ),
                                  // V1-1910-C : étoiles grises de la boutique (jamais de l'article) ; une boutique Premium a son badge à la place.
                                  if (!p.shop.certified && p.shop.rating != null) ShopStars(rating: p.shop.rating!),
                                  if (p.shop.place.isNotEmpty) Text(p.shop.place, style: theme.textTheme.bodySmall),
                                ],
                              ),
                            ),
                            // Maquette 34 : « Contacter » la boutique à propos de cet article (6-B).
                            if (!_merchantSpace)
                              OutlinedButton(
                                key: const ValueKey('product-chat'),
                                style: OutlinedButton.styleFrom(backgroundColor: scheme.surfaceContainerLow, side: BorderSide(color: scheme.outline), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                                onPressed: () => _signedIn ? openShopConversation(context, ref, p.shop.slug, productId: p.id) : showVisitorGate(context, ref),
                                child: const Text('Contacter'),
                              )
                            else
                              const Icon(Icons.chevron_right),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: BimSpacing.md),
                    // Maquette 34 : rappel du paiement (aucun paiement dans l'app avant la remise).
                    Row(
                      children: [
                        const Icon(Icons.local_shipping_outlined, color: BimColors.success, size: 22),
                        const SizedBox(width: BimSpacing.sm),
                        Expanded(child: Text(p.kind == 'service' ? 'Paiement sur place, après la prestation' : 'Livraison ou retrait · paiement à la réception', key: const ValueKey('product-delivery'), style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface))),
                      ],
                    ),
                    // 7-H : avis des clients (notes individuelles ; aucune moyenne d'article, A17).
                    _Reviews(productId: p.id),
                    const SizedBox(height: BimSpacing.lg),
                    ProductComments(productId: p.id, shopSlug: p.shop.slug),
                    if (p.moreFromShop.isNotEmpty) ...[
                      const SizedBox(height: BimSpacing.xl),
                      Text('Du même marchand', style: theme.textTheme.titleMedium),
                      const SizedBox(height: BimSpacing.sm),
                      ShopCardGrid(cards: p.moreFromShop, showShop: false),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(BimSpacing.screen, BimSpacing.sm, BimSpacing.screen, BimSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: BimButton(
                  key: const ValueKey('order'),
                  label: p.kind == 'service' ? 'Réserver' : 'Commander',
                  onPressed: p.available ? () => _order(p) : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _order(ShopProduct p) async {
    if (!_signedIn) {
      await showVisitorGate(context, ref);
      return;
    }
    if (_merchantSpace) {
      showBimSnack(context, 'Passe dans ton espace personnel pour commander.');
      return;
    }
    final available = p.variants.where((v) => v.available).toList();
    final variant = p.variants.length == 1 ? p.variants.first : p.variants.where((v) => v.id == _variant).firstOrNull;
    if (variant == null || !variant.available || available.isEmpty) {
      showBimSnack(context, 'Choisis d’abord la taille ou le modèle.');
      return;
    }
    await context.push(
      '/orders/checkout',
      extra: CheckoutArgs(
        shopId: p.shop.id,
        shopName: p.shop.name,
        lines: [CheckoutLine(line: OrderLine(productId: p.id, variantId: variant.id, quantity: 1), title: p.title, variantLabel: variant.label, unitPriceFcfa: p.priceFcfa)],
      ),
    );
  }

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h h' : '$h h ${m.toString().padLeft(2, '0')}';
  }
}

class _Reviews extends ConsumerWidget {
  const _Reviews({required this.productId});
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final items = ref.watch(productReviewsProvider(productId)).valueOrNull ?? const <PublicReview>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('product-reviews'),
      padding: const EdgeInsets.only(top: BimSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Avis des clients (${items.length})', style: theme.textTheme.titleMedium),
          for (final r in items.take(5))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${stars(r.rating)}  ${r.authorName}'),
              subtitle: Text([if (r.comment != null) r.comment!, if (!r.aboutCurrentVersion) 'Concerne une version précédente de la fiche'].join('\n')),
            ),
        ],
      ),
    );
  }
}

/// V1 — Vidéo d'un article en plein écran (bouton « Vidéo » de la maquette 34), avec le son.
class _VideoScreen extends StatefulWidget {
  const _VideoScreen({required this.url});
  final String url;

  @override
  State<_VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<_VideoScreen> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await _c.initialize();
      await _c.setLooping(true);
      await _c.play();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Vidéo')),
        body: Center(
          child: _failed
              ? const Text('Vidéo indisponible pour le moment.', style: TextStyle(color: Colors.white))
              : !_c.value.isInitialized
                  ? const CircularProgressIndicator()
                  : GestureDetector(
                      onTap: () => setState(() => _c.value.isPlaying ? _c.pause() : _c.play()),
                      child: AspectRatio(aspectRatio: _c.value.aspectRatio, child: VideoPlayer(_c)),
                    ),
        ),
      );
}
