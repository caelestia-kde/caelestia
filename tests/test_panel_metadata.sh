#!/usr/bin/env bash
# suite: fast

set -uo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO_ROOT/shell/scripts/panel_capabilities.py"
PYTHON="$(command -v python3 || command -v python)"

test_the_edid_reports_the_monitor_identity() {
    if [ -z "$PYTHON" ]; then
        skip_test "python3 not installed"
        return
    fi

    local dir report
    dir="$(new_tmpdir)"
    "$PYTHON" - "$dir" <<'PY'
import sys
from pathlib import Path

out = Path(sys.argv[1])


def descriptor(tag, text):
    payload = text.encode("ascii")[:13].ljust(13, b" ")
    return b"\x00\x00\x00" + bytes([tag]) + b"\x00" + payload


base = bytearray(128)
base[0:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
base[8:10] = bytes([0x51, 0xA1])  # PNP vendor code TMA
base[10:12] = (0x1234).to_bytes(2, "little")  # product code 4660
base[12:16] = (0x01020304).to_bytes(4, "little")  # numeric serial, overridden below
base[54:72] = descriptor(0xFC, "Test Panel\n")
base[72:90] = descriptor(0xFF, "SERIAL-7F3A\n")
base[126] = 1  # one CTA extension

# An extended-tag block carrying HDR Static Metadata with the PQ transfer function.
blocks = bytes([0xE6, 0x06, 0x05, 0x01, 0x7A, 0x7A, 0x52])
cta = bytearray(128)
cta[0] = 0x02
cta[1] = 0x03
cta[2] = 4 + len(blocks)
cta[4:4 + len(blocks)] = blocks

(out / "panel.edid").write_bytes(bytes(base) + bytes(cta))
PY

    report="$("$PYTHON" "$SCRIPT" --file "$dir/panel.edid")"

    assert_contains "$report" '"manufacturerCode": "TMA"' \
        "the three-letter vendor ID comes from the EDID"
    assert_contains "$report" '"model": "Test Panel"' \
        "the model is read from the product-name descriptor"
    assert_contains "$report" '"product": 4660' \
        "the numeric product code is kept"
    assert_contains "$report" '"serial": "SERIAL-7F3A"' \
        "the serial-number descriptor wins over the numeric serial"
    assert_contains "$report" '"hdr": true' \
        "adding the identity fields keeps the HDR report"

    rm -rf "$dir"
}
run_tests
