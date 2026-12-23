# ДВОР: с какого файла начинать задачу

Пути ниже относительно `game/`. Сначала откройте нужную строку, затем тест. Поиск конкретного метода: `rg -n '^(static )?func имя\(' game` из корня. Чтение всего `game.gd` не требуется для отдельной правки дневника, погоды или физики падения.

| Задача | Первый файл | Что проверяет изменение |
|---|---|---|
| Запуск, открытие слота, вход в игру | `startup.gd` (`main.tscn` → `startup.gd`) | `tools/startup_test.gd`, `tools/save_slots_test.gd` |
| Освещение парка, суточные оттенки и износ покрытий | `world/lighting_cycle.gd`, `world/surface_wear.gdshaderinc`, `visual_weather.gd`, `yard_*gdshader` | `tools/park_material_light_test.gd`, `tools/weather_test.gd` (численные проверки), `tools/desktop_graphics_review.gd` (настоящие кадры) |
| Цикл игрока и связи подсистем | `game.gd` | `tools/gameplay_test.gd`, `tools/apparatus_controls_test.gd` |
| Снаряды, упражнения и требования к тренировкам | `station_layout.gd`, `training_balance.gd` | `tools/station_test.gd`, `tools/training_balance_test.gd` |
| Личная карьера, соревнования, награды | `sport_meet_controller.gd`, `sport_meet.gd` | `tools/meet_career_test.gd`, `tools/competition_wallet_test.gd` |
| Темп, усилие и длительность подхода | `core/set_plan.gd`, `core/set_plan_panel.gd` | `tools/set_plan_controls_test.gd`, `tools/set_plan_scene_test.gd` |
| Утомление и честная доза для восьми мышечных групп | `training_dose.gd`, `anatomical_physique.gd` | `tools/muscle_development_test.gd`, `tools/regional_training_test.gd` |
| Усилие 0–100%, телосложение и силовой перенос | `training_effort.gd`, `core/training_progress.gd`, `npc/training_plan.gd` | `tools/effort_composition_test.gd` (30/60/120 Гц), `tools/earned_pull_milestones.gd` |
| Свежая карьера: часы реальных движений и отдыха | `tools/career_field_driver.gd` | `godot --headless --path game -s res://tools/earned_career_test.gd -- mixed 9 30`; режимы `bench/power/pull/pull_fast/dip/dip_fast` |
| Дневник: навигация, фильтры, пять страниц | `record_book.gd` | `tools/journal_test.gd` |
| Дневник: как считаются рекорды, история и рейтинг | `journal/record_data.gd` | `tools/journal_test.gd` |
| Дневник: адаптивное окно, таблицы и график | `journal/record_layout.gd` | `tools/journal_test.gd`, `tools/desktop_navigation_test.gd` |
| Границы для жителей, 30 спортсменов и 2 постоянных продавца | `npc/navigation.gd`, `npc/roster.gd`, `world/shop_staff.gd` | `tools/courtyard_population_boundary_test.gd`, `tools/shop_staff_count_test.gd` |
| Жилые фасады за воротами и нативное сравнение с улицы | `world/residential_facade.gd`, `campus_dressing.gd` | `tools/campus_scenery_test.gd`, `tools/courtyard_gate_review.gd` (Forward+, отдельные кадры новой карьеры и синтетического восстановления) |
| Геометрия двора и оборудование | `yard.gd`, `workout_park.gd` | `tools/park_test.gd`, `tools/campus_scenery_test.gd` |
| Живой двор: ветер, кроны, ласточки, городской звук и скрип под нагрузкой | `environment/courtyard_wildlife.gd`, `environment/district_foley.gd`, `environment/wind_field.gdshaderinc` | `tools/living_environment_test.gd`, `tools/visual_audio_test.gd` |
| Время суток, освещение, качество | `visual_weather.gd` | `tools/weather_test.gd`, `tools/graphics_test.gd` |
| [Автофронты, влажность, ветер и реакции жителей](docs/WEATHER.md) | `weather/climate.gd`, `weather/resident_response.gd`; сервер: `online/host_climate.py` | `tools/climate_cycle_test.gd`, `tools/weather_resident_test.gd`, `online/test_climate.py` |
| Дождь и снег: CPU/GPU, положение, помещение | `weather/precipitation.gd` | `tools/weather_test.gd` |
| NPC: размещение, занятия и прогресс | `npc_crowd.gd`, `npc_training.gd` | `tools/npc_test.gd`, `tools/live_population_test.gd` |
| Анимация атлета, форма и позы | `athlete.gd`, `body_model.gd`, `body_pose_solver.gd` | `tools/animation_test.gd`, `tools/body_dynamics_test.gd` |
| Падения при упражнениях | `combat_ragdoll.gd` (шаг/поза), `physics/fall_constraints.gd` (суставы и контакты) | `tools/pc_combat_test.gd` — это и тест релизной физики падений |
| Скин и материалы тела | `assets/body/athlete_skin.gdshader` | `tools/anatomical_body_test.gd`; визуально: `tools/skin_review.gd` |
| Кооператив, сообщения, второй атлет | `online_client.gd`, `online/host.py`, `remote_athlete.gd` | `tools/online_client_test.gd`, `online/test_host.py`, `tools/network_motion_buffer_test.gd` |
| Windows-лаунчер, обновление | `tools/launcher.py`, `tools/windows_updater.py` | `tools/test_launcher.py`, `tools/test_windows_updater.py` |

### Куда перенесена реализация

- [Сессия игрока](core/README.md): движение → `core/movement.gd`; фазы упражнений → `core/exercise.gd`; нагрузка → `core/training_progress.gd`; меню и инвентарь → `core/menus.gd`. Публичный контроллер → `game.gd`.
- [Активный мир NPC](npc/README.md): маршруты → `npc/navigation.gd`, прогресс → `npc/training.gd`, сохранение состава → `npc/roster.gd`, очередь кадров → `npc/tick.gd`.
- [Атлет, тело и движение](athlete_modules/README.md): походка → `athlete_modules/athlete_locomotion.gd`, геометрия → `athlete_modules/body_geometry.gd`, IK → `athlete_modules/body_pose_ik.gd`, материалы кожи → `assets/body/skin/`.
- Кооператив: маршрутизация → `online/host.py`; права ведущего → `online/host_authority.py`; сообщения → `online/host_protocol.py`; сокеты → `online/host_socket.py`; хранение → `online/host_storage.py`; реплика клиента → `online_client_state.gd`. Точка запуска тестов остаётся `online/test_host.py`; переносимый единый сервер собирает `online/bundle_host.py`.
- Лаунчер: управление → `tools/launcher.py`, системные операции → `tools/launcher_runtime.py`, окно → `tools/launcher_view.py`, установка обновления → `tools/windows_updater_install.py`. Анимационные сценарии → `tools/animation_cases/`, общий запуск → `tools/animation_test.gd`.

В игровых и тестовых исходниках после разделения **нет файлов свыше 1000 строк**. Под 1000 остаются цельные задачи: игровой контроллер, движение, состояние сессии, меню, расчёт нагрузки и код атлета. Пять файлов старого боевого режима оставлены как исторические исходники, а не включены в новую архитектуру.

## Инвентарь крупных исходников до выделения модулей

Снимок `1906c6fe` (исходный main для рефакторинга); **не** размеры текущих файлов. Физические строки, включая комментарии и пустые: учтён весь отслеживаемый исполняемый/шейдерный код, включая тесты. Ровно **22** файла длиннее 500 строк. Группы ниже разделяют ответственность за проверку, не обещают деление каждого файла.

| Зона проверки | Исходники >500 строк в исходном снимке |
|---|---|
| 1. Связи игровой сцены и механики | `game.gd` 4808 |
| 2. Жители | `npc_crowd.gd` 2733; `npc_training.gd` 595 |
| 3. Тело, шейдер, анимация | `athlete.gd` 2287; `body_model.gd` 1183; `assets/body/athlete_skin.gdshader` 953; `body_pose_solver.gd` 605 |
| 4. Кооператив и сохранения | `online/host.py` 1437; `online/test_host.py` 914; `online_client.gd` 719; `remote_athlete.gd` 663 |
| 5. Инструменты и проверки | `tools/launcher.py` 987; `tools/animation_test.gd` 772; `tools/windows_updater.py` 648 |
| 6. Интерфейс, окружение, физика | `record_book.gd` 1071; `combat_ragdoll.gd` 600; `visual_weather.gd` 595 |
| Исключение из продуктовой переработки | `combat_session.gd` 855; `arena_director.gd` 838; `combat_animation.gd` 763; `gang_system.gd` 674; `party_controller.gd` 600 |

Последние пять файлов хранятся для совместимости со старой разработкой, перечислены в `RETIRED_SPORT_SCOPE` в `tools/project_audit.py` и исключены обоими профилями `export_presets.cfg`. Не переносите их в новую папку без изменения экспортных фильтров. **Не путать** с `combat_ragdoll.gd`: эту физику всё ещё использует `athlete.gd`. Ресурсные JSON (в том числе сетки и захват движения), изображения, экспортные артефакты и исторические описания — не исполняемый код; механически делить их по длине не нужно.

## Как проверять

Правила проекта — [корневой AGENTS.md](../AGENTS.md). Основная платформа: Windows, Godot 4.7.2+, Forward+. Для запуска с исходниками из корня — `START_GAME.cmd` или `godot --path game`; регрессии с изолированной копией игры и отдельным `user://` — `Проверить игру.bat`. См. `tools/project_audit.py` для изолированного прогона и `.github/workflows/` в корне для CI. Успешный headless-прогон не заменяет нативный скриншот или замер производительности.

- WASD и левый стик относительно камеры → `locomotion_steering.gd`, `core/movement.gd` → `tools/camera_walk_field_test.gd` (новая одиночная карьера, физический ввод, направление движения и разворот).
### Career entry, field HUD and native launcher
- Career primary action, profile selection and network menu: `save_menu.gd`; `tools/club_layout_test.gd` checks keyboard focus, responsive layout and LAN forms.
- Mass/kcal and [I] profile: `core/hud_build.gd`, `core/hud_status.gd`, `core/menus.gd`. Live explosive effort controls: `core/set_plan_panel.gd`. Actual wardrobe head preview and save/cancel: `core/wardrobe.gd`.
- Shop shelves use wallet/catalog IDs and `shop_item_picture.gd` for their item-specific illustrations. Nearby residents use `npc/screen_nameplates.gd` for a single camera-projected, pixel-aligned name/speech block outside 3D antialiasing.
- `tools/field_ui_review.gd` checks the same three-resident camera path as the graphical comparison, plus fresh profile and both counters. CI compares real Forward+ frames with #647 and captures real Tk Windows windows on a verified package using `tools/launcher_window_review.py`.

- Ручная погрузка грифа, гантели, поясные и напольные отливки → `plate_load.gd`, `iron_casting.gd`, `dumbbell_cast.gd`, `plate_storage.gd`. Проверки: `tools/iron_load_field_test.gd` (обычная новая карьера, физические снаряды; `-- --output=<папка>` включает кадры Forward+).
### Кисти и пояс под нагрузкой
- Параллельные брусья, упор на кольцах, пальцы с гантелями и при ходьбе: `athlete_modules/body_pose_ik.gd`, `special_apparatus_motion.gd`, `athlete_modules/athlete_locomotion.gd`. Проверка: `tools/loaded_hand_anatomy_test.gd`.
- Пояс по контуру текущего тела, проушины и цепь через отверстие груза: `athlete_modules/loaded_dip_belt.gd`. Проверки: `tools/loaded_belt_clearance_test.gd`, `tools/exercise_motion_test.gd`.
- Одинаковая камера и дневной двор для сравнения с официальной сборкой №638 (1906c6f): `tools/yard_anatomy_camera.gd`; CI Animation regression → yard-matched-comparison (исходники: yard-anatomy-before / yard-anatomy-after). Это сценарная запись движка, не ручной плейтест Windows.
