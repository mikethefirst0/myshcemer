import '../ui.dart';

import '../host.dart';
import '../logic/updater.dart';
import 'common.dart';

String _withVersion(String template, String version) => tr(template).replaceAll('{0}', version);

/// Reminder on Today when GitHub has a newer release.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UpdateCenter.I,
    builder: (context, _) {
      final u = UpdateCenter.I;
      final r = u.release;
      if (!u.showBanner || r == null) return const SizedBox.shrink();
      final fg = context.cs.onSecondaryContainer;
      return AppCard(
        color: context.cs.secondaryContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.system_update_rounded, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      _withVersion('Доступно обновление {0}', r.version),
                      style: context.tt.titleMedium?.copyWith(color: fg),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Скрыть'),
                  visualDensity: VisualDensity.compact,
                  onPressed: u.dismiss,
                  icon: Icon(Icons.close_rounded, color: fg),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Установите новую версию поверх текущей. Данные и настройки сохранятся.',
              style: context.tt.bodyMedium?.copyWith(color: fg),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: () => showUpdateDialog(context, r),
                icon: const Icon(Icons.download_rounded),
                label: const Text('Обновить'),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Settings section: installed version, check status and the update action.
class UpdateSettingsSection extends StatelessWidget {
  const UpdateSettingsSection({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UpdateCenter.I,
    builder: (context, _) {
      final u = UpdateCenter.I;
      final r = u.release;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const H('Обновления'),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_withVersion('Версия {0}', u.currentVersion), style: context.tt.titleSmall),
                          const SizedBox(height: 2),
                          Text(_statusText(u, r), style: context.tt.bodySmall),
                        ],
                      ),
                    ),
                    if (u.checking)
                      const Padding(padding: EdgeInsets.all(12), child: PendingSpinner())
                    else
                      IconButton(
                        tooltip: tr('Проверить обновления'),
                        onPressed: u.check,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                  ],
                ),
                if (u.hasUpdate && r != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: () => showUpdateDialog(context, r),
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Обновить'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    },
  );

  String _statusText(UpdateCenter u, ReleaseInfo? r) => switch (u.status) {
    UpdateStatus.idle => tr('Проверить обновления на GitHub'),
    UpdateStatus.checking => tr('Проверяем обновления…'),
    UpdateStatus.upToDate => tr('Установлена последняя версия'),
    UpdateStatus.error => tr('Не удалось проверить обновления. Проверьте подключение к интернету.'),
    UpdateStatus.available => r == null ? '' : _withVersion('Доступно обновление {0}', r.version),
  };
}

Future<void> showUpdateDialog(BuildContext context, ReleaseInfo release) => showDialog<void>(
  context: context,
  builder: (_) => _UpdateDialog(release: release),
);

class _UpdateDialog extends StatefulWidget {
  final ReleaseInfo release;
  const _UpdateDialog({required this.release});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _busy = false;
  bool _failed = false;

  UpdateCenter get _center => UpdateCenter.I;

  Future<void> _installAndroid() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final url = widget.release.actionUrlFor(UpdatePlatform.android);
    final result = await Host.installUpdate(url);
    if (!mounted) return;
    switch (result) {
      case 'started':
        Navigator.pop(context);
      case 'permission':
        toast(context, 'Разрешите установку и вернитесь в приложение');
        Navigator.pop(context);
      default:
        setState(() {
          _busy = false;
          _failed = true;
        });
    }
  }

  void _open(String url) {
    Navigator.pop(context);
    openUrl(context, url);
  }

  @override
  Widget build(BuildContext context) {
    final p = _center.platform;
    final direct = canInstallDirectly(p);
    final android = p == UpdatePlatform.android;
    return AlertDialog(
      title: const Text('Доступно обновление'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_withVersion('Версия {0}', widget.release.version), style: context.tt.titleMedium),
            const SizedBox(height: 2),
            Text(_withVersion('Текущая версия: {0}', _center.currentVersion), style: context.tt.bodySmall),
            const SizedBox(height: 12),
            Text(updateInstructionsFor(p), style: context.tt.bodyMedium),
            if (_failed) ...[
              const SizedBox(height: 12),
              Text(
                'Не удалось скачать обновление. Проверьте подключение к интернету.',
                style: context.tt.bodySmall?.copyWith(color: context.cs.error),
              ),
            ],
          ],
        ),
      ),
      actionsOverflowButtonSpacing: 4,
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Позже')),
        if (direct && !android)
          TextButton(
            onPressed: _busy ? null : () => _open(widget.release.pageUrl),
            child: const Text('Открыть на GitHub'),
          ),
        if (android) ...[
          TextButton(
            onPressed: _busy ? null : () => _open(widget.release.pageUrl),
            child: const Text('Открыть на GitHub'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _busy ? null : _installAndroid,
            icon: _busy ? const PendingSpinner() : const Icon(Icons.download_rounded),
            label: Text(_busy ? 'Скачиваем…' : 'Скачать и установить'),
          ),
        ] else if (direct)
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _open(widget.release.actionUrlFor(p)),
            icon: const Icon(Icons.download_rounded),
            label: const Text('Скачать обновление'),
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _open(widget.release.pageUrl),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Открыть на GitHub'),
          ),
      ],
    );
  }
}
