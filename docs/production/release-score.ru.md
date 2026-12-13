# Echoes of the Veil · саундтрек 1.0

Вместо шестнадцати временных синтетических тем в игре звучат одиннадцать
полных композиций Скотта Бакли. Шестнадцать игровых назначений остаются:
ближайшие по настроению локации и разговоры могут делить одну запись,
не перезапуская её при переходе.

| Сцена | Композиция |
|---|---|
| Главное меню | [Hiraeth](https://www.scottbuckley.com.au/library/hiraeth/) |
| Грейфорд днём, ферма | [Echoes Of Home](https://www.scottbuckley.com.au/library/echoes-of-home/) |
| Город после сумерек | [In Search Of Solitude](https://www.scottbuckley.com.au/library/in-search-of-solitude/) |
| Интерьеры, деревня, Джона | [A Kind Of Hope](https://www.scottbuckley.com.au/library/a-kind-of-hope/) |
| Завеса и Мара | [Signal to Noise](https://www.scottbuckley.com.au/library/signal-to-noise/) |
| Обычный бой | [Katabasis II](https://www.scottbuckley.com.au/library/katabasis-ii/) |
| Боссы | [Anabasis II](https://www.scottbuckley.com.au/library/anabasis-ii/) |
| Эпилог | [Home Was You](https://www.scottbuckley.com.au/library/home-was-you/) |
| Гавань и Хестер | [I Walk With Ghosts](https://www.scottbuckley.com.au/library/i-walk-with-ghosts/) |
| Аббатство | [Katabasis I](https://www.scottbuckley.com.au/library/katabasis-i/) |
| Тоннели | [The Long Dark](https://www.scottbuckley.com.au/library/the-long-dark/) |

**Музыка:** Scott Buckley, [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).
Ссылка на источник каждой записи — в таблице выше. Музыка не меняет своего
лицензионного статуса вместе с кодом или графикой игры. Изменения для сборки:
выравнивание громкости без сжатия динамики, очень короткие плавные края,
ресемплинг и кодирование в Ogg Vorbis. Записи не обрезаны до фрагментов.

## Сборка и проверка

1. Установить Python ≥ 3.11, curl, FFmpeg с libvorbis и ffprobe.
2. Перед первым импортом Godot выполнить `python3 tools/music/install_score.py`.
   Скрипт проверяет SHA-256 авторских MP3; если мастер поменялся, сборка
   останавливается, а не подхватывает новую версию без проверки.
3. Для автономной сборки с уже скачанными мастерами:
   `python3 tools/music/install_score.py --offline --cache ПАПКА`.
   Все готовые игры уже содержат OGG и запускаются без сети.
4. `python3 tools/music/check_score.py` проверяет кодек, длительности,
   авторство и происхождение. `tools/score_player_probe.gd` проверяет
   воспроизведение, паузу старого плеера, общие записи и переход в бою.
   Перед распространением приложить атрибуцию:
   `python3 tools/music/install_score.py --check --credits MUSIC-CREDITS.txt`.

Синтетический прототип сохранён в истории проекта, но не попадает в сборку.
