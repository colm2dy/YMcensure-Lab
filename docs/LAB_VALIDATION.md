# Проверки и сборка

## Проверено в Linux на Dot
- Portable C: геометрия Liquid Glass (103201 размер), LRC timestamps/offset, поиск активной строки,
  учёт времени воспроизведения, границы очереди, длительность и усиление crossfade. Также
  тесты portable rules прошли с UndefinedBehaviorSanitizer.
- Tree-sitter Objective-C: синтаксический разбор новых .m/.h и теста без ошибок.
  Это синтаксическая проверка, не компиляция Apple SDK.
- Shell syntax, YAML/Info.plist parse, git diff --check.
- Упаковщик: synthetic IPA fixture, проверка стандартного и личного bundle ID, расширений,
  сохранения оригинального архива и других записей, отказ от перезаписи или неправильного ID.

## Не проверено
- Компиляция новых Objective-C изменений под UIKit/AVFoundation на Xcode и реальная установка.
  Предыдущая ветка d24d42a собиралась, но новый Lab в отдельном локальном репозитории.
- Foundation-тесты Lab state/M3U/LRC, тест Local Media и Simulator preview запускаются
  автоматически на macOS, но в Linux недоступны. На настоящем устройстве дополнительно
  проверить очередь, импорт/экспорт, плейлисты, изменение оформления, crossfade,
  приостановку при переключении приложений и отсутствие конфликта с Yandex Music.

## Первый запуск CI
Новый репозиторий должен быть **private**. На main настроена одна workflow Lab iOS tests and tweak;
она запускает тесты и clang (Xcode 26, если установлен), выкладывает только dylib в private artifact.
Workflow_dispatch с параметром preview=true дополнительно собирает standalone Simulator app.
Наследованные публикации релизов и периодическая загрузка базы отключены.
Не добавляй IPA-базу и приватные данные в Git.

    # Mac с Xcode
    bash ios-tweak/build.sh
    bash lab-preview/build-simulator.sh

    # Упаковать только с собственной уже предоставленной локальной базой
    python3 packaging/ios/package_ipa.py --base-ipa /path/to/authorized-base.ipa --dylib ios-tweak/YMcensure.dylib --out /path/to/YMcensure-Lab.ipa

    # Личная сборка: явно добавь --bundle-id <твой bundle id>.
    # Без этого параметра bundle ID исходной базы остаётся неизменным.
    # Обе IPA требуют обычной переподписи перед установкой.

## Архив репозитория
Git bundle сохраняет новую независимую историю (исходники и изменения). Для получения рабочей копии:

    git clone YMcensure-Lab.bundle YMcensure-Lab
    cd YMcensure-Lab
    git remote set-url origin https://github.com/<owner>/<new-private-repo>.git
    git push -u origin main
