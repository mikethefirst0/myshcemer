# 011 — Prevent starting an empty workout and make empty plan states actionable

Priority: P1. Effort: S. Depends on: PR #2 (`advisor/ux-improvements`, plans 008–010).

## Problem

`TodayScreen` computes `items = s.todaySession` (`lib/screens/today.dart:46`) and renders the hero start button whenever `s.redFlags` is false (`lib/screens/today.dart:70-79`). `todaySession` can be empty when the profile's equipment, cautions, pain state or progress blocks every exercise (`lib/logic/planner.dart:115-120`). In that state the hero still offers `Начать тренировку` or `Сделать ещё одну`, and pressing it pushes `Player` with an empty list. `Player` indexes the list unconditionally (`PlanItem get it => widget.items[_i]` at `lib/screens/player.dart:58` and `_kg = it.kg` in `initState` at `lib/screens/player.dart:95-99`), so this is a range-error crash and a dead end.

The empty-plan card on Today (`lib/screens/today.dart:120-126`) only prints advice and has no control that opens `Инвентарь и ограничения` (`lib/screens/settings.dart:39-44`). `QuickScreen` avoids the crash by hiding its bottom start button when `items.isEmpty` (`lib/screens/today.dart:591-602`), but its empty state (`lib/screens/today.dart:631-632`) is also a dead-end text with no action, and `planner.quick` uses the same restriction rules (`lib/logic/planner.dart:270-299`).

Plan 010 made the empty Progress tab actionable and safety-aware. Apply the same pattern to the remaining plan-empty states without changing safety mode or planner rules.

## Drift check

Run before editing; if any of these do not match, re-read the surrounding code and adjust the steps:

```sh
rg -n "todaySession|Начать тренировку|Сделать ещё одну|По вашим ограничениям подходящих|class QuickScreen|По вашим ограничениям ничего не нашлось|bottomBar:" lib/screens/today.dart
rg -n "PlanItem get it|_kg = it\.kg" lib/screens/player.dart
rg -n "class _Edit|Инвентарь и ограничения|Future<.*> go" lib/screens/settings.dart lib/widgets/common.dart
rg -n "bool fits|List<PlanItem> session|List<PlanItem> quick" lib/logic/planner.dart
git log --oneline -5
```

Expected: Today's hero callbacks depend only on `s.redFlags`; both empty states are text-only; `_Edit(true)` is private to `settings.dart`; `Player` assumes `widget.items` is non-empty; the empty-progress work from plan 010 is already present.

## Out of scope

- No changes to planner rules, profile restrictions, red-flag rules or `Store` persistence.
- No changes to `Player`; the fix belongs at the Today entry point (the only UI path that can currently push it empty).
- No change to QuickScreen start behavior when it has exercises, and no change to the safety banner or red-flag blocking.
- No new settings screen and no deep link into a specific field; reuse the existing `_Edit(true)` screen through a small helper.
- No changes to `CreateRoutineScreen` (it already has the `С нуля` action), Runner, reminders, catalogue, knowledge or Progress.
- Do not reword the existing empty-state strings; only add one new button label.

## Changes

### 1. Expose the existing gear screen to other screens

File: `lib/screens/settings.dart`.

Add a top-level helper after the imports, above `SettingsScreen`:

```dart
/// Открывает раздел «Инвентарь и ограничения» из пустого состояния плана.
Future<void> openGearSettings(BuildContext c) async {
  await go<void>(c, const _Edit(true));
}
```

Keep `_Edit` and `SettingsScreen` unchanged; `openGearSettings` only wraps the existing navigation.

### 2. Make the empty Today state and QuickScreen state actionable

File: `lib/screens/today.dart`.

- In `TodayScreen.build`, change the hero buttons to require a non-empty plan:
  - compute `final canStart = items.isNotEmpty && !s.redFlags;` after `items = s.todaySession`;
  - use `onPressed: canStart ? ... : null` for both the `s.doneToday` `OutlinedButton` and the normal `FilledButton.icon`;
  - keep the labels, icons and `doneToday`/`redFlags` branches unchanged.
- Add a defensive guard at the start of `TodayScreen._start`:
  `if (items.isEmpty) return;` before `startGuarded(...)`. This keeps a future caller from passing an empty list to `Player`.
- Add a private `_EmptyPlan` widget near `PlanRow`:

```dart
class _EmptyPlan extends StatelessWidget {
  final String text;
  const _EmptyPlan(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => openGearSettings(context),
          icon: const Icon(Icons.tune),
          label: const Text('Открыть настройки'),
        ),
      ],
    ),
  );
}
```

Use `Открыть настройки` rather than a longer label so the button fits at 360 px with 1.4 text scale.

- Replace the Today empty card's `Padding`/`Text` (`lib/screens/today.dart:120-126`) with:
  `const _EmptyPlan('По вашим ограничениям подходящих упражнений не нашлось. Измените инвентарь или зоны в настройках.')`.
  Keep the surrounding `AppCard` and its `padding: EdgeInsets.symmetric(vertical: 8)` unchanged; `_EmptyPlan` replaces the old 16 px padding.
- In `QuickScreen`:
  - make the screen react to store changes while it is open: either wrap the existing `StagePage` return in `ListenableBuilder(listenable: Store.I, builder: (context, _) { ... })` or rename the current `build` body to `_build(BuildContext context)` and add `Widget build(BuildContext context) => ListenableBuilder(listenable: Store.I, builder: (context, _) => _build(context));`. This ensures that after saving equipment/limitations and popping `_Edit`, the quick list is recalculated. Today is already rebuilt by `Shell`'s `ListenableBuilder`.
  - replace the QuickScreen empty `Padding`/`Text` (`lib/screens/today.dart:631-632`) with `const _EmptyPlan('По вашим ограничениям ничего не нашлось.')` inside the existing `AppCard` column.
  - keep `stage: items.isEmpty ? const SizedBox() : ...` and `bottomBar: items.isEmpty ? null : ...` unchanged; an empty QuickScreen still has no start button.
- The settings button in `_EmptyPlan` stays visible under `redFlags`: it only opens equipment and limitations and does not start tests or workouts. Safety mode remains exactly as plan 008 defines it.

### 3. Localization

Append the new key to `tool/en/ui.tsv` (UTF-8 without BOM, `key<TAB>translation`, CRLF); do not modify existing entries:

| Russian | English |
|---|---|
| `Открыть настройки` | `Open settings` |

Run `node tool/l10n_ui.js` and commit the regenerated `lib/l10n_en.dart` with the source change.

## Tests

Add to `test/usability_test.dart`.

1. Give `boot` an optional test store so an empty planner can be injected without touching production code:

```dart
Future<void> boot(WidgetTester t, {bool onboarded = true, Store? store}) async {
  size(t, 360, 740);
  Store.I = store ?? Store(Content.I);
  await Store.I.load();
  Store.I.onboarded = onboarded;
  await t.pumpWidget(const OporaApp());
  await settle(t);
}
```

2. Add test-only subclasses near the helpers, importing `package:opora/logic/planner.dart`:

```dart
class _EmptyPlanStore extends Store {
  _EmptyPlanStore(super.c);

  @override
  Planner get planner => _EmptyPlanner(
    c,
    profile,
    state,
    progress,
    swaps,
    focus,
    pinned,
    pain: {for (final e in pain.entries) e.key: e.value.state},
  );
}

class _EmptyPlanner extends Planner {
  _EmptyPlanner(
    super.c,
    super.p,
    super.state,
    super.progress,
    super.swaps,
    super.focus,
    super.pinned, {
    super.pain,
  });

  @override
  List<PlanItem> session(int week, int index) => const [];

  @override
  List<PlanItem> quick(String ctx, int minutes, int seed, {int sets = 1}) => const [];
}
```

Adjust the super-parameter syntax to whatever `dart analyze` accepts for this codebase's SDK; the intent is only to make `session` and `quick` return no items while leaving the real `Planner` behaviour for `weak` and other fields.

3. Add two widget tests:

- `сегодня без упражнений не начинает тренировку и ведёт к настройкам`:
  - `await boot(t, store: _EmptyPlanStore(Content.I));`
  - expect `Начать тренировку` is present and its `FilledButton.onPressed` is `null`;
  - tap `Начать тренировку` and settle; expect `find.byType(Player)` finds nothing (import `package:opora/screens/player.dart`);
  - scroll to `Открыть настройки` with the existing vertical scrollable finder, lift it clear of the pinned app bar, tap it, settle;
  - expect the `Инвентарь и ограничения` app bar title is visible.
- `короткая подборка без упражнений ведёт к настройкам`:
  - `await boot(t, store: _EmptyPlanStore(Content.I));`
  - scroll to the `За рабочим столом` quick tile, tap it, settle;
  - expect `По вашим ограничениям ничего не нашлось.`, no `FilledButton` with `Начать`, and `Открыть настройки`;
  - tap `Открыть настройки`, settle, and expect the `Инвентарь и ограничения` app bar title.

Existing tests for normal Today/QuickScreen plans and the safety tests must stay green. The new button must fit the 360 px / 1.4 text-scale viewport used by `boot`.

## Verification

Run from `C:\src\lfk` (prefix Flutter with `& C:\src\flutter\bin\flutter.bat` if it is not on `PATH`):

```sh
node tool/l10n_ui.js
flutter analyze --no-pub
flutter test test/usability_test.dart test/safety_test.dart
flutter test --no-pub
```

Expected: `missing 0` from the localisation script, `No issues found!` from analyze, and all tests pass (visual tests may remain skipped without `OPORA_SHEET`/`OPORA_SHOTS`).

If a device is available, a quick manual check: an empty plan shows disabled start on Today, and both Today and an empty QuickScreen show `Открыть настройки`, which opens `Инвентарь и ограничения`. Do not run Gradle or read `android/key.properties`.

## Commit

Single commit for the UI changes, localisation and tests:

`Prevent starting an empty workout plan` — `lib/screens/settings.dart`, `lib/screens/today.dart`, `tool/en/ui.tsv`, generated `lib/l10n_en.dart`, `test/usability_test.dart`.

Do not create a separate tests commit. Include the repository's `Co-authored-by: Perplexity <noreply@perplexity.ai>` trailer. Commit only these paths; leave `plans/` untracked, do not push unless asked.
