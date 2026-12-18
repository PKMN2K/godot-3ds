"""Exercise wild generation decisions in a local Omega Ruby USA Rev 2 DllField.cro."""

import argparse
import struct
from collections import Counter
from pathlib import Path

from encounter_reference import R0, R1, R2, R3, R4, R5, R6, R7, R8, SP
from fishing_reference import expect, run, word, write
from travel_reference import ACTOR, BASE, CODE, FIELD, MODULE, RETURN, STACK, read_reference
from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

R9, R10, FP = arm.UC_ARM_REG_R9, arm.UC_ARM_REG_R10, arm.UC_ARM_REG_R11
FLAGS = ACTOR + 0xA0
ROWS = ACTOR + 0x200


def reg(cpu, *pairs):
    for key, value in pairs:
        cpu.reg_write(key, value)


def u16(cpu, at):
    return struct.unpack("<H", cpu.mem_read(at, 2))[0]


def check_lead(cpu):
    # Supply the lead's ability and a ticket at the return site of Rand(100).
    for ability, flag, cutoff in [
        (9, 0x20000, 50),
        (42, 0x10000, 50),
        (46, 0x40000, 50),
        (55, 0x40000, 50),
        (72, 0x40000, 50),
        (22, 0x80000, 50),
        (51, 0x80000, 50),
        (28, 0x4000, 50),
        (14, 0x2000, 100),
        (56, 0x8000, 67),
    ]:
        for group in (0, 8):
            cpu.mem_write(ACTOR + 0x80, bytes([group]))
            cpu.mem_write(ACTOR + 0x91, bytes([ability, 0, 19]))
            for ticket in range(100):
                write(cpu, FLAGS, 0)
                write(cpu, STACK + 12, RETURN)
                reg(cpu, (R4, ACTOR), (R0, ticket), (R5, 0), (SP, STACK))
                run(cpu, MODULE + 0x9A86C, RETURN)
                expected = flag if ticket < cutoff and not (group and flag == 0x40000) else 0
                expect(u16(cpu, FLAGS) + 65536 * u16(cpu, FLAGS + 2), expected, "lead effect")
                if ability == 28:
                    cpu.mem_write(STACK + 0x20, b"\xff\xff")
                    reg(cpu, (R5, ACTOR), (SP, STACK))
                    run(cpu, MODULE + 0xE5B88, MODULE + 0xE5B98)
                    expect(u16(cpu, STACK + 0x20), 19 if ticket < 50 else 65535, "nature override")
    for lead_gender in (0, 1, 2):
        cpu.mem_write(ACTOR + 0x91, bytes([56, lead_gender, 19]))
        write(cpu, FLAGS, 0)
        write(cpu, STACK + 12, RETURN)
        reg(cpu, (R4, ACTOR), (R0, 0), (R5, 0), (SP, STACK))
        run(cpu, MODULE + 0x9A86C, RETURN)
        expect(word(cpu, FLAGS), 0 if lead_gender == 2 else 0x8000, "charm eligibility")
        cpu.mem_write(ROWS + 16, b"\0")
        reg(cpu, (R7, ROWS), (R4, ACTOR))
        run(cpu, MODULE + 0x9AF4C, MODULE + 0x9AF9C)
        expect(cpu.mem_read(ROWS + 16, 1)[0], (2, 1, 0)[lead_gender], "charm target")
    print("Verified ten lead ability IDs, horde exception, gender and nature overrides.")


def check_types(cpu):
    # Stop at the form database calls. Supply primary and secondary types
    # from a synthetic pool, retaining the original loops and slot buffer.
    for flag, target, begin, load, second, after in [
        (0x10000, 8, 0x9AAE4, 0x9AB30, 0x9AB3C, 0x9AB48),
        (0x20000, 12, 0x9AB98, 0x9ABE4, 0x9ABF0, 0x9ABFC),
    ]:
        for count in (1, 5):
            members = [(target, 1), (3, 4), (1, target)] * count
            cpu.mem_write(ROWS, b"".join(struct.pack("<HBB", idx + 1, 3, 5) for idx in range(len(members))))
            write(cpu, ACTOR + 0x70, 3)
            write(cpu, ACTOR + 0x74, count)
            reg(cpu, (R4, ACTOR), (R8, ROWS), (R1, flag), (SP, STACK))
            run(cpu, MODULE + begin, MODULE + load)
            expected = []
            for i, (a, b) in enumerate(members):
                expect(cpu.reg_read(R0), i + 1, "lookup order")
                if target in (a, b):
                    expected.append(i // count)
                run(cpu, MODULE + load + 4, MODULE + second)
                cpu.reg_write(R0, a)
                run(cpu, MODULE + second + 4, MODULE + after)
                cpu.reg_write(R0, b)
                run(cpu, MODULE + after + 4, MODULE + (load if i + 1 < len(members) else 0x9AC44))
            expect(cpu.reg_read(R0), len(expected), "matching slot count")
            for ticket, slot in enumerate(expected):
                cpu.reg_write(R0, ticket)
                run(cpu, MODULE + 0x9AC48, MODULE + 0x9ACB8)
                expect(cpu.reg_read(R0), slot, "matching slot")
    print("Verified primary and secondary type matches, including per-member horde selection.")


def check_levels(cpu):
    reg(cpu, (R4, ACTOR), (SP, STACK))
    for flags in (0, 0x40000):
        write(cpu, FLAGS, flags)
        for ticket in range(12):
            reg(cpu, (R0, ticket), (R5, 4), (R6, ROWS))
            cpu.mem_write(ROWS, struct.pack("<HBB", 7, 4, 15))
            run(cpu, MODULE + 0x9AD4C, MODULE + 0x9AD70)
            expect(u16(cpu, STACK + 0x40), min(15, 4 + ticket + (5 if flags else 0)), "variable level")
        cpu.mem_write(ROWS, struct.pack("<HBBHBBHBB", 7, 3, 3, 8, 5, 30, 7, 5, 11))
        reg(cpu, (R5, 3), (R6, ROWS), (R9, ROWS), (R10, 3))
        run(cpu, MODULE + 0x9AE10, MODULE + 0x9AE6C)
        expect(u16(cpu, STACK + 0x40), 11 if flags else 3, "fixed level")
    for flags in (0, 4, 0x80000, 0x80004, 0x80008):
        for lead in range(3, 13):
            write(cpu, FLAGS, flags)
            cpu.mem_write(ACTOR + 0x94, bytes([lead]))
            write(cpu, STACK + 0x38, 5)
            blocked = not (flags & 8) and ((flags & 4 and lead > 5) or (flags & 0x80000 and lead >= 10))
            run(cpu, MODULE + 0x9AFB0, MODULE + (0x9AFF4 if blocked else 0x9B000))
    print("Verified ranged and fixed level boosts, Repel and five-level suppression.")


def check_items(cpu):
    # Use nonzero synthetic hold items. Equal first and second slots
    # take the guaranteed branch before the RNG call.
    write(cpu, MODULE + 0xE5CEC, MODULE + 0x141F50)
    reg(cpu, (R5, ACTOR), (R7, 0), (SP, STACK))
    for common in (0, 11):
        cpu.mem_write(STACK + 0x38, struct.pack("<HHH", common, common, 33))
        run(cpu, MODULE + 0xE5C70, MODULE + 0xE5BD8)
        expect(cpu.reg_read(R1), common, "identical slots")
    cpu.mem_write(STACK + 0x38, struct.pack("<HHH", 11, 22, 33))
    for flags in (0, 0x2000):
        write(cpu, FLAGS, flags)
        counts = Counter()
        for ticket in range(100):
            cpu.reg_write(R0, ticket)
            run(cpu, MODULE + 0xE5C88, MODULE + 0xE5BD8)
            counts[cpu.reg_read(R1)] += 1
        expect(dict(counts), {0: 20, 11: 60, 22: 20} if flags else {0: 45, 11: 50, 22: 5}, "item distribution")
    print("Verified common, rare, third and identical item slots, with and without Compound Eyes.")


def check_search(cpu):
    # Two matching species and form entries, a different form and a different species.
    cpu.mem_write(ROWS, struct.pack("<HBBHBBHBBHBB", 7, 3, 40, 0x807, 13, 17, 8, 16, 30, 7, 9, 12))
    write(cpu, STACK + 0x3C, ACTOR)
    for flags in (0, 0x40000):
        for ticket in (0, 1):
            write(cpu, FLAGS, flags)
            reg(
                cpu,
                (SP, STACK),
                (R0, 0),
                (R1, 0),
                (R2, ROWS + 2),
                (R4, 7),
                (R5, 0),
                (R6, STACK + 0x24),
                (R7, ROWS),
                (R8, 4),
            )
            run(cpu, MODULE + 0x7D864, MODULE + (0x7D900 if flags else 0x7D8EC))
            if not flags:
                expect(cpu.reg_read(R0), 2, "matching minima")
                cpu.reg_write(R0, ticket)
                run(cpu, MODULE + 0x7D8F0, MODULE + 0x7D900)
            expect(cpu.reg_read(R6), 9 if flags or ticket else 3, "target level")
    print("Verified DexNav target matching and minimum level selection.")
    for location, table in [
        (0xE59B0, 0xF3844),
        (0xE59B4, 0xF3860),
        (0xE59B8, 0xF3890),
        (0xE59BC, 0xF3878),
        (0xE59C0, 0xF38D8),
    ]:
        write(cpu, MODULE + location, MODULE + table)
    reg(cpu, (SP, STACK), (R10, ACTOR))
    limits = (0, 5, 10, 25, 50, 100)
    for level in range(102):
        cpu.reg_write(R5, level)
        run(cpu, MODULE + 0xE5734, MODULE + 0xE5774)
        expect(cpu.reg_read(R6), sum(level >= n for n in limits) - 1, "search tier")
    for tier, (first, second) in enumerate([(40, 10), (40, 10), (45, 15), (50, 20), (50, 20), (50, 30)]):
        for boost in (0, 5):
            write(cpu, FLAGS, 0x2000 if boost else 0)
            for ticket in range(100):
                reg(cpu, (R0, ticket), (R6, tier), (R7, 0))
                slot = 1 if ticket < first + boost else 2 if ticket < first + second + 2 * boost else 0
                run(cpu, MODULE + 0xE5818, MODULE + (0xE5858 if slot else 0xE5874))
                expect(cpu.reg_read(R0) if slot else cpu.reg_read(R7), 16 + slot if slot else 0, "search item")
    print("Verified six DexNav search tiers and their held item tables.")


def check_horde(cpu):
    write(cpu, ACTOR + 0x6C, 5)
    reg(cpu, (SP, STACK), (R4, ACTOR))
    for ticket in range(100):
        write(cpu, STACK + 0x3C, 0xFFFFFFFF)
        cpu.reg_write(R0, ticket)
        run(cpu, MODULE + 0x9ADB4, MODULE + (0x9ADC4 if ticket < 20 else 0x9AD14))
        if ticket < 20:
            expect(cpu.reg_read(R0), 5, "hidden slot range")
            cpu.reg_write(R0, ticket % 5)
            run(cpu, MODULE + 0x9ADC8, MODULE + 0x9AD14)
        for idx in range(5):
            cpu.mem_write(ACTOR + 18 * idx + 7, b"\0")
        run(cpu, MODULE + 0x9B000, MODULE + 0x9B01C)
        for idx in range(5):
            expect(
                cpu.mem_read(ACTOR + 18 * idx + 7, 1)[0], 3 if ticket < 20 and idx == ticket % 5 else 0, "hidden slot"
            )
    print("Verified the single horde hidden-slot override and 20% cutoff.")


def check_chain(cpu):
    # The field module calls the .code bonus selector before 0x7d54c.
    # Use ordinary searches. The separate state 2 inhibits the bonus.
    for prior in range(100):
        write(cpu, ACTOR + 0xA8, prior)
        for draw in (3, 4, 99):
            forced = (prior + 1) % 5 == 0
            reg(cpu, (R0, ACTOR), (R4, ACTOR), (SP, STACK))
            run(cpu, BASE + 0x302600, BASE + (0x30265C if forced else 0x302634))
            if not forced:
                cpu.reg_write(R0, draw)
                run(cpu, BASE + 0x302638, BASE + 0x30265C)
            boosted = forced or draw < 4
            expect(cpu.mem_read(ACTOR + 0xAC, 1)[0], int(boosted), "bonus")
            write(cpu, STACK + 0x40, int(boosted))
            reg(cpu, (FP, prior + 1), (R3, 6))
            run(cpu, MODULE + 0xE5690, MODULE + 0xE5694)
            run(cpu, MODULE + 0xE569C, MODULE + 0xE56C4)
            expect(cpu.reg_read(R4), 6 + prior // 5 + 10 * boosted, "level")
        cpu.reg_write(R0, ACTOR)
        run(cpu, BASE + 0x302590, BASE + 0x3025C4)
        expect(word(cpu, ACTOR + 0xA8), (prior + 1) % 100, "chain rollover")
    print("Verified 100 DexNav chain positions, bonus cadence and level increases.")


def check_bonuses(cpu):
    for tier, (hidden, egg, stars) in enumerate(
        [
            (0, 20, (0, 0, 0)),
            (0, 50, (10, 0, 0)),
            (5, 55, (15, 10, 0)),
            (15, 60, (20, 15, 5)),
            (20, 65, (15, 20, 5)),
            (25, 80, (10, 25, 10)),
        ]
    ):
        for boost in (0, 1):
            for ticket in range(100):
                write(cpu, STACK, 0)
                write(cpu, STACK + 0x40, boost)
                write(cpu, STACK + 0x48, ROWS)
                reg(cpu, (SP, STACK), (R0, ticket), (R6, tier), (R7, 0))
                run(cpu, MODULE + 0xE577C, MODULE + 0xE57A4)
                expect(word(cpu, STACK), 3 if ticket < hidden else 0, "hidden")
                # Distinct draws at each position test independent rolls.
                expected = 0
                for n in (3, 2, 1):
                    draw = (ticket + 29 * n) % 100
                    cpu.reg_write(R0, draw)
                    if draw < stars[n - 1]:
                        expected = n
                    run(cpu, MODULE + 0xE57AC, MODULE + (0xE57E0 if expected or n == 1 else 0xE57A4))
                    if expected:
                        break
                expect(cpu.reg_read(R8), min(3, expected + boost), "perfect IVs")
                cpu.reg_write(R0, ticket)
                run(cpu, MODULE + 0xE57E8, MODULE + 0xE5810)
                expect(word(cpu, ROWS), int(boost or ticket < egg), "egg move")
    print("Verified hidden abilities, independent IV rolls, egg moves and boosts.")


def check_shiny(cpu):
    access = arm.UC_ARM_REG_C1_C0_2
    cpu.reg_write(access, cpu.reg_read(access) | (15 << 20))
    cpu.reg_write(arm.UC_ARM_REG_FPEXC, 1 << 30)
    write(cpu, FLAGS, 0)
    for level in (0, 1, 16, 17, 99, 100, 101, 150, 199, 200, 201, 300, 999):
        scaled = 6 * min(100, level) + 2 * max(0, min(level, 200) - 100) + max(0, level - 200)
        for chain in (1, 49, 50, 99, 100):
            for boost in (0, 1):
                write(cpu, STACK + 0x40, boost)
                reg(cpu, (R5, level), (R10, ACTOR), (FP, chain), (SP, STACK))
                run(cpu, MODULE + 0xE5874, MODULE + 0xE5928)
                expect(cpu.reg_read(R5), 1 + 4 * boost + {50: 5, 100: 10}.get(chain, 0), "shiny draws")
                expect(cpu.reg_read(R0), 10000, "shiny draw range")
                for ticket in range(17):
                    reg(cpu, (R0, ticket), (R6, 0))
                    run(cpu, MODULE + 0xE592C, MODULE + 0xE5944)
                    expect(cpu.reg_read(R6), int(ticket * 100 < scaled), "shiny threshold")
    print("Verified fractional shiny thresholds and chain milestones.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("code", type=Path)
    parser.add_argument("field", type=Path)
    args = parser.parse_args()
    cpu = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    cpu.mem_map(BASE, 0xE00000)
    cpu.mem_write(BASE, read_reference(args.code, CODE))
    cpu.mem_write(MODULE, read_reference(args.field, FIELD))
    check_lead(cpu)
    check_types(cpu)
    check_levels(cpu)
    check_items(cpu)
    check_search(cpu)
    check_horde(cpu)
    check_chain(cpu)
    check_bonuses(cpu)
    check_shiny(cpu)
