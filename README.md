# Revelation · Бар

Панель со временем, тегами, треем и плеером на каждом экране. Зависимости — `services`.

Для отдельных функций в Arch Linux используются пакеты `playerctl`.

Это самостоятельный репозиторий модуля для Revelation Control. Скопируй его в каталог с репозиториями под именем `revelation-bar`. После установки Control выполни из корня модуля

```bash
~/.local/bin/revelation install --source "$(dirname "$PWD")" bar
~/.local/bin/revelation start
```

Менеджер собирает зафиксированную в Git версию. В локальном режиме используется HEAD. Для обновления и удаления доступны `revelation update bar` и `revelation remove bar`. Другие модули могут требовать этот компонент. Список зависимостей показывает `revelation status`.

## Устройство модуля

В `module.json` хранится контракт версии 1. Точка входа — `BarModule.qml`. Содержимое `profile/` попадает в общий профиль Quickshell только после выбора модуля. Изменения в контракте требуют обновления каталога в репозитории Control.

Проверка программ на Rust

```bash
cargo test --offline --locked --all-targets
```

Исходная версия выделена из `dogma03/sandy-shell` на коммите `de6e0cf`. Там сохранена история до разделения.
