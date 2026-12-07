import 'package:bim/features/projects/application/stages.dart';
import 'package:bim/features/projects/data/projects_models.dart';
import 'package:flutter_test/flutter_test.dart';

List<ProjectDay> _days(int n, {int due = 3, int Function(int i)? done}) => [
      for (var i = 0; i < n; i++)
        ProjectDay(
          day: DateTime.utc(2026, 11, 1).add(Duration(days: i)).toIso8601String().substring(0, 10),
          index: i + 1,
          due: due,
          done: done?.call(i) ?? 0,
          state: 'upcoming',
        ),
    ];

void main() {
  test('30 jours : 6 étapes de 5 jours, dans l’ordre, avec les bons noms', () {
    final stages = stagesOf(_days(30), '2026-11-12');
    expect(stages.length, 6);
    expect(stages.map((s) => s.days.length), [5, 5, 5, 5, 5, 5]);
    expect(stages.map((s) => s.name), stageNames);
    expect(stages.first.firstDay, '2026-11-01');
    expect(stages.last.lastDay, '2026-11-30');
  });

  test('partage inégal : les premières étapes prennent un jour de plus', () {
    final stages = stagesOf(_days(32), '2026-11-01');
    expect(stages.map((s) => s.days.length), [6, 6, 5, 5, 5, 5]);
    expect(stages.fold<int>(0, (a, s) => a + s.days.length), 32);
  });

  test('moins de 6 jours : une étape par jour, Démarrage au début et Objectif à la fin', () {
    final stages = stagesOf(_days(3), '2026-11-01');
    expect(stages.length, 3);
    expect(stages.first.name, 'Démarrage');
    expect(stages.last.name, 'Objectif');
    expect(stagesOf(const [], '2026-11-01'), isEmpty);
  });

  test('états : terminées avant aujourd’hui, en cours, verrouillées après', () {
    final stages = stagesOf(_days(30), '2026-11-17');
    expect(stages.map((s) => s.state), [StageState.done, StageState.done, StageState.done, StageState.current, StageState.locked, StageState.locked]);
    expect(currentStage(stages)!.number, 4);
    expect(currentStage(stages)!.name, 'Régularité');
  });

  test('étoiles : 1 à 50 %, 2 à 75 %, 3 à 100 % ; aucune pour l’étape en cours', () {
    expect(starsFor(1, 4), 0);
    expect(starsFor(2, 4), 1);
    expect(starsFor(3, 4), 2);
    expect(starsFor(4, 4), 3);
    expect(starsFor(0, 0), 3);
    final stages = stagesOf(_days(30, done: (i) => i < 5 ? 3 : 2), '2026-11-17');
    expect(stages[0].stars, 3);
    expect(stages[1].stars, 1);
    expect(stages[3].stars, 0);
  });

  test('programme fini : l’étape en cours est la dernière', () {
    final stages = stagesOf(_days(30), '2026-12-15');
    expect(stages.every((s) => s.state == StageState.done), isTrue);
    expect(currentStage(stages)!.number, 6);
  });
}
