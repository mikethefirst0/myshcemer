import '../logic/dynamics.dart';
import '../ui.dart';
import 'common.dart' show Ctx;

/// Comparison of a test result with the previous measurement: icon and phrase.
class DynamicsNote extends StatelessWidget {
  final ResultDynamics data;
  final String text;
  const DynamicsNote(this.data, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final deltas = data.sides.map((s) => s.delta);
    final IconData icon;
    final Color color;
    if (data.painCleared) {
      icon = Icons.check_circle_outline;
      color = cs.primary;
    } else if (deltas.isEmpty || deltas.every((d) => d == 0)) {
      icon = Icons.trending_flat;
      color = cs.onSurfaceVariant;
    } else if (deltas.every((d) => d >= 0)) {
      icon = Icons.trending_up;
      color = cs.primary;
    } else if (deltas.every((d) => d <= 0)) {
      icon = Icons.trending_down;
      color = cs.error;
    } else {
      icon = Icons.trending_flat;
      color = cs.onSurfaceVariant;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: context.tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ),
      ],
    );
  }
}
