import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/brand.dart';
import '../application/projects_providers.dart';
import '../application/stages.dart';
import '../data/projects_models.dart';

/// V1-1011-P — Parcours en étapes, façon carte de jeu : le début en bas, la fin (coffre BIM) en haut, Peni sur
/// l'étape en cours. Dans « Mon parcours », un aperçu ([JourneyPreview]) ; un toucher ouvre la carte complète en
/// perspective ([JourneyScreen]), qu'on fait défiler vers le bas (début) ou le haut (fin). Chaque étape se touche :
/// elle ouvre l'écran de l'étape (journées faites, aujourd'hui, journées à venir).

/// Espace vertical entre deux étapes.
const _spacing = 132.0;
const _bottomPad = 96.0;
const _topPad = 190.0;

double _mapHeight(int count) => _bottomPad + _spacing * math.max(0, count - 1) + _topPad;

/// Position horizontale (0 à 1) de l'étape [i] : chemin en zigzag doux.
double _xOf(int i) => 0.5 + 0.28 * math.sin(i * 1.15 - 0.9);

/// Centre de l'étape [i] dans une carte de [count] étapes, largeur [w].
Offset _centerOf(int i, int count, double w) => Offset(_xOf(i) * w, _mapHeight(count) - _bottomPad - i * _spacing);

class JourneyMap extends StatelessWidget {
  const JourneyMap({super.key, required this.stages, required this.width, this.onStage, this.peniBob});

  final List<ProjectStage> stages;
  final double width;
  final ValueChanged<ProjectStage>? onStage;
  final Animation<double>? peniBob;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final count = stages.length;
    final height = _mapHeight(count);
    final current = currentStage(stages);
    final chestAt = count == 0 ? Offset(width / 2, height - _bottomPad) : _centerOf(count - 1, count, width) - const Offset(0, 96);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: CustomPaint(painter: _PathPainter(stages: stages, dark: dark))),
          // Coffre BIM au bout du parcours.
          Positioned(
            left: chestAt.dx - 34,
            top: chestAt.dy - 34,
            child: Semantics(
              label: 'Coffre de fin de parcours',
              child: Opacity(
                opacity: stages.isNotEmpty && stages.last.state == StageState.done ? 1 : 0.85,
                child: SvgPicture.asset('assets/gifts/gift_chest_l.svg', width: 68, height: 68),
              ),
            ),
          ),
          for (final s in stages)
            Builder(builder: (context) {
              final c = _centerOf(s.number - 1, count, width);
              return Positioned(
                left: c.dx - JourneyNode.width / 2,
                top: c.dy - JourneyNode.height / 2,
                child: JourneyNode(key: ValueKey('stage-${s.number}'), stage: s, onTap: onStage == null ? null : () => onStage!(s)),
              );
            }),
          if (current != null)
            Builder(builder: (context) {
              final c = _centerOf(current.number - 1, count, width);
              final peni = Peni(pose: current.state == StageState.done ? PeniPose.cheer : PeniPose.happy, size: 74);
              return Positioned(
                left: c.dx - 37,
                top: c.dy - 104,
                child: IgnorePointer(
                  child: peniBob == null
                      ? peni
                      : AnimatedBuilder(
                          animation: peniBob!,
                          builder: (_, child) => Transform.translate(offset: Offset(0, -6 * peniBob!.value), child: child),
                          child: peni,
                        ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Une étape en relief : un disque épais (dessus clair, tranche foncée), son numéro, ses étoiles ou un cadenas.
class JourneyNode extends StatelessWidget {
  const JourneyNode({super.key, required this.stage, this.onTap});

  static const width = 84.0;
  static const height = 64.0;

  final ProjectStage stage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final s = stage;
    final (top, side, ink) = switch (s.state) {
      StageState.done => (const Color(0xFFFF3B5C), const Color(0xFFB80A2C), BimColors.white),
      StageState.current => (const Color(0xFFFF2D4F), const Color(0xFFA80826), BimColors.white),
      StageState.locked => dark
          ? (const Color(0xFF6A6A72), const Color(0xFF3E3E44), const Color(0xFFE6E6EA))
          : (const Color(0xFFD9D9E0), const Color(0xFFA9A9B3), BimColors.grey800),
    };
    final state = switch (s.state) {
      StageState.done => 'terminée, ${s.stars} étoile${s.stars > 1 ? 's' : ''} sur 3',
      StageState.current => 'en cours',
      StageState.locked => 'à venir',
    };
    return Semantics(
      button: true,
      label: 'Étape ${s.number} : ${s.name}, $state',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // Halo de l'étape en cours.
              if (s.state == StageState.current)
                Container(
                  width: width + 10,
                  height: 46,
                  margin: const EdgeInsets.only(top: 14),
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(Radius.elliptical(60, 26)),
                    boxShadow: [BoxShadow(color: const Color(0xFFFF2D4F).withValues(alpha: 0.55), blurRadius: 22, spreadRadius: 2)],
                  ),
                ),
              // Tranche du disque.
              Positioned(
                top: 18,
                child: Container(
                  width: width - 6,
                  height: 40,
                  decoration: BoxDecoration(
                    color: side,
                    borderRadius: const BorderRadius.all(Radius.elliptical(40, 20)),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? 0.45 : 0.18), blurRadius: 10, offset: const Offset(0, 6))],
                  ),
                ),
              ),
              // Dessus du disque.
              Positioned(
                top: 6,
                child: Container(
                  width: width - 6,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(Radius.elliptical(40, 20)),
                    gradient: RadialGradient(center: const Alignment(-0.3, -0.6), radius: 1.1, colors: [Color.lerp(top, Colors.white, 0.28)!, top]),
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${s.number}', style: TextStyle(color: ink, fontSize: s.state == StageState.current ? 20 : 15, fontWeight: FontWeight.w800, height: 1)),
                      if (s.state == StageState.done) _Stars(count: s.stars),
                      if (s.state == StageState.locked) Icon(Icons.lock_rounded, size: 11, color: ink),
                    ],
                  ),
                ),
              ),
              // Étape réussie : coche blanche sur pastille rouge.
              if (s.state == StageState.done)
                Positioned(
                  top: -8,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(color: BimColors.red, shape: BoxShape.circle, border: Border.all(color: BimColors.white, width: 1.6)),
                    child: const Icon(Icons.check_rounded, size: 12, color: BimColors.white),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: 10, color: i < count ? BimColors.progressReached : Colors.white.withValues(alpha: 0.35)),
        ],
      );
}

/// Chemin entre les étapes : plein et rouge jusqu'à l'étape en cours, pointillé gris ensuite.
class _PathPainter extends CustomPainter {
  _PathPainter({required this.stages, required this.dark});

  final List<ProjectStage> stages;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (stages.length < 2) return;
    for (var i = 0; i < stages.length - 1; i++) {
      final a = _centerOf(i, stages.length, size.width) + const Offset(0, 14);
      final b = _centerOf(i + 1, stages.length, size.width) + const Offset(0, 14);
      final reached = stages[i + 1].state != StageState.locked;
      final mid = Offset((a.dx + b.dx) / 2 + (i.isEven ? 18 : -18), (a.dy + b.dy) / 2);
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, b.dx, b.dy);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 7
        ..color = reached ? BimColors.red.withValues(alpha: 0.75) : (dark ? const Color(0x55FFFFFF) : const Color(0x33101116));
      if (reached) {
        canvas.drawPath(path, paint);
      } else {
        for (final m in path.computeMetrics()) {
          for (var d = 0.0; d < m.length; d += 16) {
            canvas.drawPath(m.extractPath(d, math.min(d + 7, m.length)), paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.stages != stages || old.dark != dark;
}

/// Décor du parcours : ciel, collines et montagnes en couches (rose le jour, violet la nuit), en léger décalage
/// au défilement (effet de profondeur).
class JourneyBackdrop extends StatelessWidget {
  const JourneyBackdrop({super.key, this.shift = 0});

  /// Décalage vertical des couches lointaines, en pixels.
  final double shift;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dark ? const [Color(0xFF1E1B33), Color(0xFF3A2552), Color(0xFF2A1F3D)] : const [Color(0xFFFBEFF4), Color(0xFFF8D6E3), Color(0xFFFBE7EE)],
        ),
      ),
      child: CustomPaint(painter: _HillsPainter(dark: dark, shift: shift), size: Size.infinite),
    );
  }
}

class _HillsPainter extends CustomPainter {
  _HillsPainter({required this.dark, required this.shift});

  final bool dark;
  final double shift;

  @override
  void paint(Canvas canvas, Size size) {
    final layers = dark
        ? const [Color(0xFF2E2347), Color(0xFF3B2A57), Color(0xFF4A3268)]
        : const [Color(0xFFF3C9D9), Color(0xFFEFB8CC), Color(0xFFE9A9C0)];
    for (var l = 0; l < layers.length; l++) {
      final depth = 0.25 + l * 0.25;
      final base = size.height * (0.38 + l * 0.2) + shift * depth;
      final amp = 26.0 - l * 4;
      final path = Path()..moveTo(0, size.height);
      for (var x = 0.0; x <= size.width; x += 8) {
        final y = base - amp * math.sin(x / size.width * math.pi * (2 + l) + l * 1.7) - (dark && l == 0 ? 30 * (math.sin(x / 37).abs()) : 0);
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = layers[l]);
    }
  }

  @override
  bool shouldRepaint(_HillsPainter old) => old.dark != dark || old.shift != shift;
}

/// Aperçu du parcours dans « Mon parcours » : fenêtre de la carte centrée sur l'étape en cours. Un toucher ouvre la
/// carte complète.
class JourneyPreview extends StatelessWidget {
  const JourneyPreview({super.key, required this.projectId, required this.stages, this.height = 250});

  final String projectId;
  final List<ProjectStage> stages;
  final double height;

  @override
  Widget build(BuildContext context) {
    final current = currentStage(stages);
    return Semantics(
      button: true,
      label: 'Ouvrir le parcours en étapes',
      child: GestureDetector(
        key: const ValueKey('journey-preview'),
        onTap: () => context.push('/projects/$projectId/journey'),
        child: SizedBox(
          height: height,
          child: ClipRect(
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth;
              final mapH = _mapHeight(stages.length);
              final focus = current == null ? mapH : _centerOf(current.number - 1, stages.length, w).dy;
              // On montre l'étape en cours un peu sous le milieu, pour voir aussi les étapes suivantes.
              final top = (focus - height * 0.62).clamp(0.0, math.max(0.0, mapH - height));
              return Stack(
                children: [
                  const Positioned.fill(child: JourneyBackdrop()),
                  Positioned(
                    top: -top,
                    left: 0,
                    child: IgnorePointer(child: JourneyMap(stages: stages, width: w)),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 10,
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(12)),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.open_in_full_rounded, size: 12, color: BimColors.white),
                            SizedBox(width: 4),
                            Text('Explorer', style: TextStyle(color: BimColors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// Carte complète du parcours, en perspective : on descend vers le début, on monte vers la fin.
class JourneyScreen extends ConsumerStatefulWidget {
  const JourneyScreen({super.key, required this.projectId});

  final String projectId;

  @override
  ConsumerState<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends ConsumerState<JourneyScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  ScrollController? _scroll;
  double _offset = 0;

  @override
  void initState() {
    super.initState();
    if (!WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) _bob.repeat(reverse: true);
  }

  @override
  void dispose() {
    _bob.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  ScrollController _controllerFor(List<ProjectStage> stages, double viewport, double width) {
    if (_scroll != null) return _scroll!;
    final current = currentStage(stages);
    final mapH = _mapHeight(stages.length);
    // Défilement inversé : 0 = bas de la carte (début). On ouvre sur l'étape en cours.
    final fromBottom = current == null ? 0.0 : mapH - _centerOf(current.number - 1, stages.length, width).dy;
    final initial = (fromBottom - viewport * 0.45).clamp(0.0, math.max(0.0, mapH - viewport));
    _offset = initial;
    return _scroll = ScrollController(initialScrollOffset: initial)
      ..addListener(() {
        final o = _scroll!.offset;
        if ((o - _offset).abs() > 1) setState(() => _offset = o);
      });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(projectDetailProvider(widget.projectId));
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(async.valueOrNull?.summary.title ?? 'Mon parcours'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(e is ApiException ? e.message : ApiException.unknown.message, textAlign: TextAlign.center)),
        data: (d) {
          final stages = stagesOf(d.days, d.today);
          return LayoutBuilder(builder: (context, box) {
            final controller = _controllerFor(stages, box.maxHeight, box.maxWidth);
            return Stack(
              children: [
                Positioned.fill(child: JourneyBackdrop(shift: _offset * 0.3)),
                // Perspective : le haut de l'écran s'éloigne, comme une carte posée devant soi.
                Positioned.fill(
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0011)
                      ..rotateX(0.32),
                    child: SingleChildScrollView(
                      key: const ValueKey('journey-scroll'),
                      controller: controller,
                      reverse: true,
                      child: JourneyMap(
                        stages: stages,
                        width: box.maxWidth,
                        peniBob: _bob,
                        onStage: (s) => context.push('/projects/${widget.projectId}/stage/${s.number}'),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: BimSpacing.screen,
                  right: BimSpacing.screen,
                  bottom: MediaQuery.paddingOf(context).bottom + BimSpacing.lg,
                  child: _CurrentBanner(projectId: widget.projectId, stage: currentStage(stages)),
                ),
              ],
            );
          });
        },
      ),
    );
  }
}

class _CurrentBanner extends StatelessWidget {
  const _CurrentBanner({required this.projectId, required this.stage});

  final String projectId;
  final ProjectStage? stage;

  @override
  Widget build(BuildContext context) {
    final s = stage;
    if (s == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(BimRadius.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(BimRadius.card),
        onTap: () => context.push('/projects/$projectId/stage/${s.number}'),
        child: Padding(
          padding: const EdgeInsets.all(BimSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Étape ${s.number} / ${s.total} · ${s.name}', style: theme.textTheme.titleMedium),
                    Text('Touche une étape pour voir son programme.', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
