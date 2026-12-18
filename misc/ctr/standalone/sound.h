/**************************************************************************/
/*  sound.h                                                               */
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

#ifndef SOUND_H
#define SOUND_H

#include <3ds/allocator/linear.h>
#include <3ds/ndsp/ndsp.h>

#include <3ds/ndsp/channel.h>
#include <3ds/services/dsp.h>

// The footer separates the bounded world allocation from the streamed PCM.
// No DSP service or firmware is required by silent projects.
enum { AUDIO_MAGIC = 0x3141554d,
	RATE = 24000,
	BLOCK = 1024,
	QUEUE = 4 };
typedef struct {
	unsigned start, size, loop, end, fade, repeat;
} Clip;
typedef struct {
	int id;
	unsigned position, ramp, left;
	bool stopping, paused;
} Voice;
static Handle sound_file;
static unsigned sound_base, sound_size;
static Clip clips[1025];
static int cry[MAX_SPECIES], themes[MAX_MAPS][7], match[MAX_TRAINERS][4];
typedef struct {
	uint16_t clip;
	uint8_t command;
} Cue;
static Cue cues[MAX_MAPS][MAX_EVENTS];
static Voice music, effect, call;
static ndspWaveBuf waves[QUEUE];
static int16_t *mix_buffer;
static int sound_map = -1, travel, sound_state, sound_battle, pending_cry;

static int read_audio(void) {
	if (!sound_file) {
		return cursor == end_data;
	}
	if (word() != AUDIO_MAGIC) {
		return 0;
	}
	int count = bounded(1, 1024);
	unsigned pos = 0;
	for (int i = 1; i <= count; i++) {
		Clip *c = &clips[i];
		c->start = sound_base + pos;
		c->size = bounded(1, RATE * 600);
		c->loop = bounded(0, c->size - 1);
		c->end = bounded(c->loop + 1, c->size);
		c->fade = bounded(0, RATE * 10);
		c->repeat = bounded(0, 1);
		if (c->size > (sound_size - pos) / 2) {
			return 0;
		}
		pos += 2 * c->size;
	}
	if (pos != sound_size) {
		return 0;
	}
	int n = bounded(0, 20000);
	for (int i = 0; i < n; i++) {
		int kind = bounded(0, 3);
		int id = bounded(0, (kind == 0 ? num_species : kind == 2 ? num_trainers
																 : num_maps) -
						1);
		if (failures) {
			return 0;
		}
		int sub = word(), index = bounded(0, count);
		if (kind == 0) {
			cry[id] = index;
		} else if (kind == 1 && (unsigned)sub < 7) {
			themes[id][sub] = index;
		} else if (kind == 2 && (unsigned)sub < 4) {
			match[id][sub] = index;
		} else if (kind == 3 && (unsigned)sub / 16 < (unsigned)maps[id].n) {
			cues[id][sub / 16] = (Cue){ index, sub % 16 };
		} else {
			return 0;
		}
	}
	return !failures;
}
static void audio_start(void) {
	if (!sound_file) {
		return;
	}
	sound_state = -1;
	if (ndspInit() < 0) {
		return;
	}
	mix_buffer = linearAlloc(QUEUE * BLOCK * 2);
	if (!mix_buffer) {
		ndspExit();
		return;
	}
	ndspSetOutputMode(NDSP_OUTPUT_STEREO);
	ndspChnReset(0);
	ndspChnSetRate(0, RATE);
	ndspChnSetFormat(0, NDSP_FORMAT_MONO_PCM16);
	float mix[12] = { 0.8f, 0.8f };
	ndspChnSetMix(0, mix);
	for (int i = 0; i < QUEUE; i++) {
		waves[i].data_pcm16 = mix_buffer + i * BLOCK;
		waves[i].nsamples = BLOCK;
	}
	sound_state = 1;
}
static void play_clip(Voice *v, int id, bool fade) {
	*v = (Voice){ .id = id };
	if (id && fade) {
		v->left = v->ramp = clips[id].fade ? clips[id].fade : RATE;
	}
}
static void mix_voice(Voice *v, int32_t *out) {
	if (!v->id || v->paused) {
		return;
	}
	Clip *c = &clips[v->id];
	int16_t samples[BLOCK];
	unsigned done = 0;
	while (done < BLOCK) {
		unsigned end = v == &music ? c->end : c->size;
		unsigned n = end - v->position;
		if (n > BLOCK - done) {
			n = BLOCK - done;
		}
		if (!read_all(sound_file, c->start + v->position * 2, samples, n * 2)) {
			v->id = 0;
			return;
		}
		for (unsigned i = 0; i < n; i++) {
			int value = samples[i];
			if (v->left) {
				unsigned gain = v->stopping ? v->left : v->ramp - v->left;
				value = (int64_t)value * gain / v->ramp;
				if (!--v->left && v->stopping) {
					v->id = 0;
					return;
				}
			}
			out[done++] += value;
		}
		v->position += n;
		if (v->position == end) {
			if (v != &music) {
				v->id = 0;
				return;
			}
			if (!c->repeat) {
				v->id = 0;
				return;
			}
			v->position = c->loop;
		}
	}
}
static void pump_sound(void) {
	static int next;
	if (sound_state != 1) {
		return;
	}
	for (int i = 0; i < QUEUE; i++) {
		ndspWaveBuf *w = waves + next;
		if (w->status != NDSP_WBUF_DONE && w->status != NDSP_WBUF_FREE) {
			break;
		}
		int32_t out[BLOCK] = { 0 };
		mix_voice(&music, out);
		mix_voice(&effect, out);
		mix_voice(&call, out);
		if (!call.id && pending_cry) {
			play_clip(&call, pending_cry, false);
			pending_cry = 0;
		}
		int16_t *dst = mix_buffer + next * BLOCK;
		for (int j = 0; j < BLOCK; j++) {
			dst[j] = out[j] > 32767 ? 32767 : out[j] < -32768 ? -32768
															  : out[j];
		}
		DSP_FlushDataCache(dst, BLOCK * 2);
		ndspChnWaveBufAdd(0, w);
		next = (next + 1) % QUEUE;
	}
}
static void map_music(bool entering) {
	int *set = themes[game.map];
	sound_map = game.map;
	if (entering && set[6] && music.id) {
		return;
	}
	int hour = (osGetTime() / 3600000) % 24;
	int id = set[travel ? travel : (hour >= 6 && hour < 18 ? 1 : 2)];
	if (!id) {
		id = set[0];
	}
	if (!entering || music.id != id || !set[6]) {
		play_clip(&music, id, clips[id].fade > 0);
	}
}
static void event_audio(int j) {
	Cue c = cues[game.map][j];
	switch (c.command) {
		case 1:
		case 3:
			play_clip(&music, c.clip, c.command == 3 || clips[c.clip].fade);
			break;
		case 2:
			music.id = 0;
			break;
		case 4:
			music.paused = false;
			music.stopping = true;
			music.left = music.ramp = clips[music.id].fade ? clips[music.id].fade : RATE;
			break;
		case 5:
		case 9:
			play_clip(&effect, c.clip, false);
			break;
		case 6:
			music.paused = true;
			break;
		case 7:
			music.paused = false;
			break;
		case 8:
			map_music(false);
			break;
		case 10:
			play_clip(&call, c.clip, false);
			break;
		case 11:
		case 12:
		case 13:
			travel = c.command == 13 ? 0 : c.command - 8;
			map_music(false);
			break;
	}
}
static void audio_finish(void) {
	if (sound_state == 1) {
		ndspChnWaveBufClear(0);
		ndspExit();
		linearFree(mix_buffer);
	}
	if (sound_file) {
		FSFILE_Close(sound_file);
	}
}

#endif // SOUND_H
