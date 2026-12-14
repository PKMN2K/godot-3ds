# Run in a devkitPro 3DS development shell.
ARM := $(DEVKITARM)/bin/arm-none-eabi
CTR := $(DEVKITPRO)/libctru
FLAGS := -march=armv6k -mtune=mpcore -mfloat-abi=hard -mtp=soft -D__3DS__ -I$(CTR)/include -Wall -Wextra -O2 -ffunction-sections -mword-relocations
runtime.elf: main.c shader.h
	$(ARM)-gcc $(FLAGS) -specs=3dsx.specs $< -L$(CTR)/lib -lcitro3d -lctru -lm -o $@
shader.h: vertex.v.pica
	$(DEVKITPRO)/tools/bin/picasso -o vertex.bin $<
	python3 -c "print('static unsigned char shader[] __attribute__((aligned(4))) = {' + ','.join(map(str,open('vertex.bin','rb').read())) + '};')" > $@
clean:
	rm -f shader.h runtime.elf vertex.bin
