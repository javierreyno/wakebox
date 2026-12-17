#!/usr/bin/env bash
# Run with bash from the clone. This script only builds and checks configuration.
set -e
cd "$(dirname "$0")/.."
sdk="${IDF_PATH:-$HOME/esp/esp-idf}"

if [[ ! -f "$sdk/export.sh" ]]; then
    echo "Install ESP-IDF v6.1.1 first. See docs/setup.md." >&2
    exit 1
fi
source "$sdk/export.sh"
idf.py --version
idf.py build
for setting in 'CONFIG_IDF_TARGET="esp32s3"' \
               'CONFIG_ESPTOOLPY_FLASHSIZE_16MB=y' \
               'CONFIG_ESP_CONSOLE_USB_SERIAL_JTAG=y'; do
    if ! grep -Fxq "$setting" sdkconfig; then
        echo "Unexpected sdkconfig. Expected $setting. See docs/setup.md." >&2
        exit 1
    fi
done
test -s build/wakebox.bin
test -s build/compile_commands.json
echo "Build checks passed for ESP32-S3, 16 MiB flash, USB Serial/JTAG."
