# ДВОР: с какого файла начинать задачу

Пути ниже относительно `game/`. Сначала откройте нужную строку, затем тест. Поиск конкретного метода: `rg -n '^(static )?func имя\(' game` из корня. Чтение всего `game.gd` не требуется для отдельной правки дневника, погоды или физики падения.

| Задача | Первый файл | Что проверяет изменение |
|---|---|---|
| Запуск, открытие слота, вход в игру | `startup.gd` (`main.tscn` → `startup.gd`) | `tools/startup_test.gd`, `tools/save_slots_test.gd` |
| Освещение парка, суточные оттенки и износ покрытий | `world/lighting_cycle.gd`, `world/surface_wear.gdshaderinc`, `visual_weather.gd`, `yard_*gdshader` | `tools/park_material_light_test.gd`, `tools/weather_test.gd` (численные проверки), `tools/desktop_graphics_review.gd` (настоящие кадры) |
| Личный добровольный круг (только сессия; зачёт обычного завершённого подхода) | `core/practice_circuit.gd`, `ui/practice_circuit_view.gd`, `core/training_progress.gd` | `tools/practice_circuit_scene_test.gd` |
| Подсказка прогулки: ближайший свободный турник, реальный турнирный календарь | `ui/walking_guidance.gd`, `core/hud_status.gd` | `tools/walking_guidance_scene_test.gd` |
| Цикл игрока и связи подсистем | `game.gd` | `tools/gameplay_test.gd`, `tools/apparatus_controls_test.gd` |
| Снаряды, упражнения и требования к тренировкам | `station_layout.gd`, `training_balance.gd` | `tools/station_test.gd`, `tools/training_balance_test.gd` |
| Личная карьера, соревнования, награды | `sport_meet_controller.gd`, `sport_meet.gd` | `tools/meet_career_test.gd`, `tools/competition_wallet_test.gd` |
| Позинг: реальные NPC, временный костюм, 12 авторских поз и локальные выплаты | `core/posing_controller.gd`, `athlete_modules/posing_motion.gd`, `world/posing_stage.gd` | `tools/posing_stage_test.gd`, `tools/posing_stage_native.gd` |
| Турниры: компактная таблица текущих и прошлых результатов, общие колонки и фокус | `competition_panel.gd` | `tools/tournament_standings_density_test.gd`, `tools/tournament_content_witness.gd` |
| Газон · двухнаправленная фототекстура без сетки повторов, High/Ultra | `environment/grass_photoscan.gdshaderinc`, `weather_surface.gdshader` | `tools/grass_photoscan_test.gd` |
| Темп, усилие и длительность подхода | `core/set_plan.gd`, `core/set_plan_panel.gd` | `tools/set_plan_controls_test.gd`, `tools/set_plan_scene_test.gd` |
| Утомление и честная доза для восьми мышечных групп | `training_dose.gd`, `anatomical_physique.gd` | `tools/muscle_development_test.gd`, `tools/regional_training_test.gd` |
| Дневник: навигация, фильтры, пять страниц | `record_book.gd` | `tools/journal_test.gd` |
| Дневник: компактные строки рекордов, адаптивные колонки и фокус | `record_book.gd`, `journal/record_layout.gd` | `tools/journal_compact_records_test.gd`, `tools/compact_journal_witness.gd` |
| Цели зала и колец (34 упражнения, единицы и допустимые веса) | `progression.gd`, `journal/record_data.gd` | `tools/progression_test.gd`, `tools/gym_goal_scene_test.gd`, `tools/journal_test.gd`, `tools/advanced_iron_goal_scene_test.gd` |
| Дневник: как считаются рекорды, история и рейтинг | `journal/record_data.gd` | `tools/journal_test.gd` |
| Дневник: адаптивное окно, таблицы и график | `journal/record_layout.gd` | `tools/journal_test.gd`, `tools/desktop_navigation_test.gd` |
| Статические фасады, пешеходный переход и отдельный въезд в гаражный двор | `world/residential_facade.gd`, `world/street_court.gd`, `campus_dressing.gd` | `tools/residential_facade_test.gd`, `tools/street_court_sightline_test.gd`, `tools/static_street_review.gd` (виды Vulkan без персонажей) |
| Сухой плиточный пол 22×15 м внутри зала | `environment/hall_rubber.tres`, `environment/hall_rubber.gdshaderinc` (метры, сцепление слоёв), `assets/hall/rubber_micro.png` | `tools/hall_rubber_test.gd`; оригинальный тайл воспроизводится `tools/asset_sources/hall_rubber_grain.py` |
| Силовой зал: маркированный запас на существующих стойках, парные гантели, обивка, дуб и боковой свет | `world/stored_iron.gd`, `world/lifting_room_art.gd`, `environment/hall_pad.gd`, `environment/clerestory_keys.gd`; лицензии: `assets/hall_finishes/SOURCES.md` | `tools/lifting_room_art_test.gd`, `tools/hall_day_fill_test.gd`, `tools/hall_clerestory_test.gd`, `tools/sleeve_capacity_test.gd` |
| Штампованные створки гаражей (только отделка) | `environment/pressed_door_leaf.gd`, `environment/door_enamel.gdshader` | `tools/street_court_sightline_test.gd`, `tools/garage_leaf_test.gd` |
| Геометрия двора и оборудование | `yard.gd`, `workout_park.gd` | `tools/park_test.gd`, `tools/campus_scenery_test.gd` |
| Живой двор: ветер, кроны, ласточки, городской звук и скрип под нагрузкой | `environment/courtyard_wildlife.gd`, `environment/district_foley.gd`, `environment/wind_field.gdshaderinc` | `tools/living_environment_test.gd`, `tools/visual_audio_test.gd` |
| Спортмагазин: опорные полки, маркированная упаковка, прилавок и локальный свет | `world/sports_shelf.gd`, `environment/retail_pack.gd`, `environment/retail_finish.gdshader`; источники: `assets/retail/SOURCES.md` | `tools/sports_shelf_art_test.gd` (в т. ч. лучи по реальным передним граням), `tools/shopfront_navigation_test.gd`, `tools/shops_test.gd` |
| Продуктовая лавка: заполненные полки, четыре ценника из реального каталога, прозрачный работающий визуальный холодильник | `world/grocer_display.gd`, `environment/grocer_products.gd`, `assets/grocer_art/SOURCES.md` | `tools/grocer_display_test.gd`, `tools/shopfront_navigation_test.gd`, `tools/shops_test.gd` |
| Аллея: 4 исходных CC0 дерева, уровни детализации и ветер | `world/specimen_trees.gd`, `assets/broadleaf/SOURCES.md` | `tools/specimen_trees_test.gd` |
| Время суток, освещение, качество | `visual_weather.gd` | `tools/weather_test.gd`, `tools/graphics_test.gd` |
| [Автофронты, влажность, ветер и реакции жителей](docs/WEATHER.md) | `weather/climate.gd`, `weather/resident_response.gd`; сервер: `online/host_climate.py` | `tools/climate_cycle_test.gd`, `tools/weather_resident_test.gd`, `online/test_climate.py` |
| Дождь и снег: CPU/GPU, положение, помещение | `weather/precipitation.gd` | `tools/weather_test.gd` |
| NPC: размещение, занятия и прогресс | `npc_crowd.gd`, `npc_training.gd` | `tools/npc_test.gd`, `tools/live_population_test.gd` |
| NPC: живое общение о настоящих рекордах (одни условия, без изменения записей) | `npc/leisure.gd`, `npc/paired_record_chat.gd`, `npc_conversation_bank.gd` | `tools/npc_paired_record_chat_test.gd`, `tools/npc_conversation_test.gd` |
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

- **Оформление до главного меню**: ранний знак в `project.godot`, первый контрол в `main.tscn`, чистая отрисовка `ui/entrance/club_door.gd`; `startup.gd` только подключает её к уже существующему Windows updater. Проверка целостности осталась в `tools/desktop_update_test.gd`.

Показатели атлета (Tab и кнопка «Инструменты») → `ui/athlete_dashboard.gd` → `tools/tab_dashboard_accept.gd`. Tab → «Мышцы»: сравнение и сортировка только показанных десятых → `ui/dashboard_muscle_overview.gd`, `tools/dashboard_muscle_overview_witness.gd`. Выбор тренировочного веса у снаряда → `ui/station_workbench.gd` → `tools/station_workbench_accept.gd`. Совместный возврат фокуса и доступность рюкзака → `tools/ui_combined_focus_test.gd`, `tools/inventory_content_witness.gd`.

Северные верхние окна зала: `district_map.gd:north_hall_wall` сохраняет старые препятствия для камеры/движения независимо от раздельной геометрии реальных простенков и прозрачных стёкол. Проверка: `tools/hall_clerestory_test.gd`.

Дневная подсветка силового зала: две существующие группы в `district_map.gd:room_light`, плавное возвращение к исходной ночной мощности в `workout_park.gd:set_night`; контроль `tools/hall_day_fill_test.gd`.

Плавный выход из статических подходов и опора стоп на мат: `athlete_modules/static_release.gd`, `athlete_modules/static_release_timing.gd`, `athlete_modules/visual_mat_support.gd` → `tools/static_exit_continuity_review.gd`, `tools/static_exit_mat_probe.gd`, `tools/static_exit_sole_review.gd`.

Физическое ограничение дисков жима и приседа (480 мм на сторону, запас под замок, до 525 кг) → `plate_load.gd`, `ui/station_workbench.gd`, `core/session_save.gd`, `online/host_protocol.py` → `tools/sleeve_capacity_test.gd`, `tools/station_workbench_accept.gd`, `online/test_host.py`.

Опора при отжиманиях на видимый мат/резину и различие лёгкого/предельного усилия → `athlete_modules/pushup_support.gd`, `athlete.gd` → `tools/exercise_motion_test.gd`, `tools/animation_test.gd`. Не менять физический счёт при визуальной коррекции.

Парк: лицензированные CC0 PBR-материалы и раздельные кроны High/Ultra → `assets/park_cc0/SOURCES.md`, `environment/spray_canopy.gd`, `environment/scenery_resources.gd`, `weather_surface.gdshader` → `tools/park_material_reboot_test.gd`, `tools/park_test.gd`, `tools/living_environment_test.gd`.

Регулируемое усилие при подготовке подхода → `core/set_plan.gd`, `core/set_plan_panel.gd`, `core/exercise.gd` → `tools/explosive_effort_test.gd` (`-- --matrix`), `tools/set_plan_controls_test.gd`, `tools/set_plan_scene_test.gd`.

Уличный резиновый корт: `environment/court_epdm.gdshaderinc`, `assets/court_rubber/SOURCES.md`, `tools/court_epdm_test.gd`; фактура 2 × 2 м и физические швы, High/Ultra.

Физические весы убраны: прежние показатели состава тела и текущих индексов находятся в «Tab → Сила и нагрузка». Упражнения на полу сохраняют обычную F-проверку свободного места. `tools/retired_floor_scale_test.gd`, `tools/tab_dashboard_accept.gd`, `tools/height_purchase_scene_test.gd`.

* High/Ultra clear daylight: true CC0 HDR sky hemisphere (`world/daylight_sky.gd`, `assets/sky/SOURCES.md`, `yard_sky.gdshader`) follows the original directional sun. Weather/night/low presets continue with the procedural sky. Regression: `tools/daylight_sky_test.gd`.

* Apartment exterior finish (High/Ultra): `world/residential_facade.gd`, `environment/mineral_residential.gdshader`, `environment/apartment_pane.gdshader`, `assets/urban_finish/SOURCES.md`. Original ImageGen-authored textured mineral render and room/curtain parallax in existing real recessed windows; existing exact Low/Medium material fallback. Tests `tools/residential_facade_test.gd`, `tools/urban_finish_test.gd`.

* Exterior deciduous belt High/Ultra: `world/tree_belt.gd`, `assets/broadleaf/belt_woodland.gltf`, `assets/broadleaf/SOURCES.md`, `tools/tree_belt_test.gd`. True 3D UV-preserving reduced timber, 431 spatial leaf clusters and directional shadows. No new textures, blockers, conifer replacements, or Low/Medium changes.

Гриф, втулки, замки и открытая опора жима: `world/bar_hardware.gd`, `tools/bar_hardware_test.gd`. Габариты и массы задаёт существующий `plate_load.gd`; геометрия крепления не меняет столкновения, позы и правила нагрузки.

- D7 sole default appearance: `athlete_modules/cz_d7_asset.gd` verifies and caches the licensed compressed GLB; `cz_d7_visual_candidate.gd` maps the existing 44 driver to the visible 39-bone source and per-athlete morphs; `cz_d7_floor_hand_support.gd` and `pushup_support.gd` refine measured support; `d7_hair_variants.gd` and `assets/cz_d7/d7_skin.gdshader` handle actual new grooming and PBR/UV appearance without the retired visual mesh. Keep old career/network schema; validate every real exercise, 30 NPCs, wardrobe/mirror, and native Windows before widening scope.

Squat racks 9–11: `world/squat_return_display.gd` remembers only the last observed load in this scene. The player supplies an exact ordered stack; residents publish a scalar and use the same canonical castings as their carried bar. An unobserved rack has no invented load. `world/squat_saddle.gd` supports the shaft inboard of the first disk from the original rear uprights. Neither file owns occupancy, saves, collision, strength or network state. `tools/squat_return_test.gd` checks 198 loads, triangle separation, six shaft seats and ownership cases.

- Editorial native launcher: `tools/launcher_view.py` (actual Tk controls), `tools/launcher_hero_art.py` (generated base64 PNG data, not handwritten UI logic; original art and two exact crops), `tools/launcher.py` and `tools/test_launcher.py`. PyInstaller includes the asset without additional packages; updater protocol and existing installation repair preserved.

Gym frame fabrication: `world/gym_frames.gd`, `environment/gym_powder_coat.gdshader`, `tools/gym_frames_test.gd`. Three squat cages have 144 real 26-mm through-bores and 48 hex footing fasteners. The 51 stationary beam envelopes come from #726; the 18-pair, six-tier dumbbell shelf, its contact rails/tickets, the bent Scott EZ bar and both lined cradles are deliberately untouched.

- Настройки ПК / F3: `desktop_settings_panel.gd` (общий фактический экран), `ui/editorial/settings_dialog.gd` (встроенный в сцену компактный экран меню без DPI-проблем), `ui/editorial/settings_visual.gd` (отдельная визуальная тема), `ui/modal_density.gd` (размеры). Проверки: `tools/desktop_test.gd`, `tools/compact_modal_accept.gd`, `tools/editorial_settings_accept.gd` (реальный вход, сохранение FPS/HUD, 800×600/130%).
Outdoor frame fabrication: `world/outdoor_mounts.gd`, `yard_metal.gdshader`. The 5 bars and 5 dip stations retain the authored handrail meshes and station movement blockers; chamfered flanges, socket welds, washers and real hex heads live under the existing blocked post footprints. Native A/B and actual render geometry: `tools/outdoor_mounts_test.gd`, `tools/outdoor_mounts_native.gd`.

- Wardrobe layout and preview-local framing: `core/wardrobe.gd` owns choices/save, `ui/wardrobe_density.gd` adapts actual controls and focus; `yard.gd` applies the horizontal preview offset only while the locker is open.

**Neighbourhood outings / long-running NPC headings.** Go to `npc/neighborhood_rounds.gd` for the civilian itineraries, `npc/leisure.gd` for arrival/return, and `npc/roster.gd::persist` for outgoing-only heading bounds. Checks: `tools/resident_rounds_contract_test.gd`, `tools/resident_rounds_witness.gd`, `tools/rounds/run_lan.py`; see `docs/NPC_NEIGHBORHOOD_ROUNDS.md`. These paths do not change playable equipment, character appearance or the host validator.
