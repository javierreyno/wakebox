# WakeOS on Wakebox

This first build checks boot, USB logging and the FreeRTOS scheduler. It reads
the chip revision and physical flash size, then logs uptime and free heap every
five seconds. The app does not configure the LCD, speaker, radio or PSRAM.
The screen may go blank or retain an old image. Use USB output for this test.

## Build in an existing WSL installation

Run this from the repository root. The script uses IDF_PATH if set, then
falls back to ~/esp/esp-idf. A board is only needed for the hardware checks.

```bash
bash scripts/setup.sh
```

The script checks the generated configuration, firmware binary and clangd
database. For interactive work, activate ESP-IDF in the current shell.

```bash
source ~/esp/esp-idf/export.sh
idf.py --version
vim main/main.c
idf.py build
```

## Set up a fresh Ubuntu installation

Use the Linux filesystem for the clone. The reference SDK is ESP-IDF v6.1.1.
The component manifest accepts stable 6.1.x releases. Run the following only
on a fresh system without an SDK at ~/esp/esp-idf.

```bash
sudo apt update
sudo apt install -y git wget flex bison gperf python3 python3-pip python3-venv \
    cmake ninja-build ccache libffi-dev libssl-dev dfu-util libusb-1.0-0 \
    build-essential usbutils clang-format vim
mkdir -p ~/esp
git clone --branch v6.1.1 --single-branch --recursive \
    https://github.com/espressif/esp-idf.git ~/esp/esp-idf
(cd ~/esp/esp-idf && ./install.sh esp32s3)
bash scripts/setup.sh
```

Use `source ~/esp/esp-idf/export.sh` in each new terminal before running
`idf.py` or launching Vim. The script activates the SDK only in its own shell.

## Connect and test the board

1. Keep a WSL terminal open. In Windows PowerShell, run `usbipd list` to find
   the board. If needed, install with
   `winget install --interactive --exact dorssel.usbipd-win`.
2. Replace BUSID with the observed ID. Use an administrator PowerShell for
   `usbipd bind --busid BUSID` the first time. Then run
   `usbipd attach --wsl --busid BUSID` after connecting.
3. In WSL, check `lsusb` and `ls -l /dev/ttyACM*`. For a port owned by
   dialout, join the group with `sudo usermod -aG dialout "$USER"` if needed
   and open a fresh WSL session. A USB reset can change the port number.
4. Use the actual port. Preserve a verified copy of any previous firmware
   outside the repository before replacing it.

```bash
source ~/esp/esp-idf/export.sh
export ESPPORT=/dev/ttyACM0
esptool --port "$ESPPORT" flash-id
```

Confirm an ESP32-S3 and 16 MB of flash. The next command writes the
bootloader, partition table and application. It replaces the existing app.

```bash
idf.py -p "$ESPPORT" flash monitor
```

Watch for `WakeOS`, `target=esp32s3`, two cores and `physical flash=16777216 bytes`.
Check at least three successive uptime readings about five seconds apart.
If you joined late, press RESET with the monitor attached to see the startup
report. Reattach USB if Windows reclaimed the device. Exit with Ctrl+].

## Identify a previous build

To look for the name, version and date of earlier display test firmware, run
`python3 scripts/identify_backup.py ~/esp/backups/esp32s3_factory.bin`.
The helper reads only the local file. It lists possible ESP-IDF app headers
including stale images. It cannot prove which app ran, recover source code,
or identify encrypted images. Keep backups private and off GitHub.

## Check a hardware breakpoint in WSL

Exit the serial monitor with Ctrl+]. Use two WSL terminals in the repo
root, with ESP-IDF active in both and the matching firmware already on
the board. The debugger will reset the board. No flash step is needed.

1. Run `idf.py openocd` in terminal 1. Wait for port 3333 to be ready.
2. In terminal 2, start the ESP32-S3 debugger.

```bash
xtensa-esp32s3-elf-gdb -q -x scripts/debug.gdb
```

The script loads ESP-IDF's generated debug files and stops at the entry
to `app_main()`. Look for the Wakebox status line. Stop and investigate
if the script reports an error or a different stop. For a session without
the startup check, use `idf.py gdb` instead.

### Why the startup check exists

In WSL we observed an interrupt watchdog panic on resume. At the first
breakpoint, OpenOCD had disabled the Timer Group 1 watchdog, but the
raw and masked interrupt status still both read 4. Clearing bit 2 once
let the firmware stop on two consecutive heartbeats. The trigger for
the original timeout remains unknown.

The opt-in script checks for the exact startup state at the entry to
`app_main`. It asks OpenOCD to write 4 to the ESP32-S3 TG1 interrupt
clear register only on `esp32s3.cpu0`, then verifies both status words.
It leaves a clean state alone and installs no hooks on resume or later
stops. Firmware settings stay unchanged. A later watchdog panic needs
its own diagnosis. To test watchdog protection in normal operation,
close the debug session and reset the board without OpenOCD attached.

### Verify two heartbeat stops

Locate the line containing `int64_t uptime_s = esp_timer_get_time()`
in `main/main.c`. It is line 44 in the initial build. Substitute the
current line number if the code has moved. At each GDB prompt enter
one command, then wait for the next prompt.

```gdb
hbreak main/main.c:44
continue
bt
continue
```

Expect two hits in `app_main()` with about five seconds of running time
between them and no intervening reset. If the prompt fails to return,
interrupt GDB in terminal 2 with Ctrl+C and save the OpenOCD output.
To finish at a stopped prompt, enter `detach` and then `quit`. Stop
OpenOCD in terminal 1 with Ctrl+C after GDB exits.

### If OpenOCD reports LIBUSB_ERROR_ACCESS in WSL

OpenOCD needs access to the USB device even when the serial port works.
Run `lsusb -d 303a:1001` and `id -nG`. If the device is missing, check USB
forwarding in Windows. If your groups omit `dialout`, follow the group
setup above and start a fresh session.

For the Espressif `303a:1001` device, grant the `dialout` group USB access
once in WSL. If you already have a custom rule with this filename, review it
before replacing it.

```bash
sudo tee /etc/udev/rules.d/99-esp32-jtag.rules <<'EOF'
SUBSYSTEM=="usb", ATTR{idVendor}=="303a", ATTR{idProduct}=="1001", MODE="0660", GROUP="dialout"
EOF
sudo udevadm control --reload
sudo udevadm trigger --action=change \
    --subsystem-match=usb \
    --attr-match=idVendor=303a \
    --attr-match=idProduct=1001 \
    --settle
```

If the reload fails because the udev service is stopped, run
`sudo service udev restart` and repeat the two `udevadm` commands.
Reattach the board with `usbipd` if needed. Retry `idf.py openocd`
as your regular user.

## Keep the build reproducible

- Commit sdkconfig.defaults. An existing local sdkconfig can override defaults.
  If setup reports a mismatch, save any local changes, then test a fresh clone.
- Commit dependencies.lock if generated. Exclude build/, managed_components/,
  local secrets and binary dumps. Use four spaces and the repository's
  .clang-format. Use `clang-format -i main/main.c` and review any changes.
- The top-level CMakeLists.txt names the firmware wakebox. main/CMakeLists.txt
  declares private dependencies. Add a component under components/ once it
  has a real interface and implementation, for example the display driver.
- To verify a committed revision without disturbing local files, run from
  the repository root:

```bash
check_dir=$(mktemp -d)
git clone --no-local . "$check_dir/wakebox" &&
    (cd "$check_dir/wakebox" && bash scripts/setup.sh && git status --short)
```

A reproducible build passes the script and leaves the clone clean. For a
second-machine test, repeat the clone using the GitHub remote after pushing.

## References

- [ESP-IDF setup](https://docs.espressif.com/projects/esp-idf/en/v6.1.1/esp32s3/get-started/linux-macos-setup-legacy.html)
- [USB forwarding in WSL](https://learn.microsoft.com/en-us/windows/wsl/connect-usb)
- [USB console](https://docs.espressif.com/projects/esp-idf/en/v6.1.1/esp32s3/api-guides/usb-serial-jtag-console.html)
- [GDB and OpenOCD](https://docs.espressif.com/projects/esp-idf/en/v6.1.1/esp32s3/api-guides/jtag-debugging/using-debugger.html)
- [ESP32-S3 Technical Reference Manual, chapter 12](https://documentation.espressif.com/esp32-s3_technical_reference_manual_en.pdf)
