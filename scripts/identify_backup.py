"""List possible ESP-IDF app labels in a full flash backup without opening a serial port."""

import argparse
import struct
from pathlib import Path

# esp_image_header_t (24 bytes) followed by the first segment header (8 bytes).
DESCRIPTOR_OFFSET = 32
APP_MAGIC = 0xABCD5432
# Prefix of esp_app_desc_t through the ESP-IDF version, in flash byte order.
APP_PREFIX = struct.Struct("<I12x32s32s16s16s32s")


def text_field(data):
    value = data.split(b"\0", 1)[0].decode("utf-8", "replace").strip()
    return ascii(value) if value else "(unspecified)"


def describe_images(data):
    # Normal app partitions start on sector boundaries. This can also find
    # old OTA images or prior partitions. A match does not identify the boot slot.
    stop = len(data) - DESCRIPTOR_OFFSET - APP_PREFIX.size + 1
    for offset in range(0, stop, 4096):
        if data[offset] != 0xE9 or not 1 <= data[offset + 1] <= 16:
            continue
        fields = APP_PREFIX.unpack_from(data, offset + DESCRIPTOR_OFFSET)
        magic, version, project, time, date, sdk = fields
        if magic == APP_MAGIC:
            yield (
                f"0x{offset:08x}  project={text_field(project)}  version={text_field(version)}"
                f"  date={text_field(date)}  time={text_field(time)}  IDF={text_field(sdk)}"
            )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("backup", type=Path)
    args = parser.parse_args()
    try:
        rows = list(describe_images(args.backup.read_bytes()))
    except OSError as error:
        parser.error(str(error))
    if rows:
        print("Candidate app images (active slot unknown)")
        print(*rows, sep="\n")
    else:
        print("No readable ESP-IDF app descriptor found. This does not rule out a valid backup.")


if __name__ == "__main__":
    main()
