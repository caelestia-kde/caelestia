#!/usr/bin/env python3
"""Report which outputs advertise an HDR transfer function, from their EDID.

KScreen accepts any HDR request and keeps it in its config whether or not the panel can
show the result, so the capability cannot be read back from the compositor. The panel's own
EDID can: an HDR Static Metadata block whose transfer functions include SMPTE ST 2084 (PQ,
what HDR10 uses) or HLG is a screen that can show an HDR signal, while a block that only
describes the SDR range is not.

With no arguments it reads every connector in /sys/class/drm; `--file PATH` reads a single
EDID, which is what the tests use. It is dependency-free on purpose: edid-decode is not
installed everywhere and one data block is all this needs.
"""

import glob
import json
import os
import sys

CTA_EXTENSION = 0x02
EXTENDED_TAG = 0x07
HDR_STATIC_METADATA = 0x06
HDR_TRANSFER_FUNCTIONS = 0x0C

DESCRIPTOR_PRODUCT_NAME = 0xFC
DESCRIPTOR_SERIAL_NUMBER = 0xFF
PNP_DATABASE_PATHS = ("/usr/share/hwdata/pnp.ids", "/usr/share/misc/pnp.ids")

EDID_HEADER = b"\x00\xff\xff\xff\xff\xff\xff\x00"

_PNP_NAMES = None


def output_name(path):
    """`/sys/class/drm/card0-eDP-1/edid` describes the connector KScreen calls `eDP-1`."""
    parent = os.path.basename(os.path.dirname(path))
    if parent.startswith("card"):
        return parent.split("-", 1)[-1]

    return os.path.splitext(os.path.basename(path))[0]


def read_edid(path):
    try:
        with open(path, "rb") as handle:
            data = handle.read()
    except OSError:
        return b""

    return data if data[:8] == EDID_HEADER else b""


def data_blocks(block):
    """The CTA-861 data blocks of one extension block, as (tag, payload) pairs."""
    if len(block) < 4 or block[0] != CTA_EXTENSION:
        return

    end = min(block[2], len(block))
    position = 4
    while position < end:
        header = block[position]
        length = header & 0x1F
        payload = block[position + 1:position + 1 + length]
        if len(payload) < length:
            return
        yield (header >> 5) & 0x07, payload
        position += 1 + length


def pnp_names():
    """The PNP ID to vendor name table, if the distribution ships one."""
    global _PNP_NAMES
    if _PNP_NAMES is not None:
        return _PNP_NAMES

    names = {}
    for path in PNP_DATABASE_PATHS:
        try:
            with open(path, encoding="utf-8", errors="replace") as handle:
                for line in handle:
                    code, separator, name = line.rstrip("\n").partition("\t")
                    if separator and code.strip() and name.strip():
                        names.setdefault(code.strip(), name.strip())
        except OSError:
            continue

    _PNP_NAMES = names
    return names


def manufacturer_code(data):
    """The three-letter PNP ID stored big-endian in the EDID vendor field."""
    if len(data) < 10:
        return ""

    value = (data[8] << 8) | data[9]
    return "".join(
        chr(((value >> shift) & 0x1F) + ord("@")) for shift in (10, 5, 0)
    )


def descriptor_text(payload):
    """The text of a display descriptor, up to its newline or NUL terminator."""
    text = payload.split(b"\x00", 1)[0]
    text = text.split(b"\n", 1)[0]
    return text.decode("ascii", errors="ignore").rstrip(" \t\r")


def descriptors(data):
    """The 18-byte display descriptors of the base block, as (tag, text) pairs."""
    for offset in range(54, 126, 18):
        descriptor = data[offset:offset + 18]
        if len(descriptor) < 18:
            return
        if descriptor[0] == 0 and descriptor[1] == 0 and descriptor[2] == 0:
            yield descriptor[3], descriptor_text(descriptor[5:18])


def panel_metadata(data):
    """The monitor identity fields the compositor does not expose on its own."""
    code = manufacturer_code(data)
    product = int.from_bytes(data[10:12], "little") if len(data) >= 12 else 0
    numeric_serial = int.from_bytes(data[12:16], "little") if len(data) >= 16 else 0

    product_name = ""
    serial_number = ""
    if len(data) >= 128:
        for tag, text in descriptors(data):
            if tag == DESCRIPTOR_PRODUCT_NAME and not product_name:
                product_name = text
            elif tag == DESCRIPTOR_SERIAL_NUMBER and not serial_number:
                serial_number = text

    return {
        "manufacturerCode": code,
        "manufacturer": pnp_names().get(code, code) if code else "",
        "model": product_name or (str(product) if product else ""),
        "product": product,
        "serial": serial_number or (str(numeric_serial) if numeric_serial else ""),
    }


def supports_hdr(data):
    if len(data) < 128:
        return False

    for index in range(1, data[126] + 1):
        for tag, payload in data_blocks(data[index * 128:(index + 1) * 128]):
            if tag == EXTENDED_TAG and len(payload) >= 2 and payload[0] == HDR_STATIC_METADATA:
                if payload[1] & HDR_TRANSFER_FUNCTIONS:
                    return True

    return False


def main(argv):
    paths = argv[1:2] if argv[:1] == ["--file"] else sorted(glob.glob("/sys/class/drm/*/edid"))

    reports = []
    for path in paths:
        data = read_edid(path)
        if data:
            report = {"output": output_name(path), "hdr": supports_hdr(data)}
            report.update(panel_metadata(data))
            reports.append(report)

    print(json.dumps(reports))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
