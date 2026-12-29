# ДВОР · Windows PC

Нативный 64-битный Windows-экспорт, Forward+, новый профиль качества ПК. Скачай стабильный архив DVOR-Windows-x64, распакуй целиком и запусти DvorLauncher.exe (или «Запустить игру.bat»). Лаунчер сам выбирает папку игры и предупреждает, если отсутствует серверный компонент. Встроенный сервер запускается из меню игры; отдельно запускать Host.bat не требуется. Файл version.txt показывает точный номер сборки; номер также встроен в игру.

* F11: переключение полноэкранного режима; F10: VSync. Сохраняются локально.
* F3: графика и режим окна, VSync, ограничитель 60/144/240/300 FPS или без ограничения. Новый профиль по умолчанию «Средняя» и физика 60 Гц. Низкий пресет: 67% внутреннего разрешения, средний: 85%, высокий и Ultra: 100%. В F3 можно вручную выбрать 50–115% 3D; масштаб интерфейса не меняется. Низкие настройки уменьшают атлас теней, Ultra сохраняет 8192 atlas, TAA, расширенные тени/освещение и полное обновление поз NPC. Существующие явно сохранённые пресеты, частота физики и пользовательские настройки сохраняются; низкие/средние пресеты получают новые бюджеты. Сетевой протокол и симуляция 30 NPC не меняются. Реальный FPS зависит от оборудования; проверяйте в одной сцене с F3.
* Пассивный рэгдолл ПК: 20 итераций вместо 12, масса частей тела, ограничения сгибания и дополнительные контакты конечностей с корпусом, импульс и вращение от реальной точки попадания, затухание движения и пробуждение от нового контакта. Активный мотор и логика урона сохраняют прежний шаг; не меняет сетевой формат.
* Камера: затухающий пружинный отклик, плавная дуга к упавшему персонажу.
* Кооператив: кнопка «Кооператив» в главном меню. Вставь свою приватную ссылку целиком; ключ не сохраняется на диске. SHA встроен в пакет игры. Сервер требует идентичный SHA сборки: при игре вдвоём используйте Windows и Web сборки одного коммита, опубликованного сервером. Сервер не требует платного хостинга. Локальные и сетевые слоты разделены.
* Браузерный экспорт сохранён. PC-рендеринг и параметры пассивного рэгдолла не включаются на Web. Windows-экспорт проверяется CI; ручной тест на физическом Windows-компьютере обязателен перед релизом.

### Лаунчер и проверка состояния

`DvorLauncher.exe` — рекомендуемая точка входа. Кнопка «Проверить обновления» сверяет последний стабильный релиз и SHA-256 каждого управляемого файла. «Обновить» запрещает замену файлов, пока запущена игра, затем запускает отдельный проверенный обновлятор; после установки он открывает лаунчер заново. Диагностика выполняет headless smoke test Godot. Во время игры лаунчер отслеживает PID процесса, код завершения и ошибки в `dvor-session.log`. Файлы `launcher.log`, `launcher-health.json`, `launcher-update-status.json` и `dvor-diagnostic.log` сохраняют состояние и пригодны для отправки при сообщении об ошибке.

# Собственный ПК-сервер без браузерной сборки
Распакуй архив целиком. Установи Python 3 и cloudflared, запусти Host.bat. Перед переносом старого мира останови предыдущий сервер, сделай резервную копию и перенеси его online/data в новую папку online/data. Оба игрока используют один и тот же архив. Вставь свою ссылку HOST в игру; девушке отправь только GUEST. В этом режиме браузерный автоапдейтер выключен. Для обновления останови сервер, сохрани online/data и замени сборку обоим игрокам.
Ultra на Forward+: все фонари района, до 12 фонарей с тенями, солнечные тени до 105 м, 128 шагов экранных отражений. 30 индивидуальных лиц с десятью стилями растительности.

## Хост прямо из игры (Radmin VPN / LAN)

1. Распакуйте весь Windows-архив на обоих ПК. DvorServer.exe должен лежать рядом с Dvor.exe. Устанавливать Python не нужно.
2. Подключитесь к одной сети Radmin VPN. Хозяин нажимает «Создать сервер», выбирает свой адрес Radmin (обычно 26.x.x.x), порт TCP 8765 и запускает сервер. Для домашней LAN можно выбрать соответствующий локальный IP.
3. Хозяин копирует приглашение гостя кнопкой «Копировать приглашение». Гость вставляет его в «Подключиться». Ключ в приглашении служит паролем; передавать его только другу. Используйте одну и ту же сборку.
4. Если Windows спрашивает разрешение для DvorServer.exe, разрешите входящий TCP на выбранном интерфейсе/порту для нужной VPN-сети. Не отключайте брандмауэр и не пробрасывайте порт в Интернет.
5. Сетевой мир хранится в user://local_host/world; одиночные слоты и старые внешние серверные данные не переносятся автоматически. Для продолжения выберите тот же сетевой слот.
6. Вернитесь в меню после подтверждения сохранения и нажмите «Остановить сервер». Сервер работает, пока хозяин находится в игре или сетевом меню; закрытие игры или аварийное завершение обнаруживается дочерним процессом. Второй сервер с той же папкой запрещён.

Сервер использует существующий WebSocket-протокол. Не требуется облачный сервис. Соединение ws:// не шифруется самим приложением — используйте доверенную VPN/LAN, а не открытый Интернет.

## Единые настройки ПК

В главном меню и F3 доступны размер окна, развёрнутый/полноэкранный режим, чувствительность, FOV, инверсия и общая громкость. Параметры локальны, старые значения графики сохраняются. F11 переключает безрамочный полный экран. В Ultra добавлена объёмная дымка в ясную погоду и снег. При использовании отдельного Host.bat можно указать существующую папку данных первым аргументом, не копируя мир. Для внешнего Интернета используйте HTTPS; HTTP поддерживается только для локальных IP и доверенных VPN (включая Radmin).

## Быстрый запуск из исходников, если CI не собрал EXE

На обоих компьютерах распакуйте одну и ту же копию исходников. Установите Python 3.11+ и скачайте Godot 4.7.2 Standard для Windows x64 (не .NET). Положите Godot_v4.7.2-stable_win64.exe рядом с START_GAME.cmd либо задайте GODOT_EXE полным путём к движку. Запустите START_GAME.cmd; если рядом имеется готовый Dvor.exe, будет запущен он. Для проверки исходников уберите старые экспортированные сборки из этой папки.

При первом запуске лаунчер проверяет импорт Godot и при необходимости ставит aiohttp в отдельное окружение .godot/coop-venv. Без aiohttp возможен вход гостем или одиночная игра, но не создание сервера из исходников. Лог импорта: .godot/dvor-import.log, лог игры: .godot/dvor-game.log. Версия исходников рассчитывается из содержимого игровых скриптов, ресурсов и сервера; она отличается от SHA готового экспорта, поэтому не смешивайте исходники и EXE. Для кооператива используйте одинаковый режим и одинаковые файлы на обоих ПК.

## Размер окна

В настройках ПК выберите «Оконный» и «Разрешение окна»: 1280×960 или 1920×1080. Размер сохраняется между запусками; при недостаточной рабочей области монитора окно пропорционально уменьшается. Alt+Enter / F11 переключают полноэкранный режим, не сбрасывая выбранный размер окна. Внутренний интерфейс сохраняет базовый холст Full HD и масштаб 85%.

## Automatic Windows updates

Download and extract a complete current Windows release once into a writable folder. Start Dvor.exe directly or use Запустить игру.bat. On every startup the game checks the latest tested Windows release built from main, reads its SHA-256 file manifest, and compares every managed package file (game executable, PCK, co-op server, updater, version metadata and included launch scripts). If a file is missing, damaged or out of date, the game automatically closes to the main menu, downloads only the individual files whose size or SHA-256 differs, verifies each download, installs with rollback backups, and restarts. The full ZIP remains available for first-time installation and recovery; it is not downloaded for normal updates. The updater does not replace local saves, network worlds or unknown files in the game folder. No Python or Godot installation is required. Updates run only from published stable releases after the Windows build and smoke tests pass. If GitHub is unavailable, the installed game continues to work offline. Keep the installation in a writable folder and do not run the game from inside a ZIP. Builds made before the updater helper was bundled require one complete installation once; subsequent updates are automatic.

## Благодарности и лицензии анимации / Motion capture attribution

Open Motion Project — ACCAD/The Ohio State University (Advanced Computing Center for the Arts and Design, Motion Capture Lab). Male 1 and Male 2 BVH locomotion clips are used under the Creative Commons Attribution 3.0 Unported (CC BY 3.0) license: https://creativecommons.org/licenses/by/3.0/

Original source: https://accad.ohio-state.edu/research/motion-lab/mocap-system-and-data . The motion was retargeted to D7, edited, bounded and phase-normalized into walk/run cycles for DVOR; the original BVH archives are not included. No endorsement by ACCAD or The Ohio State University is implied. Full motion provenance is provided in `docs/ACCAD_LOCOMOTION.md` inside the game resources and in the project source.

## Благодарности и лицензии причёсок / Groom attribution

Hair-card geometry and textures short02, short03, bob01: MakeHuman Community official system pack (Data Collection AB, Joel Palmius and Jonas Hauquier). Viking moustache and beard: Rehman Polanski, MakeHuman Community bodyparts05. These fitted D7 derivatives use the source CC0 1.0 terms: https://creativecommons.org/publicdomain/zero/1.0/ . Sources: https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html and https://static.makehumancommunity.org/assets/assetpacks/bodyparts05.html . Exact source provenance, adaptations and notices are included in `assets/cz_d7/groom/LICENSE.txt` inside game resources and project source. No claim is made over the original CC0 assets.

## Благодарности и материалы парка / Park environment sources

Patterned Brick Floor by Charlotte Baglioni and Small Tree 02 by Rico Cilliers (Poly Haven: https://polyhaven.com/a/patterned_brick_floor and https://polyhaven.com/a/tree_small_02), and existing Rubber004/Grass004 materials by ambientCG (https://ambientcg.com/), use CC0 1.0 terms: https://creativecommons.org/publicdomain/zero/1.0/ . DVOR packs edited texture channels and a reduced, raised-canopy tree derivative; the original high-polygon source tree is not distributed. Original source checksums, attribution, adaptations and shipped-map hashes are in `assets/park_overhaul/SOURCES.md`, `assets/park_overhaul/source_manifest.json`, `assets/park_real/SOURCES.md` and `assets/broadleaf/SOURCES.md` within the game resources and project source. No endorsement is implied, and no claim is made over the source CC0 assets.
