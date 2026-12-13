# Echoes of the Veil · The Tide Remembers

16 оригинальных камерных тем без ударных, битов, внешних сэмплов и записей.
В главном меню мотив ля–ре–фа–ми звучит на фортепиано и возвращается в гавани;
в эпилоге тот же вопрос отвечает себе мажором. Дневная улица и деревня
светлее благодаря флейте и нейлоновой гитаре. Завеса и тоннели не шумят:
натянутые ноты и стеклянные обертоны оставляют место голосам и шагам.
В бою быстрые смены гармонии и смычки ведут движение. У босса длинная дуга
от низкого голоса к верхнему регистру, а не ударная петля.

У каждой темы четыре выписанные фразы и изменённая реприза. В сборке остаются
те же 16 игровых идентификаторов. При коротких переходах звук не обрывается:
громкость плавно передаётся между двумя плеерами, а вернувшаяся тема продолжает
воспроизведение. Стандартные настройки громкости и сохранения не меняются.

Исходники партитуры и инструментов: `tools/music/compose.py`,
`tools/music/chamber.py`. Для рендера нужны Python, numpy, scipy и FFmpeg
с libvorbis. Сгенерированные OGG лежат в `assets/music/`.
Техническая проверка: `python3 tools/music/check_score.py` и
`godot --headless --script tools/score_player_probe.gd`.

## Предыдущий эксперимент: A Light Across Greyford

В предыдущей сборке заменялся только `title.ogg`. Это новое исполнение оригинального мотива, а не
ремастер старого файла: сначала играет камерное пианино, затем вступают
виолончели. В партитуре 24 такта с дышащим темпом, паузами и изменением динамики.
Без ударных и синтезированных инструментов. Остальные 15 тем не менялись.

Записи: Knight Upright Piano (Simon Dalzell / Ivy Audio,
[Versilian Community Sample Library](https://github.com/sgossner/VCSL));
Cello Section, sustains (Versilian Studios,
[VSCO 2 Community Edition](https://github.com/sgossner/VSCO-2-CE)).
Обе библиотеки: [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
Сборка содержит только сведённую композицию, не исходные WAV.

Партитура, рендер и точные пути/ревизии исходных записей:
`tools/music/recorded_title.py` и `tools/music/recorded_title_sources.json`.
Запустить `python3 tools/music/recorded_title.py ПАПКА_С_WAV`.
Перед рендером скрипт сверяет размер и Git SHA каждой записи.

## Текущая тестовая тема меню: Hiraeth

“Hiraeth” by Scott Buckley, [official source](https://www.scottbuckley.com.au/library/hiraeth/).
Licensed under [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/).

В меню используется полная композиция композитора, не короткая петля
и не рендер MIDI. Для игры её перекодировали в Vorbis, понизили громкость
на 2,4 дБ и добавили плавный вход на первые 250 мс. Имя автора и лицензия
видны в главном меню; дорожки остальных сцен не менялись.
SHA-256 скачанного авторского MP3:
`f790c7d53b8d802981ff7cdd8c59e22cdfe103ea66aba296c6cf1a65fe7fcf01`.
