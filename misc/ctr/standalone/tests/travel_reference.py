"""Optional read-only motion measurements for Omega Ruby USA Rev 2.

Run on a local decompressed ExeFS .code and RomFS DllField.cro with Unicorn 2.
Neither file nor the emulator is needed for the standalone application.
"""

import argparse
import hashlib
import math
import struct
from pathlib import Path

from unicorn import UC_ARCH_ARM, UC_MODE_ARM, Uc
from unicorn import arm_const as arm

CODE = "d587c98ac5c4dedacf9be4baf2d6b7d10169e6a63f8bc35b132002cc27bc1a37"
FIELD = "23248ab0d170c2cc2b20d2bd4e7a70aeb4f57485b69b7b3d1b542958546c1455"
BASE, ACTOR, STACK, RETURN = 0x100000, 0x800000, 0x950000, 0xB00000


def read_reference(path, expected):
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected:
        raise ValueError(f"Expected the decompressed USA Rev 2 file for {path.name}")
    return data


def measure(machine, offset, speed=0, heading=0, pressure=1, state=4, terrain=0):
    """Start facing +Z. Return the direction, velocity and acceleration in XZ."""
    machine.mem_write(ACTOR, bytes(0x2000))
    machine.mem_write(ACTOR + 0x89C, struct.pack("<I", ACTOR + 0xC00))
    machine.mem_write(ACTOR + 0x59, bytes([state]))
    machine.mem_write(ACTOR + 0x148, struct.pack("<I", terrain << 24))
    for address in (0x1C, 0x28):
        machine.mem_write(ACTOR + address, struct.pack("<3f", 0, 0, 1))
    machine.mem_write(ACTOR + 0x864, struct.pack("<3f", 0, 0, speed))
    angle = math.radians(heading)
    for address in (0x84C, 0x858):
        machine.mem_write(ACTOR + address, struct.pack("<3f", math.sin(angle), 0, math.cos(angle)))

    # The movement commands take a flag, the two swim commands a scratch
    # vector. The release commands use neither. The terrain byte changes steering independently of ground height.
    extra = int(offset in (0x3E0CDC, 0x3E0B60, 0x3E31A4, 0x3E2A94, 0x3E2B24))
    if offset in (0x3E0E94, 0x3DF65C):
        extra = ACTOR + 0x1400
    machine.mem_write(STACK, struct.pack("<3I", ACTOR + 0x1300, extra, 0))
    machine.reg_write(arm.UC_ARM_REG_SP, STACK)
    machine.reg_write(arm.UC_ARM_REG_LR, RETURN)
    for reg, relative in zip(
        (arm.UC_ARM_REG_R0, arm.UC_ARM_REG_R1, arm.UC_ARM_REG_R2, arm.UC_ARM_REG_R3),
        (0, 0x84C, 0x1100, 0x1200),
    ):
        machine.reg_write(reg, ACTOR + relative)
    machine.reg_write(arm.UC_ARM_REG_S0, struct.unpack("<I", struct.pack("<f", pressure))[0])
    machine.emu_start(BASE + offset, RETURN, count=20000)
    if machine.reg_read(arm.UC_ARM_REG_PC) != RETURN:
        raise RuntimeError(f"Motion routine at {offset:#x} did not return")
    return [struct.unpack("<f4xf", machine.mem_read(ACTOR + i, 12)) for i in (0x1100, 0x1200, 0x1300)]


def close(label, observed, expected, tolerance=0.00001):
    if not math.isclose(observed, expected, abs_tol=tolerance):
        raise ValueError(f"{label} gave {observed}, expected {expected}")


MODULE = 0xC00000


def command_handlers(field):
    """Resolve local CRO relocations for the field command table without loading the game."""
    table, count = struct.unpack_from("<II", field, 0xC8)
    bases = [struct.unpack_from("<I", field, table + i * 12)[0] for i in range(count)]
    table, count = struct.unpack_from("<II", field, 0x128)
    handlers = {}
    for i in range(count):
        src, kind, off = struct.unpack_from("<III", field, table + i * 12)
        address = bases[src & 15] + (src >> 4)
        if 0x141FE4 <= address < 0x142064:
            handlers[(address - 0x141FE4) // 8] = bases[(kind >> 8) & 15] + off
    return handlers


def swim_command(machine, field, number):
    """Run EventFieldSkillSwimOn with a stub for the party species getter."""
    (special,) = struct.unpack_from("<I", field, 0x2D108)
    machine.reg_write(arm.UC_ARM_REG_R4, ACTOR)
    machine.reg_write(arm.UC_ARM_REG_R9, special)
    machine.reg_write(arm.UC_ARM_REG_R8, special - 0x3F)
    pc = 0x2D2B0
    for _ in range(40):
        if pc == 0x2D2F4:
            return machine.reg_read(arm.UC_ARM_REG_R1)
        if pc in (0x2D2B4, 0x2D2D8, 0x2D368):
            machine.reg_write(arm.UC_ARM_REG_R0, number)
            pc += 4
        else:
            machine.emu_start(MODULE + pc, 0, count=1)
            pc = machine.reg_read(arm.UC_ARM_REG_PC) - MODULE
    raise RuntimeError("Surf command did not resolve")


def passes_slope(machine, downhill, heading, travel, action):
    """Exercise the slip gate with an explicit facing and the real direction delta."""
    machine.reg_write(arm.UC_ARM_REG_R4, ACTOR + 0x200)
    machine.mem_write(ACTOR + 0x214, struct.pack("<I", ACTOR))
    machine.mem_write(ACTOR + 0x24, bytes([travel]))
    machine.mem_write(ACTOR + 0x18, struct.pack("<H", action))
    machine.reg_write(arm.UC_ARM_REG_R8, downhill)
    pc = 0x221AC
    for _ in range(30):
        if pc in (0x221EC, 0x22288):
            return pc == 0x22288
        if pc == 0x221CC:
            # Substitute the model facing getter. Its vector table is set up at game startup.
            machine.reg_write(arm.UC_ARM_REG_R0, heading)
            pc += 4
        elif pc == 0x221D8:
            machine.reg_write(arm.UC_ARM_REG_LR, RETURN)
            machine.emu_start(BASE + 0x2F15E4, RETURN, count=128)
            pc += 4
        else:
            machine.emu_start(MODULE + pc, 0, count=1)
            pc = machine.reg_read(arm.UC_ARM_REG_PC) - MODULE
    raise RuntimeError("Slope gate did not resolve")


def field_constants(machine, field):
    machine.mem_map(MODULE, 0x150000)
    machine.mem_write(MODULE, field)
    handlers = command_handlers(field)
    for species, command, state, cap in ((261, 4, 7, 5), (382, 13, 8, 5), (319, 14, 9, 9), (320, 15, 10, 5)):
        selected = swim_command(machine, field, species)
        close("Surf command", selected, command)
        routine = handlers[selected]
        # The ordinary command sets the state later in its handler.
        offset = routine + (0x70 if selected == 4 else 0)
        reg = arm.UC_ARM_REG_R1 if selected == 4 else arm.UC_ARM_REG_R2
        machine.emu_start(MODULE + offset, 0, count=1)
        actual = machine.reg_read(reg)
        close("Surf state", actual, state)
        close("Surf pace", measure(machine, 0x3DF65C, 10, state=actual)[1][1], cap)
        print(f"Species {species} selected command {selected}, state {actual}, speed limit {cap}")
    for tag, expected in ((0x69, 3), (0x6A, 2), (0x6B, 0), (0x6C, 1), (0x6D, 9), (0x6E, 9)):
        machine.reg_write(arm.UC_ARM_REG_R0, tag << 24)
        machine.reg_write(arm.UC_ARM_REG_LR, RETURN)
        machine.emu_start(BASE + 0x303860, RETURN, count=50)
        close("Slope direction", machine.reg_read(arm.UC_ARM_REG_R0), expected)
    # Walk the eight heading IDs in clockwise order. Only the uphill
    # octant and its two neighbors enter the no-slip branch on Mach.
    ring = [0, 5, 3, 7, 1, 6, 2, 4]
    for direction in range(4):
        for travel, action in ((0, 2), (1, 2), (1, 0), (2, 2)):
            actual = {heading for heading in ring if passes_slope(machine, direction, heading, travel, action)}
            expected = (
                {ring[(ring.index(direction) + delta) % 8] for delta in (3, 4, 5)}
                if (travel, action) == (1, 2)
                else set()
            )
            if actual != expected:
                raise ValueError(f"Slope {direction} at {travel}/{action} allowed {actual}, expected {expected}")
    for offset, ticks in ((0x481CC, 4), (0x4A1E8, 4), (0x4A514, 2), (0x4AA54, 2)):
        machine.emu_start(MODULE + offset, 0, count=1)
        close("Slope movement duration", machine.reg_read(arm.UC_ARM_REG_R2), ticks)


def check(code, field):
    machine = Uc(UC_ARCH_ARM, UC_MODE_ARM)
    machine.mem_map(BASE, 0xB00000)
    machine.mem_write(BASE, code)
    access = arm.UC_ARM_REG_C1_C0_2
    machine.reg_write(access, machine.reg_read(access) | (15 << 20))
    machine.reg_write(arm.UC_ARM_REG_FPEXC, 1 << 30)
    field_constants(machine, field)
    for name, routine, speed in (("Mach", 0x3E0CDC, 9), ("Acro", 0x3E0B60, 6.6)):
        facing, velocity, _ = measure(machine, routine, heading=90)
        close(name, math.hypot(*velocity), speed)
        close("facing", math.degrees(math.atan2(*facing)), 27, 0.0001)
        close("course", math.degrees(math.atan2(*velocity)), 72, 0.0001)
        close("reverse", measure(machine, routine, heading=180)[1][1], -speed)
        print(f"{name} bike at a right angle gave facing {facing} and velocity {velocity}")
        for tag in (0x6D, 0x6E):
            axis, direction, _ = measure(machine, routine, heading=90, terrain=tag)
            close("Rail facing X", axis[0], 1)
            close("Rail facing Z", axis[1], 0)
            close("Rail velocity X", direction[0], speed)
            close("Rail velocity Z", direction[1], 0)
    for speed, expected in ((9, 6.75), (6.75, 5.0625), (0.78, 0), (0.8, 0.6)):
        close("Mach release", measure(machine, 0x3E21F0, speed)[1][1], expected)
    for state, limit in ((4, 5), (9, 9), (11, 3.5), (12, 3.5), (13, 5.4), (14, 3.5)):
        close("Surf maximum", measure(machine, 0x3DF65C, 10, state=state)[1][1], limit)
    for routine, speeds in ((0x3E0E94, [0, 1.5, 3, 4.5, 5]), (0x3E0460, [5, 4, 3, 2, 1, 0])):
        for speed, expected in zip(speeds, speeds[1:]):
            _, velocity, acceleration = measure(machine, routine, speed)
            close("Surf speed", velocity[1] + acceleration[1], expected)
    close("slow Surf", measure(machine, 0x3E2B24, 3, pressure=0.4)[1][1], 2.552)
    close("slow Surf from rest", measure(machine, 0x3E2B24, pressure=0.1602131)[1][1], 0.304405)
    close("sneak minimum", measure(machine, 0x3E31A4, pressure=0)[1][1], 18 / 112)
    close("sneak maximum", measure(machine, 0x3E31A4)[1][1], 18 / 14)
    _, velocity, _ = measure(machine, 0x3E2A94, heading=45, pressure=0.9784498)
    close("walk X", velocity[0], 1.478876)
    close("walk Z", velocity[1], 2.035498)

    # Compare every point of the three Acro curves against the polynomial
    # fits used by the standalone runtime. The module stores rounded samples.
    for tick, distance in enumerate(struct.unpack_from("<9f", field, 0xF6EA0)):
        t = tick / 8
        close("hop", distance, 18 * (t + t * (1 - t) * (0.696948 - 0.228832 * t)), 0.001)
    for tick, fraction in enumerate(struct.unpack_from("<14f", field, 0xF6EE8)):
        close("side hop", fraction, min(1, tick / 10))
    for tick, angle in enumerate(struct.unpack_from("<15f", field, 0xF6F20)):
        t = max(0, min(1, (tick - 1) / 9))
        close("turn", angle, 180 * (t + t * (1 - t) * (0.923647 + 0.076351 * t)), 0.001)
    print("Walking, cycling, rail, slope, Surf and Acro curve measurements passed.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("code", type=Path)
    parser.add_argument("field", type=Path)
    args = parser.parse_args()
    check(read_reference(args.code, CODE), read_reference(args.field, FIELD))
