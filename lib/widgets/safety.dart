import '../ui.dart';

import '../logic/store.dart';
import '../screens/shell.dart';
import 'common.dart';

enum _SafetyChoice { knowledge, clear }

void _openKnowledge(BuildContext c) {
  final nav = Navigator.of(c);
  if (nav.canPop()) nav.popUntil((r) => r.isFirst);
  shellKey.currentState?.tab(4);
}

/// Не пускает в тесты и тренировки, пока не снято ограничение по красным флагам.
Future<bool> safetyAllowed(BuildContext c) async {
  if (!Store.I.redFlags) return true;
  final choice = await showDialog<_SafetyChoice>(
    context: c,
    builder: (d) => AlertDialog(
      title: const Text('Сначала к врачу'),
      content: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Сначала покажитесь врачу. До этого не проходите тесты и не начинайте программу.'),
          SizedBox(height: 10),
          Text('При боли в груди, внезапной слабости или проблемах с мочеиспусканием звоните 103 или 112.'),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, _SafetyChoice.knowledge), child: const Text('Открыть «Знания»')),
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Закрыть')),
        FilledButton(onPressed: () => Navigator.pop(d, _SafetyChoice.clear), child: const Text('Я был у врача')),
      ],
    ),
  );
  if (!c.mounted) return false;
  if (choice == _SafetyChoice.knowledge) {
    _openKnowledge(c);
    return false;
  }
  if (choice == _SafetyChoice.clear) {
    final ok = await confirm(
      c,
      'Снять ограничение?',
      'Тесты и тренировки станут доступны. Снимайте ограничение после осмотра врача.',
      'Снять',
    );
    if (!ok || !c.mounted) return false;
    Store.I
      ..redFlags = false
      ..changed();
    return true;
  }
  return false;
}

Future<void> startGuarded(BuildContext c, VoidCallback start) async {
  if (await safetyAllowed(c) && c.mounted) start();
}

/// Объясняет ограничение на вкладках «Сегодня», «Тест» и «Прогресс».
class SafetyBanner extends StatelessWidget {
  const SafetyBanner({super.key});
  @override
  Widget build(BuildContext context) => Warn(
    const ['Тесты и тренировки отключены, пока вы не покажетесь врачу.'],
    action: Align(
      alignment: Alignment.centerLeft,
      child: OutlinedButton.icon(
        onPressed: () => _openKnowledge(context),
        icon: const Icon(Icons.menu_book_outlined, size: 19),
        label: const Text('Открыть «Знания»'),
      ),
    ),
  );
}
