CROSS ?= arm-none-eabi-
CC := $(CROSS)gcc
PYTHON ?= python3

PLAY ?= demo.c
SCENE ?= demo.txt
OUTPUT ?= build/dual.3dsx
TITLE ?= Twin Tides
export TITLE

LIB := build/libctru
SRC := $(LIB)/source
ARCH := -marm -march=armv6k -mtune=mpcore -mfpu=vfp -mfloat-abi=hard -mtp=soft -mword-relocations
FLAGS := $(ARCH) -O2 -ffunction-sections -fdata-sections -fno-strict-aliasing \
         -D__3DS__ -I. -I$(LIB)/include -I$(SRC) $(CPPFLAGS)
LINK := -nostartfiles -Wl,-T,app.ld,--gc-sections,--emit-relocs
CTR := env srv gfx os thread synchronization svc system/readtp system/allocateHeaps system/ctru_exit \
       allocator/linear allocator/vram allocator/mem_pool allocator/mappable \
       services/gspgpu services/hid services/irrst services/fs services/apt \
       services/srvpm services/ptmu services/ptmsysm
OBJS := $(addprefix build/obj/,$(addsuffix .o,$(CTR))) \
        $(patsubst $(SRC)/%.c,build/obj/%.o,$(wildcard $(SRC)/util/rbtree/*.c)) \
        build/obj/startup.o build/obj/runtime.o build/obj/play.o

.PHONY: all clean FORCE
all: $(LIB)/.ready
	$(MAKE) build/app.elf
	$(PYTHON) pack.py build/app.elf "$(SCENE)" "$(OUTPUT)"

$(LIB)/.ready:
	$(PYTHON) setup.py

build/app.elf: $(OBJS) app.ld
	$(CC) $(FLAGS) $(LINK) -o $@ $(OBJS) $(EXTRA) -Wl,--start-group -lm -lc -lgcc -lnosys -Wl,--end-group

build/obj/play.o: FORCE
	@mkdir -p $(@D)
	$(CC) $(FLAGS) $(PLAYFLAGS) -Wall -c "$(PLAY)" -o $@

build/obj/runtime.o: runtime.c runtime.h
	@mkdir -p $(@D)
	$(CC) $(FLAGS) -Wall -c $< -o $@

build/obj/startup.o: startup.s
	@mkdir -p $(@D)
	$(CC) $(ARCH) -c $< -o $@

build/obj/%.o: $(SRC)/%.c
	@mkdir -p $(@D)
	$(CC) $(FLAGS) -c $< -o $@

build/obj/%.o: $(SRC)/%.cpp
	@mkdir -p $(@D)
	$(CC) $(FLAGS) -fno-rtti -fno-exceptions -std=gnu++11 -c $< -o $@

build/obj/%.o: $(SRC)/%.s
	@mkdir -p $(@D)
	$(CC) $(FLAGS) -x assembler-with-cpp -c $< -o $@

clean:
	rm -rf build/obj build/app.elf build/dual.3dsx
