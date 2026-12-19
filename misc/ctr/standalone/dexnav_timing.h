/**************************************************************************/
/*  dexnav_timing.h                                                       */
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

#ifndef DEXNAV_TIMING_H
#define DEXNAV_TIMING_H

// Standalone field updates are at 30 Hz. Keep walking counters independent
// of the effect clock. A successful contact restores the whole charge.
struct SearchCadence {
	static constexpr int charge = 50;
	int walked, idle;

	bool step(bool tracking) {
		if (walked < charge) {
			++walked;
		}
		if (tracking || ++idle < 20) {
			return false;
		}
		idle = 0;
		return true;
	}
	bool ready() const { return walked >= charge; }
	bool request() {
		if (!ready()) {
			return false;
		}
		walked = 0;
		return true;
	}
};
static SearchCadence cadence{ SearchCadence::charge, 0 };

// Measured behavior grouped by national number, with the generic profile
// for a custom or unlisted species. Only elapsed times and route cadence
// are needed here. No effect files or retail animation commands are used.
struct SignalProfile {
	unsigned short normal, bonus;
	unsigned char entry, last, stops, ripple_every;
};
static constexpr SignalProfile signal_profile(int number) {
	switch (number) {
		case 14:
		case 39:
		case 40:
		case 111:
		case 112:
		case 127:
		case 174:
		case 177:
		case 178:
		case 203:
		case 214:
		case 231:
		case 232:
		case 266:
		case 268:
		case 270:
		case 285:
		case 287:
		case 289:
		case 293:
		case 316:
		case 317:
		case 352:
		case 353:
		case 403:
		case 404:
		case 421:
		case 540:
		case 541:
		case 542:
		case 546:
		case 548:
		case 557:
		case 585:
		case 586:
		case 596:
			return { 576, 384, 6, 16, 3, 0 };
		case 17:
		case 106:
		case 107:
		case 190:
		case 236:
		case 237:
		case 311:
		case 424:
		case 443:
		case 570:
			return { 288, 160, 6, 16, 2, 0 };
		case 19:
		case 20:
			return { 480, 288, 6, 16, 4, 1 };
		case 25:
		case 36:
		case 43:
		case 44:
		case 45:
		case 46:
		case 47:
		case 53:
		case 64:
		case 65:
		case 77:
		case 78:
		case 88:
		case 89:
		case 114:
		case 120:
		case 170:
		case 171:
		case 173:
		case 182:
		case 191:
		case 202:
		case 218:
		case 219:
		case 222:
		case 227:
		case 234:
		case 290:
		case 292:
		case 299:
		case 315:
		case 326:
		case 327:
		case 331:
		case 332:
		case 336:
		case 337:
		case 338:
		case 360:
		case 362:
		case 366:
		case 369:
		case 402:
		case 406:
		case 407:
		case 422:
		case 423:
		case 427:
		case 431:
		case 440:
		case 476:
		case 524:
		case 525:
		case 531:
		case 538:
		case 539:
		case 556:
		case 559:
		case 560:
		case 568:
		case 569:
		case 572:
		case 574:
		case 575:
		case 576:
		case 708:
		case 709:
			return { 576, 384, 6, 16, 2, 0 };
		case 26:
		case 97:
		case 132:
		case 280:
		case 281:
		case 282:
		case 312:
		case 334:
		case 359:
		case 475:
		case 478:
			return { 384, 224, 6, 16, 2, 0 };
		case 27:
		case 28:
		case 225:
		case 532:
			return { 432, 288, 6, 16, 3, 1 };
		case 35:
		case 79:
		case 304:
		case 340:
		case 613:
			return { 576, 384, 6, 16, 2, 2 };
		case 37:
		case 58:
		case 59:
		case 265:
		case 271:
		case 286:
		case 301:
		case 432:
		case 451:
		case 551:
			return { 432, 288, 6, 16, 3, 0 };
		case 38:
		case 405:
		case 464:
			return { 384, 224, 6, 16, 3, 0 };
		case 41:
			return { 288, 288, 6, 16, 4, 2 };
		case 42:
			return { 288, 288, 6, 16, 4, 1 };
		case 49:
		case 267:
		case 269:
			return { 288, 156, 12, 12, 3, 0 };
		case 50:
		case 56:
		case 57:
		case 66:
		case 84:
		case 85:
		case 172:
		case 276:
		case 309:
		case 325:
		case 441:
		case 523:
		case 555:
		case 627:
		case 629:
			return { 480, 288, 6, 16, 2, 0 };
		case 54:
		case 55:
		case 137:
		case 226:
		case 349:
		case 350:
		case 358:
		case 535:
		case 536:
		case 537:
		case 594:
			return { 576, 384, 6, 16, 3, 3 };
		case 63:
		case 98:
		case 99:
		case 116:
		case 117:
		case 370:
		case 508:
		case 558:
		case 626:
		case 692:
		case 693:
			return { 576, 384, 6, 16, 4, 1 };
		case 67:
		case 68:
		case 262:
		case 264:
		case 273:
		case 274:
		case 275:
		case 295:
		case 310:
		case 335:
			return { 432, 288, 6, 16, 2, 0 };
		case 72:
		case 73:
		case 294:
			return { 432, 288, 6, 16, 4, 2 };
		case 74:
		case 75:
		case 76:
		case 82:
		case 86:
		case 95:
		case 101:
		case 109:
		case 110:
		case 183:
		case 184:
		case 200:
		case 201:
		case 224:
		case 283:
		case 298:
		case 305:
		case 306:
		case 320:
		case 321:
		case 328:
		case 342:
		case 356:
		case 363:
		case 364:
		case 429:
		case 456:
		case 457:
		case 462:
		case 517:
		case 592:
		case 593:
		case 682:
		case 683:
		case 690:
			return { 576, 384, 6, 16, 4, 2 };
		case 81:
		case 100:
		case 333:
		case 344:
		case 345:
		case 346:
		case 347:
		case 348:
		case 351:
		case 355:
			return { 576, 384, 6, 16, 4, 0 };
		case 87:
		case 371:
			return { 384, 224, 6, 16, 2, 2 };
		case 118:
		case 119:
			return { 576, 576, 6, 16, 3, 1 };
		case 121:
		case 357:
		case 365:
		case 602:
			return { 384, 224, 6, 16, 4, 2 };
		case 129:
		case 341:
			return { 480, 288, 6, 16, 3, 1 };
		case 130:
		case 223:
		case 519:
		case 520:
		case 530:
			return { 480, 288, 6, 16, 4, 2 };
		case 133:
			return { 288, 144, 6, 16, 2, 0 };
		case 168:
		case 303:
		case 372:
		case 373:
			return { 384, 224, 6, 16, 4, 0 };
		case 169:
			return { 288, 288, 6, 16, 2, 0 };
		case 205:
		case 240:
		case 296:
		case 297:
		case 307:
		case 308:
		case 313:
		case 314:
		case 322:
		case 323:
		case 324:
		case 343:
		case 361:
		case 433:
		case 458:
		case 599:
		case 605:
		case 606:
		case 688:
		case 707:
			return { 576, 384, 6, 16, 3, 1 };
		case 230:
			return { 224, 224, 6, 16, 4, 0 };
		case 239:
		case 272:
		case 288:
		case 300:
		case 318:
		case 595:
			return { 480, 288, 6, 16, 3, 0 };
		case 261:
			return { 432, 288, 16, 16, 2, 0 };
		case 263:
			return { 576, 384, 16, 16, 2, 0 };
		case 277:
			return { 360, 216, 12, 12, 2, 0 };
		case 278:
		case 279:
			return { 324, 216, 12, 12, 3, 0 };
		case 284:
		case 329:
			return { 432, 288, 12, 12, 4, 2 };
		case 291:
			return { 216, 120, 12, 12, 2, 0 };
		case 302:
			return { 384, 224, 6, 16, 3, 1 };
		case 319:
			return { 580, 348, 6, 20, 4, 2 };
		case 330:
			return { 288, 156, 12, 12, 4, 2 };
		case 339:
			return { 432, 288, 6, 16, 2, 2 };
		case 354:
		case 477:
			return { 384, 208, 6, 16, 4, 2 };
		case 367:
		case 368:
		case 704:
		case 705:
		case 706:
			return { 384, 224, 6, 16, 4, 1 };
		case 374:
		case 375:
			return { 384, 192, 6, 16, 4, 2 };
		case 376:
			return { 192, 192, 6, 16, 4, 2 };
		case 436:
			return { 384, 176, 6, 16, 3, 1 };
		case 437:
			return { 384, 384, 6, 16, 3, 1 };
		case 506:
		case 507:
			return { 432, 288, 6, 16, 4, 1 };
		case 521:
			return { 288, 144, 6, 16, 4, 2 };
		case 563:
			return { 384, 208, 6, 16, 3, 1 };
		case 610:
			return { 288, 160, 6, 16, 3, 1 };
		case 621:
			return { 480, 288, 6, 16, 2, 2 };
		case 633:
			return { 288, 160, 6, 16, 2, 2 };
		case 636:
			return { 288, 156, 12, 12, 3, 3 };
		default:
			return { 384, 192, 6, 16, 4, 0 };
	}
}

struct SignalTimer {
	enum Phase { Stationary,
		Emerge,
		Wait,
		Ripple,
		Depart,
		Submerged };
	enum Event { None,
		Move,
		End };
	Phase phase;
	int remaining, duration, dwell, exit_ticks, surface_exit, cycles, stops, index, appearances, ripple_every;
	bool visible() const { return phase != Submerged; }
	int meter() const {
		if (phase == Stationary) {
			return (40 * remaining + duration - 1) / duration;
		}
		return (40 * (cycles * stops - index) + duration - 1) / duration;
	}
	void start(int number, int chain, bool bonus, bool mobile, bool water) {
		const auto profile = signal_profile(number);
		const int rank = chain < 4 ? chain : 4;
		*this = {};
		if (!mobile) {
			// Opening animation precedes the first request. The last
			// request of the final cycle itself triggers disappearance.
			const int ticks = bonus ? profile.bonus : profile.normal;
			duration = remaining = profile.entry + (7 - rank) * ticks - profile.last;
			return;
		}
		phase = Emerge;
		remaining = 16;
		dwell = rank == 4 ? 21 : 91 - 10 * rank;
		// The terrain and the departing creature play concurrently.
		// A ripple has only the terrain animation.
		surface_exit = water ? 16 : 12;
		exit_ticks = profile.entry == 16 ? 16 : surface_exit;
		cycles = 6 - rank;
		stops = profile.stops;
		ripple_every = profile.ripple_every;
		duration = cycles * stops;
		appearances = 1;
	}
	template <typename Draw>
	Event tick(Draw draw) {
		if (--remaining > 0) {
			return None;
		}
		switch (phase) {
			case Stationary:
				return End;
			case Emerge:
				phase = Wait;
				remaining = dwell;
				break;
			case Ripple:
			case Wait:
				remaining = phase == Ripple ? surface_exit : exit_ticks;
				phase = Depart;
				break;
			case Depart:
				// The retail comparator is strictly greater than the
				// random threshold, so 30..59 becomes 31..60 updates.
				phase = Submerged;
				remaining = 31 + draw(30);
				break;
			case Submerged:
				if (++index == stops) {
					index = 0;
					if (!--cycles) {
						return End;
					}
				}
				if (ripple_every && appearances >= ripple_every) {
					appearances = 0;
					phase = Ripple;
					remaining = dwell;
				} else {
					++appearances;
					phase = Emerge;
					remaining = 16;
				}
				return Move;
		}
		return None;
	}
};

#endif // DEXNAV_TIMING_H
