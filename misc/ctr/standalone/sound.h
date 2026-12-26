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

// The footer separates the bounded world allocation from streamed IMA ADPCM.
// No DSP service or firmware is required by silent projects.
enum { AUDIO_MAGIC = 0x3241554d,
	MAX_CLIPS = 2048 + 4096 + 4096 + 1024,
	MAX_SOUND_BYTES = 1024 * 1024 * 1024,
	IMA_BYTES = 512,
	IMA_SAMPLES = 1 + (IMA_BYTES - 4) * 2,
	RATE = 24000,
	BLOCK = 1024,
	QUEUE = 4 };
typedef struct {
	uint64_t start;
	unsigned size, loop, end, fade, repeat;
} Clip;
typedef struct {
	uint64_t offset;
	int16_t samples[IMA_SAMPLES];
} AudioBlock;
typedef struct {
	int id;
	unsigned position, ramp, left;
	bool stopping, paused;
	// Two blocks also cover tiny loops that straddle a block boundary.
	AudioBlock cache[2];
	unsigned next;
} Voice;
static Handle sound_file;
static unsigned sound_base;
static uint64_t sound_size;
static Clip clips[MAX_CLIPS + 1];
static int cry[MAX_SPECIES], themes[MAX_MAPS][7], match[MAX_TRAINERS][4];
typedef struct {
	uint16_t clip, next;
	uint16_t command, event;
} Cue;
// One-based links keep silent maps inexpensive, even in large projects.
static uint16_t cue_head[MAX_MAPS];
static Cue *cues;
static Voice music, effect, fanfare, call;
static ndspWaveBuf waves[QUEUE];
static int16_t *mix_buffer;
// Travel also selects the cycling (3) or Surf (4) music slot.
static bool acro_bike;
static void event_travel(int command);
static int sound_map = -1, travel, sound_state, sound_battle, pending_cry;

static unsigned compressed_size(unsigned samples) {
	unsigned tail = samples % IMA_SAMPLES;
	return samples / IMA_SAMPLES * IMA_BYTES + (tail ? 4 + tail / 2 : 0);
}

static int read_audio(void) {
	if (!sound_file && !sound_size) {
		return cursor == end_data;
	}
	if (word() != AUDIO_MAGIC || (!pcm_sound && sound_size > MAX_SOUND_BYTES)) {
		return 0;
	}
	int count = bounded(1, MAX_CLIPS);
	uint64_t pos = 0;
	for (int i = 0; i < count; i++) {
		int id = bounded(1, MAX_CLIPS);
		int source = bounded(0, MAX_CLIPS);
		Clip *c = &clips[id];
		if (failures || c->size || source == id) {
			return 0;
		}
		c->size = bounded(1, RATE * 600);
		c->loop = bounded(0, c->size - 1);
		c->end = bounded(c->loop + 1, c->size);
		c->fade = bounded(0, RATE * 10);
		c->repeat = bounded(0, 1);
		if (failures) {
			return 0;
		}
		if (source) {
			// A variation may reuse an earlier payload, never a forward reference.
			if (clips[source].size != c->size) {
				return 0;
			}
			c->start = clips[source].start;
		} else {
			unsigned bytes = pcm_sound ? 2 * c->size : compressed_size(c->size);
			if (bytes > sound_size - pos) {
				return 0;
			}
			c->start = sound_base + pos;
			pos += bytes;
		}
	}
	if (pos != sound_size) {
		return 0;
	}
	int n = bounded(0, 20000);
	if (n && !(cues = static_cast<Cue *>(calloc(n + 1, sizeof(Cue))))) {
		return 0;
	}
	for (int i = 0; i < n; i++) {
		int kind = bounded(0, 3);
		int id = bounded(0, (kind == 0 ? num_species : kind == 2 ? num_trainers
																 : num_maps) -
						1);
		if (failures) {
			return 0;
		}
		int sub = word(), index = bounded(0, MAX_CLIPS);
		int command = sub & 15;
		bool keep = kind == 1 && sub == 6;
		bool needs_clip = kind != 3 ? !keep : command == 1 || command == 3 || command == 5 || command == 9 || command == 10;
		if (failures || (index && !clips[index].size) || needs_clip != (index != 0)) {
			return 0;
		}
		if (kind == 0 && sub == 0) {
			cry[id] = index;
		} else if (kind == 1 && (unsigned)sub < 7) {
			themes[id][sub] = keep ? 1 : index;
		} else if (kind == 2 && (unsigned)sub < 4) {
			match[id][sub] = index;
		} else if (kind == 3 && command <= 13 && (unsigned)sub / 16 < (unsigned)maps[id].n) {
			cues[i + 1] = (Cue){ uint16_t(index), cue_head[id], uint16_t(command), uint16_t(sub / 16) };
			cue_head[id] = i + 1;
		} else {
			return 0;
		}
	}
	return !failures;
}
static const MovePresentation *sound_move;
static unsigned move_sample;
static void start_move_sound(const MovePresentation *fx) {
	sound_move = fx;
	move_sample = 0;
}
static void audio_start(void) {
	start_move_sound(nullptr);
	if (!sound_file && !sound_size && !has_move_sound) {
		return;
	}
	sound_state = -1;
	if (ndspInit() < 0) {
		return;
	}
	mix_buffer = static_cast<int16_t *>(linearAlloc(QUEUE * BLOCK * 2));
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
	v->id = id;
	v->position = v->left = v->ramp = 0;
	v->paused = v->stopping = false;
	if (id && fade) {
		v->left = v->ramp = clips[id].fade ? clips[id].fade : RATE;
	}
}
// Each block starts with a signed predictor, step index and reserved byte.
// Decode only the requested block, including on non-aligned loop seeks.
static const int16_t *audio_block(Voice *v, const Clip *c, unsigned first) {
	static const int16_t steps[] = { 7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31,
		34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
		157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658,
		724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499,
		2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630,
		9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767 };
	static const int8_t adjust[] = { -1, -1, -1, -1, 2, 4, 6, 8 };
	uint64_t offset = c->start + (pcm_sound ? first * 2 : first / IMA_SAMPLES * IMA_BYTES);
	for (int i = 0; i < 2; i++) {
		if (v->cache[i].offset == offset + 1) {
			return v->cache[i].samples;
		}
	}
	unsigned n = c->size - first;
	if (n > IMA_SAMPLES) {
		n = IMA_SAMPLES;
	}
	AudioBlock *block = &v->cache[v->next];
	if (pcm_sound) {
		if (!stream_read(offset, block->samples, 2 * n)) {
			return NULL;
		}
		v->next ^= 1;
		block->offset = offset + 1;
		return block->samples;
	}
	uint8_t data[IMA_BYTES];
	bool ok = paged_world ? stream_read(offset, data, 4 + n / 2) : read_all(sound_file, offset, data, 4 + n / 2);
	if (!ok || data[2] > 88 || data[3]) {
		return NULL;
	}
	v->next ^= 1;
	block->offset = offset + 1;
	int value = (int16_t)(data[0] | (data[1] << 8));
	int index = data[2];
	block->samples[0] = value;
	for (unsigned i = 1; i < n; i++) {
		unsigned code = data[4 + (i - 1) / 2];
		code = (i & 1) ? code & 15 : code >> 4;
		int step = steps[index];
		int delta = (step >> 3) + ((code & 4) ? step : 0) + ((code & 2) ? step >> 1 : 0) + ((code & 1) ? step >> 2 : 0);
		value += (code & 8) ? -delta : delta;
		value = value < -32768 ? -32768 : value > 32767 ? 32767
														: value;
		index += adjust[code & 7];
		index = index < 0 ? 0 : index > 88 ? 88
										   : index;
		block->samples[i] = value;
	}
	return block->samples;
}

static void mix_voice(Voice *v, int32_t *out) {
	if (!v->id || v->paused) {
		return;
	}
	Clip *c = &clips[v->id];
	unsigned done = 0;
	while (done < BLOCK) {
		unsigned end = v == &music ? c->end : c->size;
		unsigned n = end - v->position;
		if (n > BLOCK - done) {
			n = BLOCK - done;
		}
		unsigned skip = v->position % IMA_SAMPLES;
		if (n > IMA_SAMPLES - skip) {
			n = IMA_SAMPLES - skip;
		}
		const int16_t *samples = audio_block(v, c, v->position - skip);
		if (!samples) {
			v->id = 0;
			return;
		}
		for (unsigned i = 0; i < n; i++) {
			int value = samples[skip + i];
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
		mix_voice(&fanfare, out);
		mix_voice(&call, out);
		if (sound_move) {
			for (int j = 0; j < BLOCK && move_sample / 2 < sound_move->samples; j++) {
				out[j] += sound_move->audio()[move_sample++ / 2] * 176;
			}
			if (move_sample / 2 >= sound_move->samples) {
				sound_move = nullptr;
			}
		}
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
	unsigned slot = cue_head[game.map];
	while (slot && cues[slot].event != j) {
		slot = cues[slot].next;
	}
	if (!slot) {
		return;
	}
	Cue c = cues[slot];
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
			play_clip(&fanfare, c.clip, false);
			break;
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
			event_travel(c.command);
			break;
	}
}
static void audio_finish(void) {
	close_stream();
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
