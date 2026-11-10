import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

/// Un onglet de la barre du bas.
typedef BimNavItem = ({IconData icon, IconData active, String label});

/// Barre du bas (maquette validée par le fondateur le 19/10/2026) : une pilule fine qui flotte au-dessus du contenu,
/// icônes sans texte (le nom de l'onglet reste lu par le lecteur d'écran et affiché en info-bulle), l'onglet actif dans
/// une pastille légère, le « + » en petit rond rouge. En mode nuit : transparente, effet vitre (flou du contenu dessous).
class BimNavBar extends StatelessWidget {
  const BimNavBar({super.key, required this.items, required this.current, required this.onTap, this.centerIndex = 2, this.badges = const {}});

  final List<BimNavItem> items;
  final int current;
  final int centerIndex;
  final ValueChanged<int> onTap;

  /// Pastille rouge par onglet (messages non lus).
  final Map<int, int> badges;

  static const height = 54.0;

  /// V1 (10/11/2026, V1-1011-S) : barre courte à 3 onglets, centrée, très discrète ; le « + » central est une simple
  /// icône, sans cercle rouge.
  static const compactHeight = 44.0;
  static const compactWidth = 196.0;

  @override
  Widget build(BuildContext context) {
    if (items.length <= 3) return _compact(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Effet vitre jour et nuit (demande du fondateur, 07/11/2026) : barre transparente, contenu flouté derrière.
    final bar = dark ? const Color(0x853A3A3E) : const Color(0xB8FFFFFF);
    final border = dark ? const Color(0x1AFFFFFF) : const Color(0x0F101116);
    final icon = dark ? const Color(0xFFE6E6EA) : BimColors.grey800;
    final activeColor = dark ? const Color(0xFFFF4D6A) : BimColors.red;
    final activeBg = dark ? const Color(0x1AFFFFFF) : const Color(0x17F20D3A);
    final radius = BorderRadius.circular(height / 2);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [BoxShadow(color: dark ? const Color(0x59000000) : const Color(0x1A101116), blurRadius: 20, offset: const Offset(0, 6))],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              enabled: true,
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                key: const ValueKey('bim-nav'),
                height: height,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(color: bar, borderRadius: radius, border: Border.all(color: border, width: BimStroke.hairline)),
                // Petit écran (320 px) : les pastilles se resserrent au lieu de déborder.
                child: LayoutBuilder(
                  builder: (context, box) {
                    final itemWidth = ((box.maxWidth - 40) / (items.length - 1)).clamp(36.0, 58.0);
                    return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      i == centerIndex
                          ? _NavButton(
                              key: ValueKey('nav-$i'),
                              label: items[i].label,
                              selected: false,
                              onTap: () => onTap(i),
                              child: Container(
                                // Bouton rouge rond et discret (proposition : 3/4 de la hauteur de la barre).
                                width: 40,
                                height: 40,
                                decoration: const BoxDecoration(color: BimColors.red, shape: BoxShape.circle),
                                child: Icon(items[i].icon, size: 20, color: BimColors.white),
                              ),
                            )
                          : _NavButton(
                              key: ValueKey('nav-$i'),
                              label: items[i].label,
                              selected: i == current,
                              onTap: () => onTap(i),
                              child: AnimatedContainer(
                                duration: BimDurations.fast,
                                width: itemWidth,
                                height: 38,
                                decoration: BoxDecoration(color: i == current ? activeBg : Colors.transparent, borderRadius: BorderRadius.circular(19)),
                                child: Badge(
                                  isLabelVisible: (badges[i] ?? 0) > 0,
                                  label: Text((badges[i] ?? 0) > 99 ? '99+' : '${badges[i] ?? 0}'),
                                  backgroundColor: BimColors.red,
                                  alignment: const AlignmentDirectional(0.55, -0.75),
                                  child: Center(
                                    child: Icon(i == current ? items[i].active : items[i].icon, size: 21, color: i == current ? activeColor : icon),
                                  ),
                                ),
                              ),
                            ),
                  ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension on BimNavBar {
  Widget _compact(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bar = dark ? const Color(0x9E2C2C30) : const Color(0xA8FFFFFF);
    final border = dark ? const Color(0x1AFFFFFF) : const Color(0x12101116);
    final icon = dark ? const Color(0xFFE6E6EA) : BimColors.grey800;
    final activeColor = dark ? const Color(0xFFFF4D6A) : BimColors.red;
    const radius = BorderRadius.all(Radius.circular(BimNavBar.compactHeight / 2));
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 20),
      child: Center(
        heightFactor: 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            boxShadow: [BoxShadow(color: dark ? const Color(0x4D000000) : const Color(0x14101116), blurRadius: 18, offset: const Offset(0, 5))],
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                key: const ValueKey('bim-nav'),
                width: BimNavBar.compactWidth,
                height: BimNavBar.compactHeight,
                decoration: BoxDecoration(color: bar, borderRadius: radius, border: Border.all(color: border, width: BimStroke.hairline)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      _NavButton(
                        key: ValueKey('nav-$i'),
                        label: items[i].label,
                        selected: i == current,
                        onTap: () => onTap(i),
                        child: SizedBox(
                          width: 52,
                          height: BimNavBar.compactHeight,
                          child: Badge(
                            isLabelVisible: (badges[i] ?? 0) > 0,
                            label: Text((badges[i] ?? 0) > 99 ? '99+' : '${badges[i] ?? 0}'),
                            backgroundColor: BimColors.red,
                            alignment: const AlignmentDirectional(0.5, -0.6),
                            child: Center(
                              child: Icon(
                                i == current ? items[i].active : items[i].icon,
                                // Le « + » est un peu plus grand pour rester repérable sans cercle.
                                size: i == centerIndex ? 25 : 20,
                                color: i == current ? activeColor : icon,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({super.key, required this.label, required this.selected, required this.onTap, required this.child});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          excludeSemantics: true,
          child: InkWell(customBorder: const StadiumBorder(), onTap: onTap, child: child),
        ),
      );
}
