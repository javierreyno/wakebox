# Start from the Wakebox repo root with OpenOCD running in another terminal.
set pagination off
source build/gdbinit/symbols
source build/gdbinit/prefix_map
source build/gdbinit/py_extensions
source build/gdbinit/connect

# Run once, after ESP-IDF's temporary breakpoint. Never hook subsequent stops.
python
import gdb


def wakebox_startup_check():
    if gdb.newest_frame().pc() != int(gdb.parse_and_eval("(unsigned long)&app_main")):
        raise gdb.GdbError("Unexpected stop before app_main. No watchdog write.")

    # ESP32-S3 TRM, Timer Group 1, registers 12.10 and 12.22 through 12.24.
    # Require the exact register values observed after the JTAG startup halt.
    def word(addr):
        data = gdb.selected_inferior().read_memory(addr, 4)
        return int.from_bytes(data, "little")

    def status():
        return word(0x60020074), word(0x60020078)

    cfg = word(0x60020048)
    raw, masked = status()
    print(f"Wakebox TG1: config={cfg:#010x} raw={raw:#010x} masked={masked:#010x}")
    if (cfg, raw, masked) == (0, 0, 0):
        print("Wakebox: no watchdog interrupt pending. No write.")
        return
    if (cfg, raw, masked) != (0, 4, 4):
        raise gdb.GdbError("Unexpected TG1 state. No write. Inspect before continuing.")

    # The clear register is write-one-to-clear. Check the live target in OpenOCD.
    gdb.execute('monitor if {[target current] eq "esp32s3.cpu0"} '
                '{mww 0x6002007c 0x4} else {error "Unexpected target. No write."}')
    if status() != (0, 0):
        raise gdb.GdbError("Interrupt still pending. Inspect before continuing.")
    print("Wakebox: cleared and verified the pending startup watchdog interrupt.")


wakebox_startup_check()
end
