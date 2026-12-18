"""Check step pacing and encounter selection against local Omega Ruby USA Rev 2 files."""

import argparse
import struct
from collections import Counter
from pathlib import Path

from fishing_reference import ZONES, expect, run, write
from travel_reference import ACTOR, BASE, CODE, FIELD, MODULE, RETURN, STACK, read_reference
from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

R0, R1, R2, R3 = arm.UC_ARM_REG_R0, arm.UC_ARM_REG_R1, arm.UC_ARM_REG_R2, arm.UC_ARM_REG_R3
R4, R5, R6, R7, R8 = arm.UC_ARM_REG_R4, arm.UC_ARM_REG_R5, arm.UC_ARM_REG_R6, arm.UC_ARM_REG_R7, arm.UC_ARM_REG_R8
SP, LR = arm.UC_ARM_REG_SP, arm.UC_ARM_REG_LR
PROFILES = {1: (3, 1, 13, 2), 5: (3, 1, 13, 1), 6: (2, 18, 7, 8), 8: (2, 10, 11, 4), 9: (1, 12, 7, 3)}
ZONE = ACTOR + 0x400
RIDING = ACTOR + 0x800


def call(cpu, addr, *args):
    cpu.reg_write(SP, STACK)
    cpu.reg_write(LR, RETURN)
    for reg, value in zip((R0, R1, R2, R3), args):
        cpu.reg_write(reg, value)
    run(cpu, addr, RETURN)
    return cpu.reg_read(R0)


def check_steps(cpu):
    # Land attributes and water flags select a profile, or use the
    # one-based header index when the tile has no special behavior.
    # The header fallback reports an unrecognized tile via the debug logger.
    # Resume immediately after the log call with the return at 0x303af8.
    write(cpu, MODULE + 0x334, BASE + 0x303AF8)
    write(cpu, MODULE + 0x4304, BASE + 0x303ADC)
    write(cpu, MODULE + 0x4264, BASE + 0x303BC4)
    table = MODULE + 0xF308C
    write(cpu, MODULE + 0x7E0BC, table)
    tiles = {1: 0x20000000, 5: 0x27000000, 6: 0x24000000, 8: 0x2B000000, 9: 2, 12: 0x25000000, 2: 0x1F000000}
    for profile, tile in tiles.items():
        expect(call(cpu, MODULE + 0x7DFE8, 0, tile, 0, ZONE), table + 6 * (profile - 1), "tile choice")
    for alternate, normal in [(2, 1), (12, 6)]:
        expect(
            cpu.mem_read(table + 6 * (alternate - 1), 4), cpu.mem_read(table + 6 * (normal - 1), 4), "alternate pacing"
        )
    for profile, (increment, period, cap, grace) in PROFILES.items():
        tile = tiles[profile]
        cpu.mem_write(ZONE, bytes([profile]))
        # Exercise the header fallback using a neutral attribute.
        addr = call(cpu, MODULE + 0x7DFE8, 0, 0, 0, ZONE)
        expect(addr, table + 6 * (profile - 1), "header choice")
        for post in (False, True):
            cpu.mem_write(ACTOR, bytes(32))
            write(cpu, ACTOR + 8, 0xFFFFFFFF)
            if post:
                call(cpu, BASE + 0x30298C, ACTOR, tile)
            else:
                call(cpu, BASE + 0x302834, ACTOR, tile)
            write(cpu, STACK, addr)
            for step in range(1, 101):
                call(cpu, BASE + 0x302770, ACTOR, tile, 1, 0)
                rate = call(cpu, BASE + 0x3E4778, ACTOR, addr)
                n = step - grace if post else step - 1
                expected = 0 if n <= 0 and post else min(cap, 1 + increment * (n // period))
                expect(rate, expected, f"profile {profile}, post {post}, step {step}")
            # An attribute change restarts a streak. Changing only
            # position on an unchanged surface retains it.
            call(cpu, BASE + 0x302770, ACTOR, 0x1F000004, 1, 0)
            expect(call(cpu, BASE + 0x3E4778, ACTOR, addr), 1, "reset on change")
    print("Verified five step curves before and after battle over 100 steps each.")


def check_modifiers(cpu):
    # Intercept the movement state query and stop before the external
    # power adjustment. Supply a lead ability with a controlled roll.
    # The Surf action classifier returns 1 for movement IDs 10 and 18.
    for action in (0, 4, 7, 8, 9, 10, 18):
        cpu.mem_write(RIDING + 0x18, struct.pack("<H", action))
        cpu.reg_write(R4, RIDING)
        cpu.reg_write(SP, STACK)
        write(cpu, STACK + 4, RETURN)
        run(cpu, MODULE + 0x7C0B0, RETURN)
        expect(cpu.reg_read(R0), int(action in (10, 18)), "Surf movement modifier")
    for ability, factor in [(0, 100), (1, 50), (73, 50), (95, 50), (35, 200), (71, 200), (99, 200)]:
        cpu.mem_write(ACTOR, bytes(0xA4))
        cpu.mem_write(ACTOR + 0x91, bytes([ability]))
        cpu.reg_write(R4, ACTOR)
        cpu.reg_write(R0, 99)
        cpu.reg_write(R5, 0)
        cpu.reg_write(SP, STACK)
        cpu.reg_write(LR, RETURN)
        write(cpu, STACK + 12, RETURN)
        run(cpu, MODULE + 0x9A86C, RETURN)
        for item in (0, 224, 320):
            cpu.mem_write(ACTOR + 0x8E, struct.pack("<H", item))
            for mode, state, scale in [
                (0, 0, 100),
                (1, 0, 80),
                (2, 0, 80),
                (4, 0, 30),
                (13, 0, 30),
                (14, 1, 20),
                (15, 1, 20),
            ]:
                cpu.mem_write(RIDING + 0x24, bytes([mode]))
                for base in (1, 3, 7, 11, 13):
                    cpu.reg_write(SP, STACK)
                    cpu.reg_write(R0, ACTOR)
                    cpu.reg_write(R1, base)
                    cpu.reg_write(R3, RIDING)
                    run(cpu, MODULE + 0x7DCB4, MODULE + 0x7DD2C)
                    cpu.reg_write(R0, state)
                    run(cpu, MODULE + 0x7DD30, MODULE + 0x7DDC8)
                    modified = 2 * base // 3 if item else base * factor // 100
                    expect(cpu.reg_read(R1), modified * scale // 100, "lead, item and riding")
    print("Verified lead modifiers, held item precedence, bike and Surf rounding.")


def check_slots(cpu):
    # Skip the RNG call, resolving each CRO-local pointer to its weight table.
    land = [10] * 9 + [5, 4, 1]
    water = [50, 30, 15, 4, 1]
    small = [60, 35, 5]
    for fn, table, weights in [
        (0x9B13C, 0x141F29, land),
        (0x9AA30, 0x141F35, land),
        (0x9B0E4, 0x141694, water),
        (0x9B08C, 0x141699, water),
        (0x9A9D8, 0x141678, small),
        (0x9B194, 0x14167B, small),
        (0x9B034, 0x141F41, small),
    ]:
        write(cpu, MODULE + fn + 84, MODULE + table)
        slots = Counter()
        for ticket in range(100):
            cpu.reg_write(SP, STACK)
            run(cpu, MODULE + fn, MODULE + fn + 20)
            expect(cpu.reg_read(R0), 100, "random bound")
            cpu.reg_write(R0, ticket)
            run(cpu, MODULE + fn + 24, MODULE + fn + 80)
            slots[cpu.reg_read(R0)] += 1
        expect(dict(slots), dict(enumerate(weights)), "slot weights")
    for bonus in (0, 1):
        for ticket in range(100):
            cpu.reg_write(R0, bonus)
            cpu.reg_write(R7, 10)
            cpu.reg_write(R4, 0)
            run(cpu, MODULE + 0x8B4D0, MODULE + 0x8B4E0)
            cpu.reg_write(R0, ticket)
            run(cpu, MODULE + 0x8B4E4, MODULE + 0x8B4F4)
            expect(cpu.reg_read(R4), 8 if ticket < 10 + bonus * 10 else 0, "horde threshold")
    print("Verified seven weighted selections and the optional horde bonus over all 100 tickets.")


def check_zones(data):
    def integer(o):
        return struct.unpack_from("<I", data, o)[0]

    last = 28 + integer(32) + 12 + integer(40 + 4 * (struct.unpack_from("<H", data, 36)[0] - 1))
    start = integer(16) + integer(last + 4)
    offsets = [integer(start + 4 + i * 4) for i in range(struct.unpack_from("<H", data, start + 2)[0])] + [
        integer(last + 12)
    ]
    records = [data[start + x : start + y] for x, y in zip(offsets, offsets[1:]) if x < y]
    expect(Counter(map(len, records)), {260: 150}, "zone records")
    expect(Counter(z[0] for z in records), {0: 42, 1: 54, 6: 47, 8: 1, 12: 6}, "land")
    expect(Counter(z[1] for z in records), {0: 139, 5: 11}, "secondary land")
    expect(Counter(z[3] for z in records), {0: 82, 9: 68}, "water")
    expect(
        Counter((z[8], bool(struct.unpack_from("<H", z, 198)[0] & 2047)) for z in records),
        {(0, False): 76, (10, True): 74},
        "hordes",
    )
    print("Verified 150 encounter tables, 68 Surf tables and 74 horde pools.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("code", type=Path)
    parser.add_argument("field", type=Path)
    parser.add_argument("zones", type=Path, nargs="?")
    args = parser.parse_args()
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, read_reference(args.code, CODE))
    cpu.mem_write(MODULE, read_reference(args.field, FIELD))
    check_steps(cpu)
    check_modifiers(cpu)
    check_slots(cpu)
    if args.zones:
        check_zones(read_reference(args.zones, ZONES))
