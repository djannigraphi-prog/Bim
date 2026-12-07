import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/util/date_fr.dart';
import '../../../core/widgets/brand.dart';
import '../application/projects_providers.dart';
import '../application/stages.dart';
import '../data/projects_models.dart';

/// V1-1011-P — Une étape du parcours : son nom, sa progression, les tâches d'aujourd'hui (si l'étape est en cours) et
/// l'emploi du temps de ses journées. Chaque journée, faite ou à venir, s'ouvre sur l'écran du jour existant (cocher
/// une tâche, voir le programme prévu).
class StageScreen extends ConsumerWidget {
  const StageScreen({super.key, required this.projectId, required this.number});

  final String projectId;
  final int number;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(projectDetailProvider(projectId));
    return async.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: Center(child: Text(e is ApiException ? e.message : ApiException.unknown.message))),
      data: (d) {
        final stages = stagesOf(d.days, d.today);
        if (number < 1 || number > stages.length) {
          return Scaffold(appBar: AppBar(), body: const Center(child: Text('Cette étape n’existe pas.')));
        }
        return _StageBody(detail: d, stage: stages[number - 1]);
      },
    );
  }
}

class _StageBody extends ConsumerWidget {
  const _StageBody({required this.detail, required this.stage});

  final ProjectDetail detail;
  final ProjectStage stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final s = stage;
    final id = detail.summary.id;
    final hasToday = s.contains(detail.today);
    final pose = switch (s.state) { StageState.done => PeniPose.cheer, StageState.current => PeniPose.happy, StageState.locked => PeniPose.think };
    return Scaffold(
      appBar: AppBar(title: Text('Étape ${s.number} / ${s.total}'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(BimSpacing.screen, BimSpacing.sm, BimSpacing.screen, BimSpacing.xxl),
        children: [
          Center(child: Peni(pose: pose, size: 104)),
          const SizedBox(height: BimSpacing.md),
          Text('Étape ${s.number} : ${s.name}', style: theme.textTheme.headlineMedium),
          const SizedBox(height: BimSpacing.xs),
          Text(s.description, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: BimSpacing.sm),
          Text('${capitalize(longDay(s.firstDay))} → ${longDay(s.lastDay)}', style: theme.textTheme.bodySmall),
          const SizedBox(height: BimSpacing.lg),
          Row(
            children: [
              Expanded(child: Text('Tâches (${s.done} / ${s.due})', style: theme.textTheme.titleSmall)),
              if (s.state == StageState.done)
                Row(children: [for (var i = 0; i < 3; i++) Icon(Icons.star_rounded, size: 18, color: i < s.stars ? BimColors.progressReached : theme.colorScheme.outline)])
              else
                Text('${s.percent}%', style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: BimSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: s.percent / 100, minHeight: 5, color: BimColors.red, backgroundColor: theme.colorScheme.outline),
          ),
          if (s.state == StageState.locked) ...[
            const SizedBox(height: BimSpacing.md),
            Text('Cette étape s’ouvre le ${longDay(s.firstDay)}. Tu peux déjà voir ce qui t’attend.', style: theme.textTheme.bodySmall),
          ],
          if (hasToday) ...[
            const SizedBox(height: BimSpacing.xl),
            Text('Aujourd’hui', style: theme.textTheme.titleMedium),
            const SizedBox(height: BimSpacing.sm),
            _TodayTasks(projectId: id, day: detail.today),
          ],
          const SizedBox(height: BimSpacing.xl),
          Text('Emploi du temps de l’étape', style: theme.textTheme.titleMedium),
          const SizedBox(height: BimSpacing.sm),
          for (final day in s.days) _DayRow(projectId: id, day: day),
        ],
      ),
    );
  }
}

class _TodayTasks extends ConsumerWidget {
  const _TodayTasks({required this.projectId, required this.day});

  final String projectId;
  final String day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final plan = ref.watch(projectDayProvider((id: projectId, day: day)));
    void open() => context.push('/projects/$projectId/day/$day');
    return plan.when(
      loading: () => const Padding(padding: EdgeInsets.all(BimSpacing.lg), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Text(e is ApiException ? e.message : ApiException.unknown.message),
      data: (p) => Column(
        children: [
          if (p.tasks.isEmpty) Text('Journée de repos : rien de prévu aujourd’hui.', style: theme.textTheme.bodyMedium),
          for (final t in p.tasks)
            Padding(
              padding: const EdgeInsets.only(bottom: BimSpacing.sm),
              child: Material(
                color: theme.colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(BimRadius.field),
                child: InkWell(
                  key: ValueKey('stage-task-${t.id}'),
                  borderRadius: BorderRadius.circular(BimRadius.field),
                  onTap: open,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: BimSpacing.md, vertical: 10),
                    child: Row(
                      children: [
                        Icon(t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 22, color: t.done ? BimColors.red : theme.colorScheme.outline),
                        const SizedBox(width: BimSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.title, style: theme.textTheme.titleSmall),
                              Text('${hourFr(t.timeOfDay)}${t.detail == null ? '' : ' · ${t.detail}'}', style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(key: const ValueKey('stage-open-today'), onPressed: open, child: const Text('Ouvrir ma journée')),
          ),
        ],
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({required this.projectId, required this.day});

  final String projectId;
  final ProjectDay day;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (label, color) = switch (day.state) {
      'done' => ('Faite', BimColors.success),
      'partial' => ('En partie', BimColors.progressAlmost),
      'missed' => ('Manquée', theme.colorScheme.onSurfaceVariant),
      'today' => ('Aujourd’hui', BimColors.red),
      'rest' => ('Repos', theme.colorScheme.onSurfaceVariant),
      'paused' => ('En pause', theme.colorScheme.onSurfaceVariant),
      _ => ('À venir', theme.colorScheme.onSurfaceVariant),
    };
    return InkWell(
      key: ValueKey('stage-day-${day.day}'),
      onTap: () => context.push('/projects/$projectId/day/${day.day}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: Text(day.index == null ? '' : 'Jour ${day.index}', style: theme.textTheme.titleSmall),
            ),
            Expanded(child: Text(capitalize(longDay(day.day)), style: theme.textTheme.bodyMedium)),
            if (day.due > 0) Text('${day.done}/${day.due}  ', style: theme.textTheme.bodySmall),
            Text(label, style: theme.textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
            const SizedBox(width: BimSpacing.xs),
            Icon(Icons.chevron_right_rounded, size: 18, color: theme.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
