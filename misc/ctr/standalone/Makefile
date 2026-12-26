# Standalone ARM11 binary. Use the same pinned startup and SDK as dual_runtime.
CROSS ?= arm-none-eabi-
HOST_CXX ?= g++
CC := $(CROSS)gcc
DUAL := ../dual_runtime
LIB := $(DUAL)/build/libctru
C3D := build/citro3d
PIC := build/picasso
ARCH := -marm -march=armv6k -mtune=mpcore -mfpu=vfp -mfloat-abi=hard -mtp=soft -mword-relocations
FLAGS := $(ARCH) -O2 -ffunction-sections -fdata-sections -fno-strict-aliasing \
         -D__3DS__ -I$(LIB)/include -I$(LIB)/source -I$(C3D)/include
MODULES := attribs base buffers drawArrays effect immediate framebuffer renderqueue texenv texture uniforms
DRIVERS := gpu gx gxqueue shaderProgram shbin
OBJECTS := $(addprefix build/c3d-,$(addsuffix .o,$(MODULES))) \
           $(addprefix build/driver-,$(addsuffix .o,$(DRIVERS))) build/shader.o \
           build/cfgu.o build/dsp.o build/ndsp.o build/ndsp-channel.o build/ndsp-filter.o

# Match app.ld's 4 KiB segments even on toolchains with 64 KiB pages.
# makerom needs separate executable, read-only and writable loads.
CIA_LINK := -Wl,-z,max-page-size=4096,-z,separate-code
PLAY_SOURCE := game.cpp
APP_DIR := build

.PHONY: all clean sdk parity-checks ability-checks field-checks multi-checks stream-checks capacity-checks scenery-checks defaults-checks regular-checks
all: sdk build/field.shbin build/lua-arm.o build/mte-lua
	$(MAKE) build/renderer.a
	$(MAKE) -C $(DUAL) build/app.elf PLAY=../standalone/$(PLAY_SOURCE) \
		PLAYFLAGS="-x c++ -std=gnu++20 -fno-exceptions -fno-rtti -fno-threadsafe-statics" \
		CPPFLAGS="-I../standalone/build/citro3d/include -I../standalone/$(LUA)" \
		EXTRA="$(CIA_LINK) ../standalone/build/lua-arm.o -Wl,--defsym=__exidx_start=0,--defsym=__exidx_end=0 -Wl,--wrap=__system_allocateHeaps -Wl,--whole-archive ../standalone/build/renderer.a -Wl,--no-whole-archive"
	cp $(DUAL)/build/app.elf $(APP_DIR)/mte.elf

# Keep the diagnostic runtime separate from anything used by Studio.
regular-checks:
	mkdir -p build/regular-checks
	$(MAKE) all PLAY_SOURCE=tests/regular_checks.cpp APP_DIR=build/regular-checks

defaults-checks:
	mkdir -p build/defaults-checks
	$(MAKE) all PLAY_SOURCE=tests/defaults_checks.cpp APP_DIR=build/defaults-checks

parity-checks:
	mkdir -p build/parity-checks
	$(MAKE) all PLAY_SOURCE=tests/parity_checks.c APP_DIR=build/parity-checks

ability-checks:
	mkdir -p build/checks
	$(MAKE) all PLAY_SOURCE=tests/ability_checks.c APP_DIR=build/checks

field-checks:
	mkdir -p build/field-checks
	$(MAKE) all PLAY_SOURCE=tests/field_checks.c APP_DIR=build/field-checks

multi-checks:
	mkdir -p build/multi-checks
	$(MAKE) all PLAY_SOURCE=tests/multi_checks.c APP_DIR=build/multi-checks

capacity-checks:
	mkdir -p build/capacity-checks
	$(MAKE) all PLAY_SOURCE=tests/capacity_checks.c APP_DIR=build/capacity-checks

scenery-checks:
	mkdir -p build/scenery-checks
	$(MAKE) all PLAY_SOURCE=tests/scenery_checks.c APP_DIR=build/scenery-checks

stream-checks:
	mkdir -p build/stream-checks
	$(MAKE) all PLAY_SOURCE=tests/stream_checks.c APP_DIR=build/stream-checks

sdk: $(C3D)/include/citro3d.h
	$(MAKE) -C $(DUAL) build/libctru/.ready

$(C3D)/include/citro3d.h:
	mkdir -p $(C3D)
	curl -fsSL --retry 3 https://codeload.github.com/devkitPro/citro3d/tar.gz/9f21cf7b380ce6f9e01a0420f19f0763e5443ca7 -o build/citro3d.tgz
	echo 'e5471cf81a568402de6aeb49a9b7c885a6705e99b08c8177c0b872167bee8f6f  build/citro3d.tgz' | sha256sum -c -
	tar xzf build/citro3d.tgz --strip-components=1 -C $(C3D)

$(PIC)/source/picasso_frontend.cpp:
	mkdir -p $(PIC)
	curl -fsSL --retry 3 https://codeload.github.com/devkitPro/picasso/tar.gz/d522455ea59cd5cb9219c699b93eb7750039233c -o build/picasso.tgz
	echo 'b3588d3ae262540da06de31df99b933cfe82324f09282285634dec3cb7236cd7  build/picasso.tgz' | sha256sum -c -
	tar xzf build/picasso.tgz --strip-components=1 -C $(PIC)

build/assembler: $(PIC)/source/picasso_frontend.cpp
	$(HOST_CXX) -std=c++14 -O2 -DPACKAGE_STRING='"picasso"' $(PIC)/source/*.cpp -o $@

build/field.shbin: field.v.pica build/assembler
	build/assembler -o $@ $<

build/shader.o: build/field.shbin
	$(CROSS)objcopy -I binary -O elf32-littlearm -B arm --set-section-alignment .data=4 $< $@

build/cfgu.o build/dsp.o: build/%.o: $(LIB)/source/services/%.c
	$(CC) $(FLAGS) -c $< -o $@

build/ndsp%.o: $(LIB)/source/ndsp/ndsp%.c
	$(CC) $(FLAGS) -c $< -o $@

build/ndsp.o: $(LIB)/source/ndsp/ndsp.c
	$(CC) $(FLAGS) -c $< -o $@

build/driver-%.o: $(LIB)/source/gpu/%.c
	$(CC) $(FLAGS) -c $< -o $@

build/c3d-%.o: $(C3D)/source/%.c
	$(CC) $(FLAGS) -DCITRO3D_BUILD -c $< -o $@

build/renderer.a: $(OBJECTS)
	$(CROSS)ar rcs $@ $^

clean:
	$(MAKE) -C $(DUAL) clean
	rm -f build/mte-lua build/mte-lua.exe build/*.o build/renderer.a build/assembler build/field.shbin build/mte.elf build/checks/mte.elf build/stream-checks/mte.elf build/capacity-checks/mte.elf build/regular-checks/mte.elf

include lua.mk
