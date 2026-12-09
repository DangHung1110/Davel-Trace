import 'models.dart';

int? _positiveDay(Object? value) {
  final parsed = int.tryParse(value?.toString() ?? '');
  return parsed != null && parsed > 0 ? parsed : null;
}

extension PlanDays on PlanAlternative {
  int calendarDay(int day, {int fallbackDay = 1}) =>
      (_positiveDay(window['day']) ?? fallbackDay) + day - 1;

  /// Activities returned by a replan are numbered from its own starting day.
  int _dayOf(Map<String, dynamic> activity, int fallbackDay) =>
      calendarDay(_positiveDay(activity['day']) ?? 1, fallbackDay: fallbackDay);

  List<int> get daysInPlan =>
      {for (final activity in activities) _dayOf(activity, 1)}.toList()..sort();

  List<Map<String, dynamic>> activitiesForDay(int day, {int fallbackDay = 1}) =>
      activities
          .where((activity) => _dayOf(activity, fallbackDay) == day)
          .toList();
}
