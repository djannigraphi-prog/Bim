import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/bim_button.dart';
import '../../../core/widgets/brand.dart';
import '../application/projects_providers.dart';
import '../application/stages.dart';
import '../data/projects_models.dart';
import 'journey.dart';
import 'my_projects_screen.dart' show ProjectsEmptyState;
import 'project_widgets.dart';

/// Projet affiché dans « Mon parcours » (choisi dans « Mon parcours ⌄ ») ; par défaut le premier projet en cours.
final parcoursProjectProvider = StateProvider<String?>((ref) => null);

/// V1-1011-P — Onglet du « + » : « Mon parcours ». Le projet choisi, son parcours en étapes (aperçu qui s'ouvre en
/// carte complète), le message de Peni pour l'étape en cours, les autres projets et les objectifs atteints.
/// Toutes les fonctions des projets restent accessibles : « Mon parcours ⌄ » regroupe la liste des projets, la
/// création et les options du projet (programme, offres, photos, signalements, calendrier et réglages).
class ParcoursView extends ConsumerWidget {
  const ParcoursView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myProjectsProvider);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.refresh(myProjectsProvider.future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(
            padding: const EdgeInsets.all(BimSpacing.xl),
            children: [
              const SizedBox(height: BimSpacing.xxl),
              const Peni(pose: PeniPose.sad, size: 96),
              const SizedBox(height: BimSpacing.lg),
              Text(e is ApiException ? e.message : ApiException.unknown.message, textAlign: TextAlign.center),
              const SizedBox(height: BimSpacing.lg),
              BimButton(label: 'Réessayer', variant: BimButtonVariant.outline, onPressed: () => ref.invalidate(myProjectsProvider)),
            ],
          ),
          data: (list) {
            final active = list.items.where((p) => !p.isCompleted).toList();
            if (active.isEmpty) return _Empty(list: list);
            final chosenId = ref.watch(parcoursProjectProvider);
            final current = active.firstWhere((p) => p.id == chosenId, orElse: () => active.firstWhere((p) => !p.isPaused, orElse: () => active.first));
            return _Parcours(list: list, project: current, others: [for (final p in active) if (p.id != current.id) p]);
          },
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.list, required this.project});

  final ProjectList list;
  final ProjectSummary? project;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = project;
    return Padding(
      padding: const EdgeInsets.fromLTRB(BimSpacing.screen - 4, BimSpacing.sm, BimSpacing.sm, 0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                key: const ValueKey('parcours-switch'),
                borderRadius: BorderRadius.circular(18),
                onTap: () => showParcoursSheet(context, ref, list: list, project: p),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Mon parcours', style: theme.textTheme.headlineMedium),
                      const SizedBox(width: 4),
                      const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (p != null)
            IconButton(
              key: const ValueKey('parcours-calendar'),
              tooltip: 'Calendrier jour par jour',
              icon: const Icon(Icons.calendar_month_outlined, size: 21),
              onPressed: () => context.push('/projects/${p.id}'),
            ),
          IconButton(
            key: const ValueKey('parcours-more'),
            tooltip: 'Plus d’options',
            icon: const Icon(Icons.more_vert_rounded, size: 21),
            onPressed: () => showParcoursSheet(context, ref, list: list, project: p),
          ),
        ],
      ),
    );
  }
}

class _Parcours extends ConsumerWidget {
  const _Parcours({required this.list, required this.project, required this.others});

  final ProjectList list;
  final ProjectSummary project;
  final List<ProjectSummary> others;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = project;
    final detail = ref.watch(projectDetailProvider(p.id));
    final stages = detail.valueOrNull == null ? const <ProjectStage>[] : stagesOf(detail.value!.days, detail.value!.today);
    final stage = currentStage(stages);
    final completedCount = list.items.where((x) => x.isCompleted).length;
    return ListView(
      key: const PageStorageKey('parcours'),
      padding: EdgeInsets.only(bottom: BimSpacing.xxl + 64 + MediaQuery.paddingOf(context).bottom),
      children: [
        _Header(list: list, project: p),
        Padding(
          padding: const EdgeInsets.fromLTRB(BimSpacing.lg, BimSpacing.sm, BimSpacing.lg, 0),
          child: Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(BimRadius.card),
            child: InkWell(
              key: const ValueKey('parcours-project'),
              borderRadius: BorderRadius.circular(BimRadius.card),
              onTap: () => context.push('/projects/${p.id}/program'),
              child: Padding(
                padding: const EdgeInsets.all(BimSpacing.md),
                child: Row(
                  children: [
                    CategoryIcon(icon: p.icon, size: 44),
                    const SizedBox(width: BimSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(p.title, style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
                              Text('${p.progress}%', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                            ],
                          ),
                          Text(
                            stage == null ? p.categoryLabel : '${p.categoryLabel} · Étape ${stage.number} sur ${stage.total}${p.isPaused ? ' · en pause' : ''}',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                          ProgressBar(progress: p.progress, completed: p.isCompleted, height: 5),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: BimSpacing.sm),
        if (stages.isNotEmpty)
          JourneyPreview(projectId: p.id, stages: stages)
        else
          const SizedBox(height: 250, child: Center(child: CircularProgressIndicator())),
        if (stage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(BimSpacing.lg, BimSpacing.md, BimSpacing.lg, 0),
            child: Material(
              color: theme.colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(BimRadius.card),
              child: InkWell(
                key: const ValueKey('parcours-stage'),
                borderRadius: BorderRadius.circular(BimRadius.card),
                onTap: () => context.push('/projects/${p.id}/stage/${stage.number}'),
                child: Padding(
                  padding: const EdgeInsets.all(BimSpacing.md),
                  child: Row(
                    children: [
                      const Peni(pose: PeniPose.happy, size: 56),
                      const SizedBox(width: BimSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bienvenue à l’étape ${stage.number} !', style: theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              p.nextTask == null
                                  ? 'Tout est fait pour aujourd’hui, bravo ! Repose-toi, on continue demain.'
                                  : 'Prochaine tâche : ${p.nextTask!.title}. Fais ce que tu peux, on y va ensemble !',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        if (others.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(BimSpacing.screen, BimSpacing.lg, BimSpacing.sm, BimSpacing.xs),
            child: Row(
              children: [
                Expanded(child: Text('Mes autres projets en cours', style: theme.textTheme.titleSmall)),
                TextButton(onPressed: () => context.push('/projects'), child: const Text('Voir tout')),
              ],
            ),
          ),
          for (final o in others)
            Padding(
              padding: const EdgeInsets.fromLTRB(BimSpacing.lg, 0, BimSpacing.lg, BimSpacing.sm),
              child: _OtherProject(project: o, onTap: () => ref.read(parcoursProjectProvider.notifier).state = o.id),
            ),
        ],
        Padding(
          padding: EdgeInsets.fromLTRB(BimSpacing.lg, others.isEmpty ? BimSpacing.lg : BimSpacing.xs, BimSpacing.lg, 0),
          child: Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(BimRadius.field),
            child: ListTile(
              key: const ValueKey('parcours-achieved'),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BimRadius.field)),
              leading: const Icon(Icons.emoji_events_outlined, color: BimColors.progressReached),
              title: const Text('Mes objectifs atteints'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (completedCount > 0) Text('$completedCount', style: theme.textTheme.bodySmall),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: () => context.push('/projects'),
            ),
          ),
        ),
      ],
    );
  }
}

class _OtherProject extends StatelessWidget {
  const _OtherProject({required this.project, required this.onTap});

  final ProjectSummary project;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(BimRadius.field),
      child: InkWell(
        key: ValueKey('parcours-other-${project.id}'),
        borderRadius: BorderRadius.circular(BimRadius.field),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: BimSpacing.md, vertical: 10),
          child: Row(
            children: [
              CategoryIcon(icon: project.icon, size: 32),
              const SizedBox(width: BimSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(project.title, style: theme.textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 5),
                    ProgressBar(progress: project.progress, height: 4),
                  ],
                ),
              ),
              const SizedBox(width: BimSpacing.sm),
              Icon(Icons.chevron_right_rounded, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.list});

  final ProjectList list;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(BimSpacing.screen, 0, BimSpacing.screen, BimSpacing.xxl),
        children: [
          _Header(list: list, project: null),
          const ProjectsEmptyState(),
          BimButton(key: const ValueKey('parcours-new'), label: 'Créer mon projet', icon: Icons.add, onPressed: () => context.push('/projects/new')),
          if (list.items.isNotEmpty) ...[
            const SizedBox(height: BimSpacing.md),
            TextButton(onPressed: () => context.push('/projects'), child: const Text('Mes objectifs atteints')),
          ],
        ],
      );
}

/// « Mon parcours ⌄ » : choisir le projet affiché, en créer un, et les options du projet affiché.
Future<void> showParcoursSheet(BuildContext context, WidgetRef ref, {required ProjectList list, required ProjectSummary? project}) {
  final active = list.items.where((p) => !p.isCompleted).toList();
  final limitReached = list.maxActive != null && list.activeCount >= list.maxActive!;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      void go(String path) {
        Navigator.pop(ctx);
        context.push(path);
      }

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(BimSpacing.md, 0, BimSpacing.md, BimSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final p in active)
                ListTile(
                  key: ValueKey('parcours-pick-${p.id}'),
                  leading: CategoryIcon(icon: p.icon, size: 32),
                  title: Text(p.title),
                  subtitle: Text(p.isPaused ? 'En pause' : '${p.progress} %'),
                  trailing: Icon(p.id == project?.id ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, color: p.id == project?.id ? BimColors.red : theme.colorScheme.outline),
                  onTap: () {
                    ref.read(parcoursProjectProvider.notifier).state = p.id;
                    Navigator.pop(ctx);
                  },
                ),
              ListTile(
                key: const ValueKey('parcours-sheet-new'),
                leading: const Icon(Icons.add_rounded, color: BimColors.red),
                title: Text('Nouveau projet', style: TextStyle(color: limitReached ? theme.colorScheme.onSurfaceVariant : BimColors.red, fontWeight: FontWeight.w600)),
                subtitle: limitReached ? Text('Tu as atteint ${list.maxActive} projets en cours.') : null,
                trailing: list.maxActive == null ? null : Text('${list.activeCount} / ${list.maxActive}'),
                onTap: limitReached ? null : () => go('/projects/new'),
              ),
              ListTile(leading: const Icon(Icons.emoji_events_outlined), title: const Text('Tous mes projets'), trailing: const Icon(Icons.chevron_right_rounded), onTap: () => go('/projects')),
              if (project != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(BimSpacing.lg, BimSpacing.md, BimSpacing.lg, BimSpacing.xs),
                  child: Text('CE PROJET', style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.6, color: theme.colorScheme.onSurfaceVariant)),
                ),
                ListTile(leading: const Icon(Icons.list_alt_rounded), title: const Text('Mon programme'), onTap: () => go('/projects/${project.id}/program')),
                ListTile(leading: const Icon(Icons.storefront_outlined), title: const Text('Offres des marchands'), onTap: () => go('/projects/${project.id}/offers')),
                ListTile(leading: const Icon(Icons.compare_outlined), title: const Text('Mes photos avant / après'), onTap: () => go('/projects/${project.id}/transformation')),
                ListTile(leading: const Icon(Icons.flag_outlined), title: const Text('Mes signalements'), onTap: () => go('/projects/${project.id}/reports')),
                ListTile(
                  key: const ValueKey('parcours-sheet-settings'),
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: const Text('Calendrier et réglages'),
                  subtitle: const Text('Jour par jour, pause, mode, mesures, suppression'),
                  onTap: () => go('/projects/${project.id}'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
