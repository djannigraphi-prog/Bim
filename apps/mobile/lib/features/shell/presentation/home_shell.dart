import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_features.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/util/app_foreground.dart';
import '../../../core/widgets/brand.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/visitor_gate_sheet.dart';
import '../../bimshop/presentation/bimshop_view.dart';
import '../../lives/presentation/lives_view.dart';
import '../../messaging/data/messaging_api.dart';
import '../../messaging/presentation/messages_view.dart';
import '../../notifications/data/inbox_api.dart';
import '../../orders/presentation/order_screens.dart';
import '../../projects/presentation/parcours_view.dart';
import '../../social/presentation/feed_view.dart';
import 'bim_nav_bar.dart';

/// Barre du bas des maquettes (Q8) : Accueil · Messages · « + » (nouveau projet, Q9) · Live · BimShop ;
/// V1 (V1-1011-S) : Messages · « + » (Mon parcours) · BimShop.
/// Lot 0 : la navigation et le mode visiteur sont en place ; le contenu de chaque onglet arrive avec son lot
/// et chaque onglet l'indique clairement (« Bientôt disponible »).
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  Timer? _unreadTimer;

  /// Barre du bas cachée quand on descend, de retour quand on remonte (demande du fondateur, 19/10/2026).
  bool _navHidden = false;

  bool _onScroll(UserScrollNotification n) {
    // Seulement le défilement vertical de la page (pas les rangées horizontales : stories, filtres).
    if (n.metrics.axis != Axis.vertical) return false;
    final hide = switch (n.direction) {
      ScrollDirection.reverse => n.metrics.extentBefore > 40,
      ScrollDirection.forward => false,
      ScrollDirection.idle => _navHidden,
    };
    if (hide != _navHidden) setState(() => _navHidden = hide);
    return false;
  }

  @override
  void initState() {
    super.initState();
    // Lot 6-A : pas de notification sur le téléphone ; la pastille Messages est mise à jour régulièrement.
    _unreadTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      // App en arrière-plan : pas de lecture inutile (batterie, forfait).
      if (appInForeground && ref.read(sessionProvider) is SessionSignedIn) ref.invalidate(messagesUnreadProvider);
    });
  }

  @override
  void dispose() {
    _unreadTimer?.cancel();
    super.dispose();
  }

  /// Onglets selon les fonctionnalités ouvertes (V1-1011). Fil ouvert : barre complète à 5 onglets
  /// (Accueil · Messages · « + » · Live ou Commandes · BimShop). V1 « Projet + BimShop » (V1-1011-S) : 3 onglets,
  /// Messages · « + » (Mon parcours) · BimShop ; Commandes passent dans l'en-tête du BimShop (panier), notifications et
  /// compte dans l'en-tête de Messages.
  static List<({IconData icon, IconData active, String label, String lot, String id})> _tabsFor(AppFeatures f) => f.feed
      ? [
          (icon: Icons.home_outlined, active: Icons.home_rounded, label: 'Accueil', lot: 'Le fil d’actualité, les stories et les Reels', id: 'feed'),
          (icon: Icons.chat_bubble_outline_rounded, active: Icons.chat_bubble_rounded, label: 'Messages', lot: 'La messagerie', id: 'messages'),
          (icon: Icons.add_rounded, active: Icons.add_rounded, label: 'Nouveau projet', lot: '', id: 'new'),
          f.lives
              ? (icon: Icons.sensors_rounded, active: Icons.sensors_rounded, label: 'Live', lot: 'Les Lives', id: 'lives')
              : (icon: Icons.receipt_long_outlined, active: Icons.receipt_long_rounded, label: 'Commandes', lot: 'Tes commandes', id: 'orders'),
          (icon: Icons.shopping_bag_outlined, active: Icons.shopping_bag_rounded, label: 'BimShop', lot: 'Le BimShop', id: 'shop'),
        ]
      : [
          (icon: Icons.chat_bubble_outline_rounded, active: Icons.chat_bubble_rounded, label: 'Messages', lot: 'La messagerie', id: 'messages'),
          (icon: Icons.add_rounded, active: Icons.add_rounded, label: 'Mon parcours', lot: 'Tes projets', id: 'projects'),
          (icon: Icons.shopping_bag_outlined, active: Icons.shopping_bag_rounded, label: 'BimShop', lot: 'Le BimShop', id: 'shop'),
        ];

  bool get _visitor => ref.read(sessionProvider) is! SessionSignedIn;

  /// Onglet ouvert au départ : Mon parcours pour un compte, BimShop pour un visiteur (V1) ; l'Accueil sinon.
  int? _chosen;
  int _current(AppFeatures f, bool visitor) {
    final tabs = _tabsFor(f);
    final i = _chosen ?? (f.feed ? 0 : (visitor ? 2 : 1));
    return i.clamp(0, tabs.length - 1);
  }

  void _onTap(int i) {
    final features = ref.read(appFeaturesProvider);
    final id = _tabsFor(features)[i].id;
    if (id == 'new') {
      // « + » central = créer un nouveau projet BIM (Q9) ; réservé aux comptes.
      if (_visitor) {
        showVisitorGate(context, ref);
      } else {
        context.push('/projects/new');
      }
      return;
    }
    if ((id == 'messages' || id == 'orders' || id == 'lives') && _visitor) {
      showVisitorGate(context, ref);
      return;
    }
    setState(() {
      _chosen = i;
      _navHidden = false;
    });
  }

  /// Cloche (notifications non vues) et compte : en-tête de l'Accueil, ou de Messages en V1.
  List<Widget> _accountActions(BuildContext context, int unread) {
    final session = ref.watch(sessionProvider);
    return [
      IconButton(
        tooltip: 'Notifications',
        icon: Badge(
          isLabelVisible: unread > 0,
          label: Text(unread > 99 ? '99+' : '$unread'),
          backgroundColor: BimColors.red,
          child: const Icon(Icons.notifications_none_rounded),
        ),
        onPressed: () => _visitor ? showVisitorGate(context, ref) : context.push('/notifications'),
      ),
      IconButton(
        tooltip: session is SessionSignedIn ? 'Mon compte' : 'Se connecter',
        icon: const Icon(Icons.account_circle_outlined),
        onPressed: () => session is SessionSignedIn ? context.push('/account') : showVisitorGate(context, ref),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final features = ref.watch(appFeaturesProvider);
    final tabs = _tabsFor(features);
    final signedIn = session is SessionSignedIn;
    final current = _current(features, !signedIn);
    final tab = tabs[current];
    // Pastille de la cloche : notifications pas encore vues (lot 2, écran 17).
    final unread = signedIn ? (ref.watch(inboxUnreadProvider).valueOrNull ?? 0) : 0;
    final messagesUnread = signedIn ? ref.watch(messagesUnreadProvider).valueOrNull : null;
    final messagesBadge = (messagesUnread?.conversations ?? 0) + (messagesUnread?.requests ?? 0);
    final messagesIndex = tabs.indexWhere((t) => t.id == 'messages');
    // V1 : chaque onglet a son propre en-tête (Messages, Mon parcours, BimShop) ; l'Accueil garde le logo.
    final ownHeader = !features.feed || tab.id == 'shop';
    final Widget body = switch (tab.id) {
      'feed' => FeedView(visitor: !signedIn),
      'projects' => signedIn ? const ParcoursView() : const _VisitorProjects(),
      'orders' when signedIn => const MyOrdersView(showBack: false),
      'messages' when signedIn => SafeArea(bottom: false, child: MessagesView(headerActions: features.feed ? const [] : _accountActions(context, unread))),
      'lives' when signedIn => const LivesView(),
      'shop' => BimShopView(visitor: !signedIn),
      _ => Center(
          child: Padding(
            padding: const EdgeInsets.all(BimSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Peni(pose: PeniPose.think, size: 110),
                const SizedBox(height: BimSpacing.lg),
                Text(tab.label, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: BimSpacing.sm),
                Text('${tab.lot} arrive dans une prochaine version.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ),
    };
    return Scaffold(
      // Barre du bas flottante (maquette du 19/10/2026) : le contenu défile dessous (effet vitre).
      extendBody: true,
      appBar: ownHeader
          ? null
          : AppBar(
              centerTitle: false,
              titleSpacing: BimSpacing.screen,
              title: BimLogo(height: 36, color: Theme.of(context).brightness == Brightness.dark ? BimLogoColor.white : BimLogoColor.red),
              actions: [
                // Maquette 10 : Reels (clap), recherche, notifications.
                if (tab.id == 'feed' && features.reels)
                  IconButton(
                    key: const ValueKey('open-reels'),
                    tooltip: 'Reels',
                    icon: const Icon(Icons.movie_creation_outlined),
                    onPressed: () => context.push('/reels'),
                  ),
                IconButton(
                  tooltip: 'Rechercher',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => _visitor ? showVisitorGate(context, ref) : context.push('/search'),
                ),
                ..._accountActions(context, unread),
                const SizedBox(width: BimSpacing.sm),
              ],
            ),
      body: NotificationListener<UserScrollNotification>(onNotification: _onScroll, child: body),
      bottomNavigationBar: AnimatedSlide(
        key: const ValueKey('bim-nav-slide'),
        offset: _navHidden ? const Offset(0, 1.5) : Offset.zero,
        duration: BimDurations.fast,
        curve: Curves.easeOut,
        child: BimNavBar(
          items: [for (final t in tabs) (icon: t.icon, active: t.active, label: t.label)],
          current: current,
          centerIndex: tabs.length == 3 ? 1 : 2,
          onTap: _onTap,
          badges: {if (messagesIndex >= 0) messagesIndex: messagesBadge},
        ),
      ),
    );
  }
}

/// V1 : onglet Projets pour une personne pas encore connectée.
class _VisitorProjects extends ConsumerWidget {
  const _VisitorProjects();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
        child: Padding(
          padding: const EdgeInsets.all(BimSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Peni(pose: PeniPose.happy, size: 110),
              const SizedBox(height: BimSpacing.lg),
              Text('Quel est ton objectif ?', style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: BimSpacing.sm),
              Text(
                'Crée ton projet : Peni te propose un programme, et tu trouves sur BimShop ce qu’il te faut pour l’atteindre.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: BimSpacing.lg),
              FilledButton(onPressed: () => showVisitorGate(context, ref), child: const Text('Créer mon projet')),
            ],
          ),
        ),
      );
}
