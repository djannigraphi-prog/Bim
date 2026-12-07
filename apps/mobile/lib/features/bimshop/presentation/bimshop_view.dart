import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/bim_button.dart';
import '../../../core/widgets/brand.dart';
import '../../../core/widgets/feedback.dart';
import '../../auth/presentation/visitor_gate_sheet.dart';
import '../data/bimshop_api.dart';
import 'bimshop_widgets.dart';

/// Lot 5-C — Écran 32, onglet BimShop : recherche, rubriques, tri, articles. Visiteurs compris (lecture seule).
/// V1 (19/10/2026) : comme la maquette 32, mosaïque façon Pinterest à grandes photos ou vidéos (carré ou portrait).
/// Recherche par photo : plus tard.
class BimShopView extends ConsumerStatefulWidget {
  const BimShopView({super.key, this.visitor = false});

  final bool visitor;

  @override
  ConsumerState<BimShopView> createState() => _BimShopViewState();
}

class _BimShopViewState extends ConsumerState<BimShopView> {
  late final TextEditingController _search;
  final _searchFocus = FocusNode();

  /// V1-1011-S : la recherche ne s'affiche qu'après un toucher sur la loupe.
  late bool _searchOpen;

  /// En-tête et rubriques cachés pendant le défilement, de retour dès qu'il s'arrête.
  bool _chromeHidden = false;

  @override
  void initState() {
    super.initState();
    // Créés ici et non à la première lecture : sinon, sans recherche ouverte, le champ serait
    // créé au moment de la fermeture de l'écran, quand « ref » n'est plus utilisable.
    final q = ref.read(bimShopQueryProvider).q;
    _search = TextEditingController(text: q);
    _searchOpen = q.isNotEmpty;
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _setQuery(BimShopQuery q) => ref.read(bimShopQueryProvider.notifier).state = q;

  void _toggleSearch(BimShopQuery query) {
    setState(() => _searchOpen = !_searchOpen);
    if (_searchOpen) {
      _searchFocus.requestFocus();
    } else {
      _searchFocus.unfocus();
      if (query.q.isNotEmpty) {
        _search.clear();
        _setQuery(query.copyWith(q: ''));
      }
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    if (n.metrics.extentAfter < 600) ref.read(bimShopResultsProvider.notifier).loadMore().ignore();
    if (n is UserScrollNotification) {
      final hide = n.direction != ScrollDirection.idle && n.metrics.extentBefore > 24 && !_searchFocus.hasFocus;
      if (hide != _chromeHidden) setState(() => _chromeHidden = hide);
    }
    return false;
  }

  /// Menu ⋮ : tri, rubriques, articles mis de côté.
  Future<void> _filters(BimShopQuery query) async {
    const sorts = {'recent': 'Plus récents', 'price_asc': 'Prix croissant', 'price_desc': 'Prix décroissant'};
    final saved = widget.visitor ? 0 : (ref.read(shopFavoritesProvider).valueOrNull?.length ?? 0);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Trier', style: TextStyle(fontWeight: FontWeight.w700))),
            for (final e in sorts.entries)
              ListTile(
                key: ValueKey('sort-${e.key}'),
                title: Text(e.value),
                trailing: query.sort == e.key ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.pop(ctx, e.key),
              ),
            const Divider(),
            ListTile(
              key: const ValueKey('rubriques'),
              leading: const Icon(Icons.grid_view_rounded),
              title: const Text('Toutes les rubriques'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(ctx, 'rubriques'),
            ),
            ListTile(
              key: const ValueKey('bimshop-favorites'),
              leading: const Icon(Icons.bookmark_border_rounded),
              title: const Text('Articles mis de côté'),
              trailing: saved > 0 ? Text('$saved') : const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(ctx, 'favorites'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'rubriques') {
      await context.push('/bimshop/categories');
    } else if (choice == 'favorites') {
      widget.visitor ? await showVisitorGate(context, ref) : await context.push('/bimshop/favorites');
    } else {
      _setQuery(query.copyWith(sort: choice));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = ref.watch(bimShopQueryProvider);
    final results = ref.watch(bimShopResultsProvider);
    final rubriques = ref.watch(rubriquesProvider).valueOrNull ?? const <Rubrique>[];
    final top = MediaQuery.paddingOf(context).top;
    final headerHeight = 52.0 + (_searchOpen ? 50 : 0) + 44 + (query.categoryLabel != null && !rubriques.any((r) => r.code == query.category) ? 28 : 0);

    final header = Container(
      color: theme.scaffoldBackgroundColor,
      padding: EdgeInsets.only(top: top),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // V1-1011-S (maquette) : « BimShop » à gauche ; loupe, panier (mes commandes) et ⋮ à droite.
          SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 16),
                Expanded(child: Text('BimShop', style: theme.textTheme.headlineMedium?.copyWith(fontSize: 23, fontWeight: FontWeight.w700, letterSpacing: -0.4))),
                IconButton(
                  key: const ValueKey('bimshop-search-open'),
                  tooltip: _searchOpen ? 'Fermer la recherche' : 'Rechercher',
                  icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded, size: 21),
                  onPressed: () => _toggleSearch(query),
                ),
                IconButton(
                  key: const ValueKey('bimshop-orders'),
                  tooltip: 'Mes commandes',
                  icon: const Icon(Icons.shopping_cart_outlined, size: 21),
                  onPressed: () => widget.visitor ? showVisitorGate(context, ref) : context.push('/orders'),
                ),
                IconButton(
                  key: const ValueKey('bimshop-filter'),
                  tooltip: 'Trier et filtrer',
                  icon: const Icon(Icons.more_vert_rounded, size: 21),
                  onPressed: () => _filters(query),
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          AnimatedSize(
            duration: BimDurations.normal,
            curve: Curves.easeOutCubic,
            child: !_searchOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                    child: SizedBox(
                      height: 40,
                      child: TextField(
                        key: const ValueKey('bimshop-search'),
                        controller: _search,
                        focusNode: _searchFocus,
                        textInputAction: TextInputAction.search,
                        style: theme.textTheme.bodyMedium,
                        onSubmitted: (v) => _setQuery(query.copyWith(q: v)),
                        decoration: InputDecoration(
                          hintText: 'Produits, boutiques, catégories…',
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide(color: theme.colorScheme.onSurface, width: 1)),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: query.q.isEmpty
                              ? IconButton(
                                  key: const ValueKey('bimshop-photo-search'),
                                  tooltip: 'Rechercher avec une photo',
                                  icon: const Icon(Icons.photo_camera_outlined, size: 18),
                                  onPressed: () => showBimSnack(context, 'La recherche avec une photo arrive dans une prochaine version.'),
                                )
                              : IconButton(
                                  tooltip: 'Effacer',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () {
                                    _search.clear();
                                    _setQuery(query.copyWith(q: ''));
                                  },
                                ),
                        ),
                      ),
                    ),
                  ),
          ),
          // Rubriques en pastilles fines : « Tout », puis les rubriques (maquette : Tout · Mode · Beauté · Sport · Maison).
          SizedBox(
            height: 44,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              scrollDirection: Axis.horizontal,
              children: [
                _Pill(key: const ValueKey('rubrique-all'), label: 'Tout', selected: query.category == null, onTap: () => _setQuery(query.copyWith(clearCategory: true))),
                for (final r in rubriques)
                  _Pill(
                    key: ValueKey('rubrique-pill-${r.code}'),
                    label: r.label,
                    selected: query.category == r.code || r.children.any((c) => c.code == query.category),
                    onTap: () => _setQuery(query.copyWith(category: r.code, categoryLabel: r.label)),
                  ),
              ],
            ),
          ),
          if (query.categoryLabel != null && !rubriques.any((r) => r.code == query.category))
            SizedBox(height: 28, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(query.categoryLabel!, style: theme.textTheme.titleSmall))),
        ],
      ),
    );

    return Stack(
      children: [
        RefreshIndicator(
          edgeOffset: top + headerHeight,
          onRefresh: () async {
            ref
              ..invalidate(bimShopResultsProvider)
              ..invalidate(rubriquesProvider);
            await ref.read(bimShopResultsProvider.future);
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: ListView(
              key: const PageStorageKey('bimshop'),
              // V1-1011-S : marges de 16, 10 entre les colonnes ; le contenu commence sous l'en-tête.
              padding: EdgeInsets.fromLTRB(16, top + headerHeight, 16, BimSpacing.xxl + 64 + MediaQuery.paddingOf(context).bottom),
              children: [
                ...results.when(
                  loading: () => [const Padding(padding: EdgeInsets.all(BimSpacing.xxl), child: Center(child: CircularProgressIndicator()))],
                  error: (e, _) => [
                    const SizedBox(height: BimSpacing.xl),
                    const Peni(pose: PeniPose.sad, size: 100),
                    const SizedBox(height: BimSpacing.md),
                    Text(e is ApiException ? e.message : ApiException.unknown.message, textAlign: TextAlign.center),
                    const SizedBox(height: BimSpacing.md),
                    BimButton(label: 'Réessayer', variant: BimButtonVariant.outline, onPressed: () => ref.invalidate(bimShopResultsProvider)),
                  ],
                  data: (page) => page.items.isEmpty
                      ? [
                          const SizedBox(height: BimSpacing.xl),
                          const Peni(pose: PeniPose.think, size: 100),
                          const SizedBox(height: BimSpacing.md),
                          Text(
                            query.q.isEmpty && query.category == null ? 'Les premières boutiques arrivent bientôt sur BIM.' : 'Aucun article ne correspond pour l’instant.',
                            textAlign: TextAlign.center,
                          ),
                        ]
                      : [
                          ShopCardGrid(cards: page.items),
                          if (page.loadingMore)
                            const Padding(padding: EdgeInsets.all(BimSpacing.lg), child: Center(child: CircularProgressIndicator()))
                          else if (page.hasMore)
                            // Toujours accessible, même si la première page ne remplit pas l'écran.
                            Center(
                              child: TextButton(
                                key: const ValueKey('bimshop-more'),
                                onPressed: () => ref.read(bimShopResultsProvider.notifier).loadMore(retry: true),
                                child: Text(page.pageError ? 'Réessayer' : 'Voir plus'),
                              ),
                            ),
                        ],
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: AnimatedSlide(
            duration: BimDurations.normal,
            curve: Curves.easeOutCubic,
            offset: _chromeHidden ? const Offset(0, -1) : Offset.zero,
            child: AnimatedOpacity(duration: BimDurations.normal, opacity: _chromeHidden ? 0 : 1, child: header),
          ),
        ),
      ],
    );
  }
}

/// Pastille de rubrique (V1-1011-S) : fine et discrète ; foncée si choisie.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? scheme.onSurface : scheme.surfaceContainerHighest,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              child: Center(
                child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: selected ? scheme.surface : scheme.onSurface)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RubriquesScreen extends ConsumerWidget {
  const RubriquesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(rubriquesProvider);
    void pick(String code, String label) {
      ref.read(bimShopQueryProvider.notifier).state = ref.read(bimShopQueryProvider).copyWith(category: code, categoryLabel: label);
      context.canPop() ? context.pop() : context.go('/home');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Rubriques')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : ApiException.unknown.message)),
        data: (items) => ListView(
          padding: const EdgeInsets.symmetric(vertical: BimSpacing.sm),
          children: [
            for (final r in items)
              r.children.isEmpty
                  ? ListTile(
                      title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      trailing: Text('${r.products}'),
                      onTap: () => pick(r.code, r.label),
                    )
                  : ExpansionTile(
                      key: ValueKey('rubrique-${r.code}'),
                      title: Text(r.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(r.products == 0 ? 'Aucun article pour l’instant' : '${r.products} article${r.products > 1 ? 's' : ''}'),
                      children: [
                        ListTile(title: Text('Tout « ${r.label} »'), onTap: () => pick(r.code, r.label)),
                        for (final c in r.children) ListTile(title: Text(c.label), trailing: Text('${c.products}'), onTap: () => pick(c.code, '${r.label} · ${c.label}')),
                      ],
                    ),
          ],
        ),
      ),
    );
  }
}
