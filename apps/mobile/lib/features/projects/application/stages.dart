import '../data/projects_models.dart';

/// V1-1011-P (10/11/2026) — Étapes du parcours : les jours du programme regroupés en 6 étapes au plus (moins si le
/// programme a moins de 6 jours), dans l'ordre. Calcul local, à partir des jours que le serveur renvoie déjà : aucune
/// donnée nouvelle, aucune règle du programme changée.
///
/// Étoiles d'une étape terminée (décision du fondateur) : 1 à partir de 50 % des tâches prévues faites, 2 à partir de
/// 75 %, 3 à 100 %. Une étape sans tâche prévue (repos) compte 3 étoiles.
const stageNames = ['Démarrage', 'Habitudes', 'Rythme', 'Régularité', 'Intensité', 'Objectif'];

const stageDescriptions = {
  'Démarrage': 'Découvre ton programme et prends tes premiers repères.',
  'Habitudes': 'Ancre les gestes du programme dans tes journées.',
  'Rythme': 'Trouve ton rythme et tiens-le, même les jours chargés.',
  'Régularité': 'Installe une routine stable et maintiens tes efforts dans la durée.',
  'Intensité': 'Passe un cap : tes efforts portent leurs fruits.',
  'Objectif': 'Dernière ligne droite vers ton objectif.',
};

enum StageState { done, current, locked }

class ProjectStage {
  const ProjectStage({required this.number, required this.total, required this.name, required this.days, required this.state});

  /// 1 à [total].
  final int number;
  final int total;
  final String name;
  final List<ProjectDay> days;
  final StageState state;

  String get description => stageDescriptions[name] ?? '';
  int get due => days.fold(0, (a, d) => a + d.due);
  int get done => days.fold(0, (a, d) => a + d.done);
  String get firstDay => days.first.day;
  String get lastDay => days.last.day;

  /// Part des tâches prévues déjà faites (0 à 100).
  int get percent => due == 0 ? 100 : (done * 100 ~/ due).clamp(0, 100);

  /// Étoiles d'une étape terminée ; 0 pour l'étape en cours ou à venir.
  int get stars => state == StageState.done ? starsFor(done, due) : 0;

  bool contains(String day) => day.compareTo(firstDay) >= 0 && day.compareTo(lastDay) <= 0;
}

int starsFor(int done, int due) {
  if (due <= 0) return 3;
  final ratio = done / due;
  if (ratio >= 1) return 3;
  if (ratio >= 0.75) return 2;
  if (ratio >= 0.5) return 1;
  return 0;
}

/// Noms des étapes pour un parcours de [count] étapes : toujours « Démarrage » au début et « Objectif » à la fin.
List<String> stageNamesFor(int count) {
  if (count >= stageNames.length) return stageNames;
  if (count <= 1) return const ['Objectif'];
  return [for (var i = 0; i < count; i++) stageNames[(i * (stageNames.length - 1) / (count - 1)).round()]];
}

/// Découpe [days] (dans l'ordre du programme) en étapes ; [today] au format AAAA-MM-JJ.
List<ProjectStage> stagesOf(List<ProjectDay> days, String today) {
  if (days.isEmpty) return const [];
  final count = days.length < stageNames.length ? days.length : stageNames.length;
  final names = stageNamesFor(count);
  final base = days.length ~/ count;
  final extra = days.length % count;
  final out = <ProjectStage>[];
  var start = 0;
  for (var i = 0; i < count; i++) {
    // Les premières étapes prennent un jour de plus quand le partage ne tombe pas juste.
    final size = base + (i < extra ? 1 : 0);
    final slice = days.sublist(start, start + size);
    start += size;
    final first = slice.first.day;
    final last = slice.last.day;
    final state = last.compareTo(today) < 0
        ? StageState.done
        : first.compareTo(today) > 0
            ? StageState.locked
            : StageState.current;
    out.add(ProjectStage(number: i + 1, total: count, name: names[i], days: slice, state: state));
  }
  return out;
}

/// Étape en cours : celle qui contient aujourd'hui, sinon la première à venir, sinon la dernière.
ProjectStage? currentStage(List<ProjectStage> stages) {
  if (stages.isEmpty) return null;
  for (final s in stages) {
    if (s.state == StageState.current) return s;
  }
  for (final s in stages) {
    if (s.state == StageState.locked) return s;
  }
  return stages.last;
}
