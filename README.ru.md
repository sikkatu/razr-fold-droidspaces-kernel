<p align="center">
  <img src="docs/images/banner.png" alt="Droidspaces: Linux-контейнер с systemd на Motorola RAZR Fold" width="100%">
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Русский</b> · <a href="README.zh-CN.md">中文</a>
</p>

# Ядро с Droidspaces для Motorola razr fold (blanc_g)

Воспроизводимая сборка ядра GKI 6.12 с поддержкой [Droidspaces](https://github.com/ravindu644/Droidspaces-OSS) для
**Motorola razr fold 2026** (`blanc_g`, Snapdragon SM8845 «canoe», Android 16). Собирается из опубликованного
Motorola исходного тега. Ниже пошаговая инструкция: как собрать, проверить, получить root и установить.

> **Подходит ровно одной сборке телефона: `W3WBS36.36-123-2-1`** (стоковое ядро
> `6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k`). На любой другой сборке стоковые модули не совпадут.
> **Не та сборка означает bootloop.** Не прошивайте, пока не прошли проверки части C, и всегда храните бэкап текущего
> раздела `boot` (часть A).

Картинка сверху показывает цель. Что работает сегодня, написано ниже.

**Нужно только установить?** Собирать ничего не нужно: см. [Быструю установку](#quick-install).

## Статус

| | |
|---|---|
| ✅ | Собирается из тега Motorola `MMI-W3WBS36.36-123-2-1` (issue #906 в kernel-msm); все ревизии исходников зафиксированы в `TAGS.lock`. |
| ✅ | Чистая сборка (без изменений для Droidspaces) даёт те же CRC символов, что и телефон: совпали **431 из 431** стоковых модулей. |
| ✅ | Сборка с Droidspaces сохраняет это: **431 из 431**, у `rust_binder.ko` совпали все 231 импорта, расхождений в CRC Rust-символов 0. |
| ✅ | Загружается на телефоне через `fastboot boot`: подхватывается тот же набор из **535 модулей**, что и на стоке. Root через APatch работает. |
| ✅ | `droidspaces check` находит все MUST HAVE и RECOMMENDED возможности. |
| ✅ | Прошито постоянно на телефоне автора: после обычной перезагрузки контейнер Debian 13 и его терминал работают из приложения Droidspaces. **Установите ядро постоянно и перезагрузитесь до первого запуска контейнера** (см. [раздел 12](#known-issue)). |
| ✅ | Проверено внутри контейнера Debian 13: `systemctl is-system-running` = `running`, упавших юнитов нет, SysV общая память и семафоры создаются и удаляются, overlayfs и cgroup v2 есть. |
| ✅ | Docker 26.1.5 (`docker.io` из Debian 13) работает внутри контейнера с драйвером `overlay2` на cgroup v2, `docker run hello-world` проходит. Docker предупреждает, что лимиты памяти, CPU и IO недоступны: контроллеры cgroup не переданы внутрь контейнера, поэтому `--memory` и `--cpus` ничего не ограничивают. |

<a id="quick-install"></a>
## Быстрая установка: готовое ядро (без сборки)

Для тех, кому нужен только Droidspaces на этом телефоне. `boot.img` из [последнего релиза](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest) это ядро, собранное
из этого репозитория, поэтому машина для сборки и части B и C не нужны.

**Понадобится:** razr fold на сборке `W3WBS36.36-123-2-1` с разблокированным загрузчиком (разблокировка стирает
телефон), root через [APatch](https://github.com/bmax121/APatch), USB-кабель, `adb` + `fastboot` на компьютере и
[приложение Droidspaces](https://github.com/ravindu644/Droidspaces-OSS/releases). На любой другой сборке не прошивайте: стоковые модули не совпадут, и телефон уйдёт в
bootloop.

**1. Проверьте сборку и сделайте бэкап `boot`.** Бэкап это ваш откат.

```bash
adb devices                                         # the phone must be listed as "device"
adb shell getprop | grep -F W3WBS36.36-123-2-1      # must print at least one line
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "active slot suffix: $S"      # _a or _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

**2. Скачайте образ.** Возьмите `.img` и `.sha256` из [последнего релиза](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest), проверьте контрольную сумму и скопируйте
файл на телефон. Это **непропатченный** образ, root в нём ещё нет.

```bash
F=boot-blanc_g-W3WBS36.36-123-2-1-droidspaces.img    # the name of the file you downloaded
cd ~/Downloads && sha256sum -c $F.sha256              # must print: OK
adb push ~/Downloads/$F /sdcard/Download/boot_ds.img
```

**3. Пропатчьте его APatch.** На телефоне откройте APatch, нажмите **Install** (значок патча), выберите `boot_ds.img`,
введите ваш SuperKey и дождитесь «success». (Пока телефон работает на другом ядре, менеджер пишет «not installed», это
нормально.) Затем заберите результат:

```bash
P=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$P"
adb pull "$P" ~/boot_ds_apatch.img
```

**4. Прошейте в активный слот и перезагрузитесь.** Прошивайте только `boot`. Чтобы сначала проверить без записи, вместо
строки с `flash` выполните `fastboot boot ~/boot_ds_apatch.img`: следующая перезагрузка вернёт старое ядро.

```bash
adb reboot bootloader
fastboot getvar current-slot                          # prints: current-slot: a   (or b)
fastboot flash boot_a ~/boot_ds_apatch.img            # use the slot printed above
fastboot reboot
```

**5. Установите Droidspaces.** Установите APK из [релизов Droidspaces](https://github.com/ravindu644/Droidspaces-OSS/releases), дайте root и дождитесь, пока приложение
поставит бэкенд. Затем оно попросит перезагрузку: **согласитесь, она обязательна**, иначе контейнеры выходят сразу после
старта. После перезагрузки проверьте ядро и возможности:

```bash
adb shell 'su -c "uname -r; /data/local/Droidspaces/bin/droidspaces check"'
```

Ожидается: `6.12.38-android16-5-maybe-dirty-4k` и все пункты MUST HAVE и RECOMMENDED найдены (Macvlan и Process limit
отсутствуют намеренно). Затем создайте контейнер в приложении, например Debian 13.

**Если телефон не загружается или нужно вернуть стоковое ядро,** прошейте бэкап из шага 1: см. [часть F](#part-f).
После OTA-обновления это ядро перестаёт подходить телефону: не прошивайте его поверх другой сборки. Полная инструкция
ниже нужна только тем, кто хочет собрать ядро сам.

## Содержание

1. [Что это и как работает](#what-it-is)
2. [Требования](#requirements)
3. [Обзор шагов](#overview)
4. [Часть A: подготовка телефона и стоковые файлы](#part-a)
5. [Часть B: подготовка машины для сборки и получение исходников](#part-b)
6. [Часть C: сборка и проверка](#part-c)
7. [Часть D: тест на телефоне и root](#part-d)
8. [Часть E: установка и проверка Droidspaces](#part-e)
9. [Часть F: сделать постоянным и откатить](#part-f)
10. [Параметры сборки](#build-options)
11. [Что проверяют скрипты](#verification)
12. [Если контейнер выходит сразу после старта](#known-issue)
13. [Если что-то пошло не так](#troubleshooting)
14. [Структура репозитория](#layout)
15. [Открытые вопросы](#open-points)
16. [Благодарности](#credits)

<a id="what-it-is"></a>
## 1. Что это и как работает

Droidspaces запускает полноценные Linux-дистрибутивы (с systemd) в контейнерах на Android. Ему нужны опции ядра,
которых нет в стоковом ядре телефона: SysV IPC, пространства имён IPC и PID, devtmpfs, очереди сообщений POSIX и
несколько модулей netfilter (полный список в `configs/droidspaces.fragment`).

Трудность в том, что телефон загружает около 430 **стоковых модулей вендора** (`vendor_dlkm`, `system_dlkm`). При
`CONFIG_MODVERSIONS` каждый модуль хранит CRC каждого используемого символа ядра. Если ваше ядро считает другой CRC
хотя бы для одного из них, модуль отклоняется, и телефон уходит в bootloop. Изменение опций меняет раскладку структур,
а раскладка структур меняет CRC. Поэтому проект делает три вещи:

1. **Собирает собственное дерево Motorola** (`kernel-common` на теге сборки, а не стоковый Google GKI), так что
   чистая сборка уже даёт CRC телефона. Это проверяется модуль за модулем (`scripts/phase3-crc.sh`).
2. **Включает только опции, которые Droidspaces называет безопасными для ABI на GKI.** `CONFIG_CGROUP_DEVICE`,
   `CONFIG_CGROUP_PIDS` и `CONFIG_CFS_BANDWIDTH` оставлены выключенными намеренно. Первая попытка с
   `CONFIG_CGROUP_DEVICE` увеличила `css_set` с 456 до 480 байт, и 394 из 431 стоковых модулей перестали проходить
   проверку (`logs/phase4-crc.txt`, `logs/phase6-structs.txt`).
3. **Применяет собственный kABI-патч Droidspaces для GKI 6.12.** Он переносит `sysvsem` / `sysvshm` в имеющуюся
   дыру в 28 байт внутри `task_struct` (с пометкой `__kabi_ignored`), поэтому ни один существующий член не сдвигается.
   Готовый `rust_binder.ko` ещё импортирует Rust-символы, имена и CRC которых зависят от того, что видит `bindgen`,
   поэтому `scripts/rust-compat.py` скрывает SysV IPC от `bindgen` и оставляет собираемым один хелпер
   (`rust_helper_from_kuid`). Так и эти имена с CRC остаются идентичными.

Раз CRC совпадают, **заменяется только `boot.img`**. Стоковые `vendor_dlkm`, `system_dlkm`, `vendor_boot`, `dtbo`,
`vbmeta` и `init_boot` не трогаются. `CONFIG_MODVERSIONS` не отключается, модули не загружаются принудительно.

Собранное ядро сообщает `6.12.38-android16-5-maybe-dirty-4k` (у стокового `…-gc11e7c3c844a-ab16026945-4k`). Так и
должно быть: ядро пропускает часть «release» в строке версии модуля, если у модуля есть CRC, а first-stage init Android
находит каталог модулей только по major.minor.

<a id="requirements"></a>
## 2. Требования

**Машина для сборки** (нативный x86-64 Linux; Mac на ARM не запустит x86-тулчейн AOSP)

- 32 ГБ ОЗУ и больше (swap помогает), около 200 ГБ свободного диска (одна только загрузка исходников около 60 ГБ).
- Быстрый доступ к `github.com` и `android.googlesource.com`.
- Пакеты (имена для Debian/Ubuntu): `git python3 patch curl dwarves binutils`, плюс утилита Google `repo`.
  Компилятор (clang) и система сборки (Bazel/Kleaf) приходят вместе с загруженным деревом.
- `dwarves` даёт `pahole`, `binutils` даёт `strings`; оба нужны скриптам проверки.

**Телефон**

- Motorola razr fold `blanc_g`, сборка **`W3WBS36.36-123-2-1`**, **разблокированный загрузчик** (разблокировка стирает
  данные).
- Root через [APatch](https://github.com/bmax121/APatch) (нужен для чтения стоковых файлов и для запуска Droidspaces).
- USB-кабель и `adb` + `fastboot` ([platform-tools](https://developer.android.com/tools/releases/platform-tools)) на
  компьютере, к которому подключён телефон. Это может быть другой компьютер, не машина сборки.
- [Приложение Droidspaces](https://github.com/ravindu644/Droidspaces-OSS/releases).

<a id="overview"></a>
## 3. Обзор шагов

| Часть | Что делаем | Где | Время |
|---|---|---|---|
| A | Проверить сборку телефона, сделать бэкап `boot`, скопировать стоковые модули / конфиг / BTF | телефон + компьютер | 10 мин |
| B | Поставить инструменты, склонировать репозиторий, загрузить исходники Motorola | машина сборки | около 1 ч (загрузка) |
| C | Чистая сборка как эталон CRC, сборка с Droidspaces, проверка | машина сборки | от 1 часа до нескольких |
| D | Тест `fastboot boot`, патч APatch, проверка root | телефон + компьютер | 20 мин |
| E | Установить Droidspaces, выполнить `droidspaces check` | телефон | 10 мин |
| F | Прошить постоянно (нужно для Droidspaces) или откатить | телефон + компьютер | 5 мин |

<a id="part-a"></a>
## 4. Часть A: подготовка телефона и стоковые файлы

Делайте это на **стоковом** ядре, до любых попыток с этим репозиторием. Подключите телефон с включённой отладкой по USB.

**A1. Убедитесь, что сборка телефона та самая.**

```bash
adb devices                                         # телефон должен быть в списке как "device"
adb shell uname -r                                  # ожидается: 6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k
adb shell getprop | grep -F W3WBS36.36-123-2-1      # должна напечататься хотя бы одна строка
```

Если ничего не напечаталось, сравните *Настройки → О телефоне → Номер сборки* с `W3WBS36.36-123-2-1`. Если строка ядра
или сборка отличаются, остановитесь: этот репозиторий не для вашей сборки.

**A2. Сделайте бэкап текущего раздела `boot`.** Это ваш откат. Это образ, с которого телефон загружается сейчас (с
APatch, если вы им уже пользуетесь).

```bash
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "суффикс активного слота: $S"      # _a или _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

Сохраните этот файл (например `~/boot_a_backup.img`) в надёжном месте.

**A3. Скопируйте стоковые файлы, с которыми сравнивают проверки.** Они лежат на машине сборки рядом с репозиторием, в
каталоге `stock/`, который git игнорирует. Сначала склонируйте репозиторий (см. B3), затем выполните это внутри него.
Если телефон подключён к другому компьютеру, выполните строки с `adb` там и перенесите каталог `stock/`.

```bash
cd ~/razr-fold-droidspaces-kernel
mkdir -p stock
adb exec-out 'su -c "cat /proc/config.gz"'           > stock/config.gz
adb exec-out 'su -c "cat /sys/kernel/btf/vmlinux"'   > stock/btf-vmlinux.bin
adb shell 'su -c "rm -rf /sdcard/stock; mkdir -p /sdcard/stock; cp -r /vendor_dlkm/lib/modules /sdcard/stock/vendor_dlkm_modules; cp -r /system_dlkm/lib/modules /sdcard/stock/system_dlkm_modules"'
adb pull /sdcard/stock/vendor_dlkm_modules stock/
adb pull /sdcard/stock/system_dlkm_modules stock/
adb shell 'rm -rf /sdcard/stock'
```

Проверьте, что получилось:

```bash
find stock -name '*.ko' | wc -l                      # 431
zcat stock/config.gz | grep -c '^CONFIG_'            # несколько тысяч строк
ls -l stock/btf-vmlinux.bin                          # несколько МБ, не 0
```

<a id="part-b"></a>
## 5. Часть B: подготовка машины для сборки и получение исходников

**B1. Установите инструменты.**

```bash
sudo apt install -y git python3 patch curl dwarves binutils
mkdir -p ~/bin
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o ~/bin/repo && chmod +x ~/bin/repo
export PATH="$HOME/bin:$PATH"                        # добавьте эту строку и в ~/.bashrc
git config --global user.name  "Your Name"           # repo init спрашивает имя и почту
git config --global user.email "you@example.com"
```

**B2. Проверьте сеть.** Оба запроса должны ответить:

```bash
git ls-remote https://github.com/MotorolaMobilityLLC/kernel-common.git refs/tags/MMI-W3WBS36.36-123-2-1
git ls-remote https://android.googlesource.com/kernel/manifest refs/heads/common-android16-6.12
```

**B3. Склонируйте этот репозиторий.**

```bash
git clone https://github.com/sikkatu/razr-fold-droidspaces-kernel.git ~/razr-fold-droidspaces-kernel
cd ~/razr-fold-droidspaces-kernel
```

(Теперь вернитесь к A3, если ещё не собрали файлы `stock/`.)

**B4. Проверьте, что все зафиксированные ревизии существуют.**

```bash
scripts/verify-tags.sh
git diff --stat TAGS.lock
```

Нет строк `MISSING`, и `git diff` ничего не печатает: вы будете собирать ровно те коммиты, что и автор.

**B5. Загрузите исходники** (около 60 ГБ, продолжается с места остановки; если прервалось, запустите ту же команду
снова).

```bash
scripts/bootstrap.sh ~/kp-canoe
```

Скрипт делает `repo init` по манифесту AOSP GKI (`common-android16-6.12`), добавляет оверлей Motorola из
`manifests/moto-canoe-W3WBS36.36-123-2-1.xml` и запускает `repo sync`. Он также задаёт несколько глобальных опций git
(обрыв при низкой скорости, увеличенный буфер), чтобы зависшие загрузки повторялись, а не висели. В конце вывода должны
быть строки `OK common/Makefile`, `OK soc-repo/build.config.msm.canoe`, `OK build/kernel/kleaf`, `OK prebuilts/clang`.
Проверьте, что исходник ядра тот, что опубликовала Motorola:

```bash
git -C ~/kp-canoe/kernel_platform/common rev-parse HEAD      # 49d57031b25ce1587c0bc107ab5afd6a35b9f834
```

<a id="part-c"></a>
## 6. Часть C: сборка и проверка

Все команды выполняются в каталоге репозитория (`cd ~/razr-fold-droidspaces-kernel`). Результат сборки всегда попадает в
`~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist`, а следующая сборка его перезаписывает, поэтому после каждой
сборки результат копируется в сторону.

**C1. Чистая сборка: эталон CRC.** Вообще без изменений для Droidspaces. Она доказывает, что тулчейн и дерево
воспроизводят ABI ядра телефона.

```bash
DROIDSPACES=0 scripts/build.sh perf ~/kp-canoe
mkdir -p ~/pristine-perf && rm -rf ~/pristine-perf/dist
cp -a ~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist ~/pristine-perf/dist
scripts/run-logged.sh phase3-crc scripts/phase3-crc.sh
```

Ожидаемая строка в выводе: `modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0`.
Если число расхождений не 0, **остановитесь**: ваше дерево не то, что выпустила Motorola, и ничего собранное из него не
безопасно загружать. (Приложите `logs/phase3-crc.txt` к issue.)

**C2. Сборка с Droidspaces и полная проверка.** Один скрипт собирает, сохраняет результат в `~/ds3-perf` и запускает все
проверки против стоковых файлов и чистого эталона:

```bash
scripts/phase11-build-check.sh ~/kp-canoe ~/ds3-perf
```

Ему нужны `~/pristine-perf/symvers/all.symvers` (создаётся в C1), каталог `stock/` и несколько ГБ свободного диска.
Пересборка занимает около 12 минут на 24-ядерной машине; первая чистая сборка дольше. Если нужно только ядро, и вы
принимаете риск пропустить проверки, то `scripts/build.sh perf ~/kp-canoe` это только сборка.

**C3. Прочитайте итог**, который печатается в конце (подробности в `logs/phase11-*.txt`). Ожидается:

```
modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0
--- vs Droidspaces build: same CRC 231, DIFFERENT CRC 0, name NOT in Module.symvers 0
common Rust names with a different CRC: 0   common C names with a different CRC: 0
truly vanished (no shifted twin): 0   truly new: 0
!! task_struct layout differs (see diff above). Members after the first difference moved.
differing lines: 41   (stock-only '<': 16, built-only '>': 25)
ALL OPTIONS PRESENT
```

Две строки требуют пояснения:

- `task_struct layout differs`: это сообщение печатается всегда, когда diff не пустой. Ожидаемый diff (в начале
  `logs/phase11-abi.txt`) содержит только **добавленные** строки: `sysvsem` (смещение 164) и `sysvshm` (смещение 172),
  которые лежат внутри имеющейся дыры выравнивания. Ни один существующий член не сдвигается. Любая *другая* строка в
  этом diff, или строка, начинающаяся с `<`, значит, что раскладка действительно изменилась: не прошивайте. (Текст
  «members after the first difference moved» это общая формулировка скрипта, к добавлению внутри дыры она не
  относится.)
- `differing lines: 41` это разница конфига со стоковым `config.gz`. В ней должны быть опции Droidspaces, плюс
  выключенные `CONFIG_TRIM_UNUSED_KSYMS` и `CONFIG_MODULE_SIG_PROTECT*` (из сборки с `--notrim`) и переключатель сжатия
  отладочной информации. Всё остальное стоит рассмотреть.

**C4. Ваш образ для загрузки** это `~/ds3-perf/dist/boot.img` (96 МиБ, заголовок boot v4, только ядро, без ramdisk: тот же
формат, что у стокового). Запишите его контрольную сумму:

```bash
sha256sum ~/ds3-perf/dist/boot.img
```

<a id="part-d"></a>
## 7. Часть D: тест на телефоне и root

`fastboot boot` загружает образ **один раз, ничего не записывая**. Если телефон завис, держите кнопку питания до
перезапуска: он вернётся на уже установленный раздел `boot`. Выполняйте это на компьютере, к которому подключён телефон
(сначала скопируйте туда `boot.img`, если это другая машина; ниже `B` это путь к нему).

**D1. Один раз загрузите непропатченный образ.** (Root в этом тесте недоступен.)

```bash
B=~/ds3-perf/dist/boot.img
adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_before.txt
adb reboot bootloader
for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
if fastboot boot "$B"; then
  for i in $(seq 90); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 3; done
  adb shell 'uname -r; getprop sys.boot_completed; echo ns: $(ls /proc/self/ns); ls -d /proc/sysvipc'
  adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_after.txt
  echo "модулей до/после: $(wc -l < /tmp/mods_before.txt) / $(wc -l < /tmp/mods_after.txt)"
  diff /tmp/mods_before.txt /tmp/mods_after.txt && echo "наборы модулей одинаковы"
else
  echo "fastboot boot не удался; вернуть телефон: fastboot reboot"
fi
```

Ожидается:

- `uname -r` печатает `6.12.38-android16-5-maybe-dirty-4k`. Если там стоковое `…-gc11e7c3c844a-…`, телефон не принял
  образ и поднялся на старом ядре.
- `sys.boot_completed` равно `1`; в списке пространств имён есть `user`, `pid`, `ipc`; существует `/proc/sysvipc`.
- Наборы модулей одинаковы (535 и 535 на телефоне автора).

**D2. Пропатчьте образ через APatch** (на этом ядре нужен root для Droidspaces).

```bash
adb push ~/ds3-perf/dist/boot.img /sdcard/Download/boot_ds.img
```

На телефоне: откройте менеджер APatch, нажмите **Установить** (значок патча), выберите `boot_ds.img`, введите свой SuperKey
(тот же, что вы уже используете; пока телефон работает на этом непропатченном ядре, менеджер показывает «не установлен»,
это нормально) и дождитесь «успешно». Затем заберите результат и один раз загрузите его:

```bash
F=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$F"
adb pull "$F" ~/boot_ds_apatch.img
adb reboot bootloader; for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
fastboot boot ~/boot_ds_apatch.img
```

**D3. Проверьте root на новом ядре**, когда Android поднимется:

```bash
adb wait-for-device; adb shell 'su -c "id; uname -r; grep -cE . /proc/modules"'
```

Ожидается: `uid=0`, `6.12.38-android16-5-maybe-dirty-4k` и `535` модулей. Менеджер APatch показывает «работает».

Примечание: **любая перезагрузка возвращает телефон на ядро, установленное в разделе `boot`**. Пока вы пользуетесь только
`fastboot boot`, повторяйте последние две строки D2 после каждой перезагрузки или сделайте ядро постоянным в части F.

<a id="part-e"></a>
## 8. Часть E: установка и проверка Droidspaces

**E1. Установите приложение.** Скачайте APK из
[релизов Droidspaces](https://github.com/ravindu644/Droidspaces-OSS/releases), установите, выдайте root и дайте установить
бэкенд (он ставится в `/data/local/Droidspaces`). Затем приложение просит **перезагрузку, и она обязательна**: без неё
контейнеры выходят сразу после старта (раздел 12). Перезагрузка сбрасывает временное ядро `fastboot boot` из D2, поэтому
сначала сделайте часть F, затем перезагрузитесь и продолжайте с E2.

**E2. Проверьте возможности ядра.** В Termux `droidspaces` нет в PATH, поэтому используйте полный путь:

```bash
adb shell 'su -c "/data/local/Droidspaces/bin/droidspaces check"'
```

Ожидается: найдены все пункты MUST HAVE и RECOMMENDED. Два необязательных пункта намеренно отсутствуют:
**Macvlan** и **Process limit** (`CONFIG_CGROUP_PIDS`). Droidspaces сам описывает `CGROUP_PIDS`, `CFS_BANDWIDTH` и
`CGROUP_DEVICE` как ломающие kABI на GKI, а этот проект сохраняет возможность загрузки стоковых модулей.

**E3. Создайте и запустите контейнер** в приложении (например Debian 13 из списка приложения), затем подключитесь из
Termux:

```bash
su -c "/data/local/Droidspaces/bin/droidspaces --name='debian' enter"
```

**E4. Проверки внутри контейнера** после запуска:

```bash
uname -r                               # ядро из этого репозитория
systemctl is-system-running            # running (или degraded)
ipcmk -M 4096; ipcmk -S 1; ipcs -m -s  # SysV IPC работает, Droidspaces это требует
```

После этого Docker ставится как на любом Debian.

<a id="part-f"></a>
## 9. Часть F: сделать постоянным и откатить

Делайте это только после успешной части D и при наличии бэкапа из A2. Автор сделал именно это (пропатченный APatch образ
прошит в активный слот, затем перезагрузка), и телефон работает с Droidspaces. **Это же условие для Droidspaces**:
сделайте это до первого запуска контейнера.

**F1. Прошейте пропатченный образ только в активный слот.**

```bash
adb reboot bootloader
fastboot getvar current-slot                          # печатает: current-slot: a   (или b)
fastboot flash boot_a ~/boot_ds_apatch.img            # подставьте слот, который напечатан выше
fastboot reboot
```

Прошивайте **только** `boot`. Не трогайте `vbmeta`, `vendor_boot`, `dtbo`, `init_boot` и `vendor_dlkm`: безопасность держится
на совпадении CRC, а остальные разделы принадлежат самому телефону.

**F2. Откат** (он же восстановление, если телефон не загружается):

```bash
# из загрузчика (питание + громкость вниз на Motorola, или: adb reboot bootloader)
fastboot flash boot_a ~/boot_a_backup.img             # файл из A2, тот же слот
fastboot reboot
```

После OTA-обновления телефон заменяет своё ядро и модули. Тогда этот репозиторий больше не подходит: не прошивайте его
поверх другой сборки.

<a id="build-options"></a>
## 10. Параметры сборки

Переменные окружения для `scripts/build.sh` (значение по умолчанию выделено):

| Переменная | Значения | Смысл |
|---|---|---|
| `DROIDSPACES` | **1**, 0 | `0` собирает чистое ядро (эталон CRC). |
| `DS_KABI` | **ds**, reloc, use | Какой патч `task_struct` из `patches/droidspaces/`. `ds` это патч самого Droidspaces для GKI 6.12+. `reloc` и `use` более старые варианты. |
| `RUST_COMPAT` | **1**, 0 | Запускать `scripts/rust-compat.py`. `0` пропускает его, только для сравнения: `rust_binder.ko` тогда не загрузится. |
| `PRODUCT` | **blanc_g** | Продукт Moto, передаваемый в `build_kernel_product.sh`. |
| `FORCE_LOAD_MODULES` | **0**, 1 | **Опасно.** Обходит проверку CRC модулей. Здесь никогда не нужно. |

Аргументы: `scripts/build.sh [вариант=perf] [workdir=~/kp-canoe]`. `perf` это вариант, подходящий телефону.

<a id="verification"></a>
## 11. Что проверяют скрипты

| Скрипт | Что проверяет |
|---|---|
| `verify-tags.sh` | все ревизии манифеста находятся на GitHub; записывает `TAGS.lock` |
| `check-config.sh <Image>` | каждая опция из `configs/required-options.txt` равна `=y` в конфиге, встроенном в настоящий образ ядра (Kconfig молча отбрасывает опции с невыполненными зависимостями) |
| `check-modules.py`, `phase3-crc.sh` | CRC символов, импортируемых каждым стоковым `.ko` (и в старой таблице `__versions`, и в расширенной `__version_ext_*`, где лежат длинные Rust-имена), против собранного ядра |
| `rust-diag.py` | имена и CRC Rust-символов, чистая сборка против сборки с Droidspaces, и все символы, которые импортирует стоковый `rust_binder.ko` |
| `check-abi.sh`, `phase3b.sh` | раскладка `task_struct` стокового ядра (BTF с телефона) против сборки, и разница конфига с `config.gz` телефона |
| `phase10-recheck.sh`, `phase11-build-check.sh` | всё вышесказанное сквозным прогоном; фаза 11 ещё и пересобирает |
| `run-logged.sh <имя> <команда...>` | запускает команду и сохраняет вывод в `logs/<имя>.txt` |

Каталог `logs/` это цепочка доказательств, по файлу на фазу: 1 теги и исходники, 2 чистая сборка, 3 CRC против стоковых
модулей, 4 первая сборка с Droidspaces (с `CGROUP_DEVICE`: 394 из 431 расхождений), 5 и 6 анализ символов и структур,
7 сборка без `CGROUP_DEVICE` (осталось 1 расхождение), 8 факты про ABI и binder, 9 заголовки образа boot, 10 расширенные
modversions и разбор `rust_binder.ko`, 11 итоговая сборка с `rust-compat.py` (0 расхождений).

<a id="known-issue"></a>
## 12. Если контейнер выходит сразу после старта

**Симптом.** В приложении Droidspaces контейнер сообщает «started with PID …», а через несколько миллисекунд его уже нет.
`droidspaces enter` отвечает, что контейнер не запущен. `Logs/<имя>/log` заканчивается так:

```
Booting 'debian' (init: /sbin/init)...
[SEC] Bounding set hardened (dropped 10 caps).
Container 'debian' is running in background.
[monitor] Detected container SHUTDOWN (exit: 1)        <- примерно через 14 мс
```

а `Logs/<имя>/console` остаётся пустым.

**Решение.** Установите ядро постоянно (часть F) и **перезагрузите телефон** после установки бэкенда Droidspaces, как просит
приложение. На телефоне автора контейнеры выходили именно так, пока ядро было загружено только через `fastboot boot`, а
запрос приложения на перезагрузку был отклонён. После постоянной прошивки и обычной перезагрузки контейнер Debian 13 и его
терминал заработали. Точную причину выделить не удалось, поэтому считайте перезагрузку обязательной.

**Что было исключено, пока это не работало** (пригодится, если симптом останется после перезагрузки): образ rootfs был цел
(`/sbin/init` → `systemd`, загрузчик и библиотеки на месте, ext4-образ монтировался без ошибок), в журнале ядра не было
паники и OOM, а `droidspaces check` проходил. В исходниках Droidspaces неудачный `execve` init всегда пишется в лог, а
записей не было, значит, init был запущен и завершился за миллисекунды. Учтите, что Droidspaces (`src/monitor/monitor.c`)
пишет «exit: 1» и при настоящем коде выхода 1, и когда init убит любым сигналом, кроме SIGHUP. Если проблема остаётся после
перезагрузки, откройте issue и приложите `/data/local/Droidspaces/Logs/<имя>/log`.

<a id="troubleshooting"></a>
## 13. Если что-то пошло не так

| Проблема | Что делать |
|---|---|
| `repo sync` застревает или падает | Запустите `scripts/bootstrap.sh` снова; он продолжает с места остановки и повторяет с меньшим числом потоков. |
| `rust-compat failed, not building` | Скрипт не нашёл якоря в дереве и ничего не изменил; он печатает строки, на которые смотрел. Ваше дерево отличается от `TAGS.lock`: повторите B4 и B5. |
| `only … MB free` от `phase11-build-check.sh` | Удалите старый каталог `~/*-perf`. |
| `missing ~/pristine-perf/symvers/all.symvers` | Сначала выполните C1. |
| `no stock/*_dlkm_modules` | Выполните A3 внутри каталога репозитория. |
| `phase3-crc` показывает расхождения на чистой сборке | Остановитесь, см. C1. |
| `fastboot devices` ничего не печатает | Телефон не в загрузчике или нет правила USB; попробуйте `sudo fastboot devices`. |
| `fastboot boot` выдаёт ошибку | Пришлите точный текст в issue. Телефон не изменился; `fastboot reboot`. |
| Телефон игнорирует образ (`uname -r` стоковый) | Загрузчик не принял образ. Проверьте, что это `boot.img` на 96 МиБ, а не `Image` или `boot-gz.img`. |
| Менеджер APatch показывает «не установлен» после D1 | Нормально на непропатченном тестовом ядре. Выполните D2. |
| Bootloop после постоянной прошивки | F2: прошейте бэкап из A2. |
| `droidspaces: inaccessible or not found` в Termux | Используйте `/data/local/Droidspaces/bin/droidspaces`. |
| Контейнер сразу выходит | См. [раздел 12](#known-issue). |

<a id="layout"></a>
## 14. Структура репозитория

| Путь | Содержимое |
|---|---|
| `scripts/` | сборка, проверка тегов, проверки CRC / ABI / конфига (см. раздел 11) |
| `configs/droidspaces.fragment` | опции ядра, добавляемые к базовому конфигу |
| `configs/required-options.txt` | опции, которые должны быть `=y` в итоговом ядре |
| `configs/qcom-dtc-BUILD.bazel` | замена файла Bazel для репозитория Qualcomm `dtc` (`BUILD.dtc` от Moto устарел) |
| `patches/droidspaces/` | kABI-патч `task_struct` (по умолчанию `droidspaces-upstream-6.12-sysvipc.patch`) |
| `manifests/` | оверлей Motorola для `repo` (`moto-canoe-W3WBS36.36-123-2-1.xml`) |
| `TAGS.lock` | точный коммит каждого репозитория исходников |
| `logs/` | вывод каждой фазы |
| `docs/` | заметки о дереве исходников и картинки для README |
| `stock/` | **не в git**: стоковые модули, конфиг и BTF вашего телефона (часть A) |

<a id="open-points"></a>
## 15. Открытые вопросы

- У `kernel_platform-build-kernel` нет тега для этой сборки, он остаётся на `MMI-W3WB36.36-48-5`.
- В стоковом `vendor_dlkm` около 148 модулей, которых `canoe_perf_dist` не собирает, поэтому проект не пересобирает и не
  прошивает `vendor_dlkm` / `system_dlkm`. Для примерно 16 из них у Motorola на GitHub есть репозитории исходников, но нет
  тега для этой сборки (mm-drivers, mmrm-driver, video-driver, datarmnet, datarmnet-ext).
- В манифесте пока нет `vendor-qcom-opensource-data-kernel`, который Motorola для этой сборки пометила тегом.
- 890 импортов стоковых модулей указывают на символы, которые экспортируют другие стоковые модули, а не ядро, поэтому их
  CRC статически сравнить нельзя. Их покрывает тест загрузки (тот же набор из 535 модулей, что и на стоке).
- Лимиты ресурсов Docker (`--memory`, `--cpus`) внутри контейнера не работают, потому что контроллеры cgroup в него не переданы. Обычные контейнеры и сеть работают.

<a id="credits"></a>
## 16. Благодарности

- Motorola Mobility за публикацию исходников ядра для этой сборки (issue #906 в kernel-msm).
- [zorrobyte/razr-fold-2026-kernel-build](https://github.com/zorrobyte/razr-fold-2026-kernel-build), от которого
  происходят помощники сборки.
- [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) за среду запуска, руководство по
  конфигурации ядра и kABI-патч для GKI 6.12.
- Google AOSP / Android Common Kernel и система сборки Kleaf.
