"""Measure fishing branches in a local Omega Ruby USA Rev 2 reference.

Pass a decompressed ExeFS .code, DllField.cro, DllFieldEventFishing.cro and
optionally the unmodified a/0/1/3 zone archive. All offsets are file-relative.
"""

import argparse
import struct
from collections import Counter
from pathlib import Path

from travel_reference import ACTOR, BASE, CODE, FIELD, MODULE, STACK, read_reference
from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

EVENT = 0xE00000
FISHING = "4a27f65e2f3c5f48c1b80a363649950f0ba5afc67ce76a4992dcfd70c4aa932c"
ZONES = "6fe152dffba1da2f6e8898906d535ffce0bb0af85693cfd89cae3220e9b7255b"
R0, R1, R2 = arm.UC_ARM_REG_R0, arm.UC_ARM_REG_R1, arm.UC_ARM_REG_R2
R4, R5, R8, SP = arm.UC_ARM_REG_R4, arm.UC_ARM_REG_R5, arm.UC_ARM_REG_R8, arm.UC_ARM_REG_SP


def expect(value, expected, name):
    if value != expected:
        raise ValueError(f"{name} gave {value}, expected {expected}")


def run(cpu, a, b):
    cpu.emu_start(a, b, count=300)
    expect(cpu.reg_read(arm.UC_ARM_REG_PC), b, f"exit at {a:#x}")


def word(cpu, address):
    return struct.unpack("<I", cpu.mem_read(address, 4))[0]


def write(cpu, address, value):
    cpu.mem_write(address, struct.pack("<I", value))


def periods(cpu):
    # Supply the result of the bounded RNG after verifying its argument.
    cpu.reg_write(R4, ACTOR)
    for start, count, offset, end, values in [
        (0x1400, 7, 0xD0, 0x141C, [30, 45, 60, 75, 90, 105, 120]),
        (0x15D4, 5, 0xD4, 0x1608, [10, 25, 40, 55, 60]),
    ]:
        run(cpu, EVENT + start, EVENT + start + 4)
        expect(cpu.reg_read(R0), count, "RNG bound")
        # The reaction code has a NOP immediately before its RNG call.
        after = 0x1408 if offset == 0xD0 else 0x15E0
        for k, ticks in enumerate(values):
            cpu.reg_write(R0, k)
            run(cpu, EVENT + after, EVENT + end)
            expect(word(cpu, ACTOR + offset), ticks, "timer")
        print(f"Timer +{offset:#x} in field ticks: {values}")
    for value, stop in [(1, 0x17FC), (2, 0x18D0)]:
        cpu.reg_write(SP, STACK)
        cpu.reg_write(R0, ACTOR)
        write(cpu, ACTOR + 0xD0, value)
        run(cpu, EVENT + 0x17E0, EVENT + stop)
    for value, stop in [(0, 0x1758), (1, 0x169C)]:
        write(cpu, ACTOR + 0xD4, value)
        run(cpu, EVENT + 0x1688, EVENT + stop)
    for rod in range(3):
        write(cpu, ACTOR + 0xE0, rod)
        cpu.reg_write(R0, ACTOR)
        run(cpu, EVENT + 0x17FC, EVENT + 0x1824)
        expect(cpu.reg_read(R5), 5 + rod, "table column")


def check_rate(cpu):
    # Feed the console hour into the time-table lookup, bypassing the RTC.
    for hour in range(24):
        cpu.reg_write(R4, 1)
        cpu.reg_write(R0, hour)
        run(cpu, BASE + 0xE7CCC, BASE + 0xE7CE8)
        cpu.reg_write(R0, cpu.reg_read(R4))
        cpu.reg_write(arm.UC_ARM_REG_R7, 0)
        run(cpu, EVENT + 0xB24, EVENT + (0xB30 if 4 <= hour <= 10 or 18 <= hour <= 19 else 0xB44))
        if 4 <= hour <= 10 or 18 <= hour <= 19:
            run(cpu, EVENT + 0xB40, EVENT + 0xB44)
        expect(cpu.reg_read(arm.UC_ARM_REG_R7), 20 if 4 <= hour <= 10 or 18 <= hour <= 19 else 0, "clock bonus")
    for n in range(4):
        cpu.reg_write(arm.UC_ARM_REG_R7, 0)
        for _ in range(n):
            run(cpu, EVENT + 0xC28, EVENT + 0xC2C)
        expect(cpu.reg_read(arm.UC_ARM_REG_R7), 20 * n, "terrain bonus")
    # Reproduce the call from the encounter builder, supplying the
    # fishing flag, the leading ability and a fixed roll at the RNG site.
    for ability in (0, 21, 60, 71):
        cpu.reg_write(R4, ACTOR)
        cpu.reg_write(R0, 0)
        cpu.reg_write(SP, STACK)
        write(cpu, ACTOR + 0xA0, 2)
        cpu.mem_write(ACTOR + 0x91, bytes([ability]))
        run(cpu, MODULE + 0x9A86C, MODULE + {21: 0x9A93C, 60: 0x9A93C, 71: 0x9A910}.get(ability, 0x9A950))
        for tag in (5, 6, 7):
            cpu.mem_write(ACTOR + 0x400 + tag, b"\x32")
            cpu.reg_write(R8, tag)
            for bonus in (0, 20, 40, 60, 80):
                cpu.reg_write(R5, ACTOR + 0x400)
                run(cpu, MODULE + 0x97E60, MODULE + 0x97E6C)
                cpu.reg_write(arm.UC_ARM_REG_R9, bonus)
                run(cpu, MODULE + 0x97E98, MODULE + 0x97E9C)
                cpu.reg_write(R0, ACTOR)
                cpu.reg_write(SP, STACK)
                run(cpu, MODULE + 0x7DCB4, MODULE + 0x7DCEC)
                rate = min(100, (49 + bonus) * (2 if ability in (21, 60) else 1))
                expect(cpu.reg_read(R0), rate, "bite rate")
                for ticket in (rate - 1, rate):
                    cpu.reg_write(arm.UC_ARM_REG_R6, rate)
                    cpu.reg_write(R0, ticket)
                    run(cpu, MODULE + 0x97EB0, MODULE + (0x97EC4 if ticket < rate else 0x97EB8))
    print("Verified clock, terrain bonuses, ability modifiers and bite thresholds.")


def check_chain(cpu):
    for streak in (0, 1, 10, 19, 20, 21, 9999):
        cpu.reg_write(R0, streak)
        cpu.reg_write(R4, ACTOR)
        run(cpu, MODULE + 0x7DF44, MODULE + 0x7DF54)
        for flags in (0, 2, 16, 18):
            cpu.reg_write(R5, ACTOR)
            cpu.reg_write(SP, STACK)
            write(cpu, ACTOR + 0xA0, flags)
            run(cpu, MODULE + 0xE5B30, MODULE + 0xE5B5C)
            expected = 1 + (2 if flags & 16 else 0) + (2 * min(streak, 20) if flags & 2 else 0)
            expect(cpu.mem_read(STACK + 0x23, 1)[0], expected, "personality rolls")
    print("Verified two additional rolls per prior success, capped at 20 links.")


def check_zones(data):
    # The last GARC member mirrors the encounter sections in the zone files.
    def integer(offset):
        return struct.unpack_from("<I", data, offset)[0]

    count = struct.unpack_from("<H", data, 36)[0]
    last = 28 + integer(32) + 12 + integer(40 + 4 * (count - 1))
    table = integer(16) + integer(last + 4)
    zones = struct.unpack_from("<H", data, table + 2)[0]
    offsets = [integer(table + 4 + i * 4) for i in range(zones)] + [integer(last + 12)]
    histogram = Counter(tuple(data[table + x + 5 : table + x + 8]) for x, y in zip(offsets, offsets[1:]) if x < y)
    expect(histogram, {(50, 50, 50): 68, (0, 0, 0): 82}, "rod columns")
    print("Verified all 68 fishing zone tables.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("code", "field", "fishing"):
        parser.add_argument(name, type=Path)
    parser.add_argument("zones", nargs="?", type=Path)
    args = parser.parse_args()
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, read_reference(args.code, CODE))
    cpu.mem_write(MODULE, read_reference(args.field, FIELD))
    cpu.mem_write(EVENT, read_reference(args.fishing, FISHING))
    periods(cpu)
    check_rate(cpu)
    check_chain(cpu)
    if args.zones:
        check_zones(read_reference(args.zones, ZONES))
