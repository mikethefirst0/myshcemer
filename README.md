# Мышцемер

Домашние тесты мышц, упражнения с анимацией и личная программа укрепления. Flutter, работает офлайн, без аккаунта.

## Сборка

```bash
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
flutter build web --release --no-web-resources-cdn
flutter build windows --release
```

Windows собирается на Windows с Visual Studio (C++), iOS и macOS собираются на Mac. Готовый сценарий для GitHub Actions: `.github/workflows/build.yml`.

## Устройство

| Папка | Что внутри |
|---|---|
| `tool/*.txt`, `tool/figs.py` | Исходный контент: мышцы, тесты, упражнения, статьи, литература, анимации |
| `tool/build_content.py` | Проверяет контент и собирает `assets/data/content.json` |
| `lib/anim/figure.dart` | Движок векторной фигуры |
| `lib/logic/scoring.dart` | Перевод результатов тестов в оценку мышцы |
| `lib/logic/planner.dart` | Подбор тренировки и прогрессия |
| `lib/logic/store.dart` | Данные пользователя |

APK подписан ключом `android/app/opora.jks`, пароль лежит в `android/key.properties`. Git их не хранит. Сохраните оба файла и не публикуйте: без них обновление не встанет поверх старой версии. Если ключа нет, сборка возьмёт отладочную подпись.

## Лицензии материалов

- Рисунки дополнительных упражнений: [flow-exercise-dataset](https://github.com/ozansozuozgit/flow-exercise-dataset), CC0, данные MIT © 2026 Hasan Emir Yıldırım
- Тексты дополнительных упражнений: [exercises-dataset](https://github.com/hasaneyldrm/exercises-dataset), MIT
- Карта мышц: [react-native-body-highlighter](https://github.com/HichamELBSI/react-native-body-highlighter), MIT © 2022 ELABBASSI Hicham
- Шрифт Golos Text, SIL OFL 1.1 (`assets/fonts/OFL.txt`)

Приложение не ставит диагноз и не заменяет врача.
