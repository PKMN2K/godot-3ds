# Reuse the pinned dual-screen startup, linker script and libctru staging.
.PHONY: all clean
all:
	$(MAKE) -C ../dual_runtime build/libctru/.ready
	$(MAKE) -C ../dual_runtime build/app.elf PLAY=../standalone/game.c
	mkdir -p build
	cp ../dual_runtime/build/app.elf build/mte.elf

clean:
	$(MAKE) -C ../dual_runtime clean
	rm -f build/mte.elf
