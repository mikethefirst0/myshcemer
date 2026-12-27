import 'active.dart';

/// Delay after the last mark in an unfinished workout before reminding to come back.
const activeReminderDelay = Duration(minutes: 30);

/// Quiet hours: reminders are moved to [activeReminderQuietEnd] in the morning.
const activeReminderQuietStart = 22;
const activeReminderQuietEnd = 8;

/// When to remind about an unfinished workout [a], or null when there is nothing to remind about.
///
/// The reminder comes [activeReminderDelay] after the last mark. Inside the quiet hours it moves to
/// [activeReminderQuietEnd]:00 the next morning. It is never scheduled for the past or after the
/// draft stops being resumable ([ActiveWorkout.window] after the last mark).
/// Returns the fire time and the moment the draft expires, used for staleness checks on the device.
({DateTime at, DateTime until})? activeReminderFor(ActiveWorkout a, DateTime now) {
  if (a.blank || !a.resumable(now)) return null;
  final until = a.at.add(ActiveWorkout.window);
  var fire = a.at.add(activeReminderDelay);
  if (fire.hour >= activeReminderQuietStart) {
    fire = DateTime(fire.year, fire.month, fire.day + 1, activeReminderQuietEnd);
  } else if (fire.hour < activeReminderQuietEnd) {
    fire = DateTime(fire.year, fire.month, fire.day, activeReminderQuietEnd);
  }
  if (!fire.isAfter(now) || !fire.isBefore(until)) return null;
  return (at: fire, until: until);
}

/// Reminders to hand to the system. While the app is in front, the unfinished workout reminder is
/// skipped: the Today screen already shows the draft, and returning to the app cancels it.
List<Map<String, dynamic>> remindersForHost(List<Map<String, dynamic>> list, {required bool foreground}) => foreground
    ? [
        for (final r in list)
          if (r['id'] != '@active') r,
      ]
    : list;
