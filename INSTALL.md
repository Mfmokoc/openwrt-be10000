# BE10000 RC04 — r0-fd8ca842

Релиз: v0.1.0-rc4.
Поддерживаемая аппаратная ревизия: RC01.

Архив установщика: BE10000-r0-fd8ca842-installer.tar

SHA256 архива:

    59db5624fe0a52f2da461c11d53866ea46974437b681c09c6c2ff7dcce5d5534

> [!IMPORTANT]
> Установщик RC04 прошёл статическую проверку целостности.
> Все пять компонентов идентичны установщику RC03.
> Factory-установка финального образа RC04 на оборудовании
> повторно не тестировалась.
>
> Штатный sysupgrade финальной RC04 успешно проверен.
> Автоматический откат при всех возможных сбоях не гарантируется.

---

# Xiaomi BE10000 — установка OpenWrt через SSH

## 1. Установка с заводской прошивки Xiaomi (MiWiFi)

> [!WARNING]
> Прямая установка с заводской прошивки не прошла
> полную аппаратную квалификацию.

Инструкция предназначена для Xiaomi BE10000 с уже работающим SSH-доступом к заводской прошивке. Она не описывает получение SSH-доступа.

Используйте **installer.tar из того же релиза**, а не отдельный factory.ubi или sysupgrade.bin. Установка выполняется на неактивный NAND-слот; текущий заводской слот не перезаписывается установщиком.

Перед началом сохраните важные настройки, обеспечьте стабильное питание и доступ к роутеру по Ethernet. Не отключайте питание и не перезапускайте роутер во время записи NAND.

### 1.1. Передача и проверка установщика

Передайте архив установщика на роутер в каталог `/tmp`, сохранив исходное имя файла. Возьмите SHA256 этого архива из доверенного источника — контрольных сумм официального релиза.

Все следующие команды выполняются в **SSH заводской прошивки**. Продолжайте в той же SSH-сессии.

```sh
echo CHECK
cd /tmp || exit 1

printf 'Installer archive filename: '
read -r KIT
printf 'Trusted installer archive SHA256: '
read -r EXPECTED

(
    set -e
    case "$KIT" in
        */*|'') echo "Enter the filename only"; exit 1 ;;
    esac
    printf '%s\n' "$EXPECTED" | grep -Eq '^[0-9a-f]{64}$'
    test -f "$KIT"

    printf '%s  %s\n' "$EXPECTED" "$KIT" | sha256sum -c -

    for F in be10000-install be10000-install.sh be10000-env-verify \
        be10000-sealed-exec be10000-ubi-verify SHA256SUMS \
        openwrt-qualcommbe-ipq95xx-xiaomi_be10000-squashfs-factory.ubi
    do
        if [ -e "$F" ] || [ -L "$F" ]; then
            echo "Existing installer component: $F"
            exit 1
        fi
    done

    tar -xf "$KIT"
    sha256sum -c SHA256SUMS
)
```

Если проверка завершилась ошибкой, не продолжайте. Если в /tmp остались компоненты предыдущей попытки установки, не перезаписывайте их до выяснения состояния NAND и загрузочных флагов.

### 1.2. Проверка готовности (без записи NAND)

Хеш манифеста вычисляется из уже проверенного установочного архива.

```sh
echo CHECK
cd /tmp || exit 1
MANIFEST_SHA="$(sha256sum SHA256SUMS | awk '{print $1}')"

./be10000-install status "$MANIFEST_SHA"
./be10000-install check "$MANIFEST_SHA"
```

Команда check должна завершиться успешно. Установщик определяет активный и целевой слоты самостоятельно. При ошибке проверки не используйте принудительную установку.

### 1.3. Установка в неактивный слот

Только после успешной проверки:

```sh
echo CHECK
cd /tmp || exit 1
./be10000-install install "$MANIFEST_SHA"
```

Дождитесь `INSTALLER_INSTALL=PASS` и `REBOOT=NOT_PERFORMED`. Установщик проверяет записанные данные и готовит пробную загрузку нового слота, но не перезагружает роутер автоматически.

### 1.4. Первая загрузка OpenWrt

Перезагрузка — отдельная команда, только после успешной установки:

```sh
echo CHECK
sync
reboot
```

Подключитесь к OpenWrt по Ethernet. Используйте адрес LAN, указанный для данного релиза, и настройте пароль администратора.

В **SSH OpenWrt** проверьте:

```sh
echo CHECK
cat /etc/openwrt_release
cat /proc/cmdline
be10000-bootconfirm status
```

Нормальное конечное состояние — `boot_state=confirmed`, `storage_state=no_error_marker`. Если загрузка ещё пробная, дождитесь штатного подтверждения.

Если установка или проверка записанных данных завершилась ошибкой, не повторяйте запись и не перезагружайте устройство при неопределённом состоянии NAND/ENV. Сохраните вывод установщика для диагностики.

## 2. Последующие обновления OpenWrt

Для обновления уже установленной OpenWrt используйте `*-squashfs-sysupgrade.bin` через **LuCI → System → Backup / Flash Firmware**. Не используйте factory.ubi вместо sysupgrade.bin.

При сохранении настроек оставьте включённым **Keep settings and retain the current configuration**. Для версий, где сохранение списка пакетов ещё не автоматическое, включите также **Include in backup a list of current installed packages**.

Обновление с Extroot может включать несколько автоматических перезагрузок. Не отключайте питание, не извлекайте накопитель и не перезагружайте роутер вручную в процессе миграции и восстановления пакетов.

## 3. Примечание: переключение загрузочного слота из OpenWrt через SSH

Слоты Xiaomi BE10000:

- slot 0 — rootfs (mtd24);
- slot 1 — rootfs_1 (mtd25).

Следующие команды не перепрошивают NAND. Они запрашивают загрузку **другого** слота, а не произвольно выбранного номера. Используйте их только если другой слот содержит заведомо пригодную к загрузке прошивку. Не применяйте переключение при незавершённой установке, миграции Extroot или ошибке хранения.

### 3.1. Запрос переключения

В **SSH OpenWrt**:

```sh
echo CHECK
(
    set -e

    STATUS="$(be10000-bootconfirm status)"
    printf '%s\n' "$STATUS"

    printf '%s\n' "$STATUS" | grep -Eq '^active_slot=[01]$'
    printf '%s\n' "$STATUS" | grep -Fxq 'boot_state=confirmed'
    printf '%s\n' "$STATUS" | grep -Fxq 'storage_state=no_error_marker'
    printf '%s\n' "$STATUS" | grep -Fxq 'flag_ota_reboot=0'

    fw_setenv --strict-config flag_ota_reboot 1

    STATUS="$(be10000-bootconfirm status)"
    printf '%s\n' "$STATUS"
    printf '%s\n' "$STATUS" | grep -Fxq 'boot_state=pending'
    printf '%s\n' "$STATUS" | grep -Fxq 'flag_ota_reboot=1'
    printf '%s\n' "$STATUS" | grep -Fxq 'storage_state=no_error_marker'
)
```

Активный слот в выводе до перезагрузки не меняется. Ожидается состояние pending.

### 3.2. Перезагрузка

Только после успешной проверки предыдущего блока:

```sh
echo CHECK
sync
reboot
```

### 3.3. Проверка и подтверждение загрузки

Если другой слот содержит OpenWrt, подключитесь к нему через SSH:

```sh
echo CHECK
cat /etc/openwrt_release
cat /proc/cmdline
cat /sys/class/ubi/ubi0/mtd_num
be10000-bootconfirm status
grep ' /overlay ' /proc/mounts
```

Сверьте фактический слот, версию прошивки и работоспособность системы. При confirmed дополнительных команд не требуется.

Если вы проверили, что загружена нужная исправная прошивка, но состояние остаётся trial и подтверждение разрешено, выполните:

```sh
echo CHECK
(
    set -e
    STATUS="$(be10000-bootconfirm status)"
    printf '%s\n' "$STATUS" | grep -Fxq 'boot_state=trial'
    printf '%s\n' "$STATUS" | grep -Fxq 'confirmation_allowed=yes'
    printf '%s\n' "$STATUS" | grep -Fxq 'storage_state=no_error_marker'
    be10000-bootconfirm confirm
    be10000-bootconfirm status
)
```

Не подтверждайте неисправную или неожиданную загрузку. Не перезагружайте неподтверждённый исправный слот до завершения подтверждения: загрузчик может выполнить откат на предыдущий слот.

При переходе на заводскую прошивку команды OpenWrt bootconfirm могут быть недоступны; не переносите эти команды в заводскую среду. Проверьте загрузку и работоспособность заводской системы штатными средствами.

**Важно:** переключение NAND-слота само по себе не восстанавливает прежнее содержимое внешнего Extroot. Не подключайте к другой версии OpenWrt несовместимый overlay или модули другого ABI.
