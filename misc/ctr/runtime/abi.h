/**************************************************************************/
/*  abi.h                                                                 */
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

#ifndef ABI_H
#define ABI_H
// SPDX-License-Identifier: MIT
// Shared by the host compiler, the assembler and the ARM11 runtime.
#define CTR_CODE_BYTES 65536
#define CTR_MAX_ACTORS 32
#define CTR_STATE_FLOATS 128
#define CTR_HELD 6
#define CTR_PRESSED 14
#define CTR_VARIABLES 22
#define CTR_TEMP 64
#define CTR_SIGNATURE "GodotCTR-ARMv3!!"
#define CTR_END_SIGNATURE "GodotCTR-EndV3!!"

#define CTR_RIG_MAX_PALETTES 16
#define CTR_RIG_MAX_BINDS 96
#define CTR_RIG_MAX_DRAWS 64
#define CTR_RIG_MAX_FRAMES 241
#define CTR_RIG_MAX_CORNERS 36000
#define CTR_RIG_MAX_SAMPLES (2 * 1024 * 1024)
#define CTR_RIG_HZ 24
#define CTR_RIG_CLIPS 4

#endif // ABI_H
