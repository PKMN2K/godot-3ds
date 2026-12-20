/**************************************************************************/
/*  runtime.c                                                             */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#include "runtime.h"

#include "internal.h"
#include <3ds/env.h>
#include <3ds/gfx.h>
#include <3ds/services/apt.h>
#include <3ds/services/fs.h>
#include <3ds/services/hid.h>
#include <3ds/srv.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>

// Glue between libctru's startup routines and unmodified Arm GNU newlib.
u32 __ctru_linear_heap_size = 4 << 20;
char *fake_heap_start, *fake_heap_end;
const size_t __tdata_align = 8;
extern void __system_allocateHeaps(void);
extern Result __sync_init(void);
extern void (*__init_array_start[])(void), (*__init_array_end[])(void);
extern void __libctru_exit(int rc) __attribute__((noreturn));
void (*__system_retAddr)(void);
__attribute__((weak)) const char save_path[] = "/dual-runtime.sav"; // codespell:ignore sav

void initThreadVars(Thread t) {
	ThreadVars *tv = getThreadVars();
	tv->magic = THREADVARS_MAGIC;
	tv->thread_ptr = t;
	tv->reent = t ? &t->reent : _impure_ptr;
	tv->tls_tp = (void *)((uintptr_t)(t ? t->stacktop : __tls_start) - 8);
	tv->srv_blocking_policy = false;
	__builtin_arm_set_fpscr(3 << 24);
}

void *_sbrk(ptrdiff_t n) {
	static char *cur;
	if (!cur) {
		cur = fake_heap_start;
	}
	if (n > fake_heap_end - cur || n < fake_heap_start - cur) {
		errno = ENOMEM;
		return (void *)-1;
	}
	char *old = cur;
	cur += n;
	return old;
}

static int read_exact(Handle file, u32 offset, void *dst, u32 n) {
	u8 *p = dst;
	while (n) {
		u32 actual = 0, chunk = n > 0x40000 ? 0x40000 : n;
		if (R_FAILED(FSFILE_Read(file, &actual, offset, p, chunk)) || actual != chunk) {
			return 0;
		}
		offset += chunk;
		p += chunk;
		n -= chunk;
	}
	return 1;
}

static int sd_open(Handle *h, const char *name, u32 flags) {
	FS_Path empty = { PATH_EMPTY, 1, "" };
	FS_Path path = { PATH_ASCII, strlen(name) + 1, name };
	return R_SUCCEEDED(FSUSER_OpenFileDirectly(h, ARCHIVE_SDMC, empty, path, flags, 0));
}

int save_data(void *buffer, int size, int write) {
	Handle h;
	u32 flags = write ? FS_OPEN_WRITE | FS_OPEN_CREATE : FS_OPEN_READ;
	if (size <= 0 || !buffer || !sd_open(&h, save_path, flags)) {
		return 0;
	}
	int ok;
	if (write) {
		u32 done = 0;
		ok = R_SUCCEEDED(FSFILE_Write(h, &done, 0, buffer, size, FS_WRITE_FLUSH)) && done == (u32)size;
	} else {
		ok = read_exact(h, 0, buffer, size);
	}
	FSFILE_Close(h);
	return ok;
}

void *asset_load(int *length) {
	if (!length) {
		return NULL;
	}
	*length = 0;
	Handle file;
	u32 base = 0;
	const char *args = envGetSystemArgList();
	const char *name = args && *args ? args + 4 : NULL;
	// Homebrew Launcher passes argv[0]. Emulators may mount RomFS directly.
	if (name && !strncmp(name, "sdmc:/", 6) && sd_open(&file, name + 5, FS_OPEN_READ)) {
		if (!read_exact(file, 40, &base, 4)) {
			FSFILE_Close(file);
			return NULL;
		}
	} else {
		u8 zero[12] = { 0 };
		FS_Path empty = { PATH_EMPTY, 1, "" }, path = { PATH_BINARY, 12, zero };
		if (R_FAILED(FSUSER_OpenFileDirectly(&file, ARCHIVE_ROMFS, empty, path, FS_OPEN_READ, 0))) {
			return NULL;
		}
	}

	// Match the single-file layout written by pack.py. All offsets and sizes
	// in this use of RomFS fit in 32 bits.
	u32 meta[35];
	void *buffer = NULL;
	if (read_exact(file, base, meta, sizeof meta) && meta[9] == sizeof meta &&
			meta[24] == 0 && meta[25] == 0 && meta[27] == 0 &&
			meta[26] && meta[26] < (64 << 20)) {
		u32 size = meta[26];
		buffer = malloc(size);
		if (buffer && read_exact(file, base + sizeof meta, buffer, size)) {
			*length = size;
		} else {
			free(buffer);
			buffer = NULL;
		}
	}
	FSFILE_Close(file);
	return buffer;
}

int main(void) {
	if (!envIsHomebrew()) {
		__system_retAddr = NULL;
	}
	__sync_init();
	initThreadVars(NULL);
	__system_allocateHeaps();
	for (void (**p)(void) = __init_array_start; p < __init_array_end; p++) {
		(*p)();
	}

	if (R_FAILED(srvInit())) {
		__libctru_exit(1);
	}
	if (R_FAILED(aptInit())) {
		goto close_srv;
	}
	if (R_FAILED(hidInit())) {
		goto close_apt;
	}
	if (R_FAILED(fsInit())) {
		goto close_hid;
	}
	gfxInit(GSP_RGB565_OES, GSP_RGB565_OES, false);
	while (aptMainLoop()) {
		hidScanInput();
		u32 keys = hidKeysHeld();
		keys |= (keys >> 24) & 0xf0; // Mirror Circle Pad directions to D-pad bits.
		touchPosition t;
		hidTouchRead(&t);
		uint16_t *top = (uint16_t *)gfxGetFramebuffer(GFX_TOP, GFX_LEFT, NULL, NULL);
		uint16_t *bottom = (uint16_t *)gfxGetFramebuffer(GFX_BOTTOM, GFX_LEFT, NULL, NULL);
		int result = play(top, bottom, keys, keys & KEY_TOUCH ? t.px : -1, keys & KEY_TOUCH ? t.py : -1);
		if (result == 0) {
			gfxFlushBuffers();
			gfxSwapBuffers();
		} else if (result != PLAY_HOLD) {
			break;
		}
		gspWaitForVBlank();
	}
	gfxExit();
	fsExit();
close_hid:
	hidExit();
close_apt:
	aptExit();
close_srv:
	srvExit();
	__libctru_exit(0);
}

// The file API above uses FSUSER directly. Newlib file descriptors, signals
// and wall-clock time are unavailable in this small runtime.
int _close(int fd) {
	errno = EBADF;
	return -1;
}
off_t _lseek(int fd, off_t off, int whence) {
	errno = EBADF;
	return -1;
}
ssize_t _read(int fd, void *p, size_t n) {
	errno = EBADF;
	return -1;
}
ssize_t _write(int fd, const void *p, size_t n) {
	errno = EBADF;
	return -1;
}
int _fstat(int fd, struct stat *st) {
	errno = EBADF;
	return -1;
}
int _isatty(int fd) {
	errno = EBADF;
	return 0;
}
int _getpid(void) {
	u32 pid = 0;
	svcGetProcessId(&pid, CUR_PROCESS_HANDLE);
	return (int)pid;
}
int _kill(int pid, int signal) {
	errno = ENOSYS;
	return -1;
}
int _gettimeofday(struct timeval *time, void *zone) {
	errno = ENOSYS;
	return -1;
}
