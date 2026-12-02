# Iridis Alpha on the BBC Master: feasibility report

2 December 2026. Copy of the shared report; the editable original is a Claude Doc in the project.

## Verdict: go

A recognisable, playable port on the Master 128 looks achievable. My estimate is 25 frames per second with the full
enemy count, against the C64's 50. The make-or-break question was the planet surfaces, and the split-screen hardware
scrolling test settles it: both planets scroll in opposite directions at 50fps for about 1ms of CPU per frame.

Software sprites are now the limit. The generic routine costs 2.75ms per sprite, and the game needs about 16. Faster
sprite code should roughly halve that, but step 3 has to prove it.

The weakest part will be sound. The BBC's sound chip has no envelopes or filters, so the SID effects and title music
have to be redone by ear.

## How the C64 game uses its hardware

The game runs 50 updates per second inside a raster interrupt that fires 15 times per frame
(`MainGameInterruptHandler` in `c64/src/iridisalpha.asm`).

- The planets are only 4 character rows tall each. The upper planet is rows 7-10 and the lower one is rows 12-15, a
  mirror image drawn from the same texture.
- Each planet scrolls by the VIC fine-scroll register, changed mid-screen because the two planets move in opposite
  directions.
- 8 hardware sprites are reused for each planet: Gilby plus 6 attack ships per planet, so about 14 ships and 2
  Gilbies on screen.
- Sprite 7 is reused 15 times down the screen to draw the parallax starfield.
- Sound is the SID: 3 voices with envelopes, pulse, sawtooth and noise waveforms, and a filter.

## What we measured

A frame at 50Hz gives the 2MHz 65C02 20ms of CPU time. The BENCH numbers came from BeebEm (Master 128), and jsbeeb
gave identical figures.

| Test | Time per frame | Verdict |
| --- | --- | --- |
| 8 software sprites, 12x21, masked draw + erase | 22.0ms | Too slow as written |
| 16 software sprites | 44.0ms | Too slow as written |
| Software redraw of both planet surfaces | 43.2ms | Not viable |
| Split-screen hardware scroll of both planets | about 1ms (estimate from code size) | Works, stable over 3,000 frames in jsbeeb |

SCROLL reprograms the CRTC chip five times per frame from timer interrupts, so the picture is five strips, each with
its own start address. That's the Master's version of the C64 mid-screen tricks. Each planet band has 2,240 bytes of
spare memory to scroll into. After 280 steps it jumps back and redraws once.

The first version flashed the panel off now and then in BeebEm. The fix (scroll2) runs the timer free from a single
vsync, so it no longer depends on interrupt latency. Details are in `docs/feasibility-notes.md`.

## C64 hardware and the Master equivalent

| C64 feature | Used for | Master 128 approach | Fidelity |
| --- | --- | --- | --- |
| Multicolour characters, 160 pixels wide | Planets, panel, text | MODE 2 is also 160 pixels wide with the same 2:1 pixel shape; each C64 character becomes 2 bytes x 8 lines | Exact |
| Fine scroll, split mid-screen | Planets scrolling in opposite directions | CRTC split screen (proven); 2-pixel steps instead of 1 | Close |
| Raster interrupts | Splits, starfield, per-frame update | User VIA timer interrupts locked to the frame | Exact |
| 8 hardware sprites, reused | Gilby, ships, bullets | Software sprites, double-buffered in shadow RAM | Close, frame rate cost |
| Sprite 7 reused 15 times | Parallax starfield | Plot and erase single pixels | Exact |
| 16 colours, changed per planet | Planet colour schemes, flashing | 8 steady colours; mid-screen palette changes possible | Approximate: orange, brown, pink and greys have no match |
| Sprite-to-background collision | Hitting landscape, warp gates | Software check against the planet texture | Exact |
| SID sound chip | Effects and title music | SN76489 with software envelopes | Weakest: redone by ear |
| Joystick | Movement, fire | Keyboard, plus the Master's analogue port | Fine |

## Memory plan

It fits, but code space is tight. The C64 main program is about 51KB once decompressed, and much of that is graphics
and level data.

| Area | Size | Use |
| --- | --- | --- |
| Main RAM &3000-&7FFF | 20KB | Screen buffer 1 |
| Shadow RAM &3000-&7FFF | 20KB | Screen buffer 2 (double-buffering) |
| Main RAM &0E00-&2FFF | about 8.5KB | Game code |
| ANDY &8000-&8FFF | 4KB | Game code |
| HAZEL &C000-&DFFF | 8KB | Game code, if disc access stops during play |
| Sideways RAM banks 4-7 | 64KB | Character set, sprites, level data, sound, bonus phase |

Showing 25 character rows like the C64 uses 16,000 bytes per buffer, which leaves the scroll slack the split screen
needs.

## Risks and what step 3 must prove

| Risk | Why it matters | Step 3 check |
| --- | --- | --- |
| Sprite speed | 16 sprites at 2.75ms each is 44ms, more than two frames | Faster sprite code below 1.5ms each, so 16 sprites plus game logic fit in 40ms (25fps) |
| Split screen on real hardware | Emulators can differ on CRTC tricks | SCROLL in BeebEm, and on a real Master if available |
| Split screen plus double-buffering | Each buffer needs its own scrolling copy of both planets | Run both together in the slice |
| Sprites over the planets | Erasing must restore the planet underneath | Save the background under each sprite, or redraw from the texture |
| Scroll smoothness | The CRTC moves 2 pixels at a time; the C64 can move 1 | See how Gilby's slowest speed looks; keep spare shifted copies if it judders |

Step 3 is the vertical slice: one real planet surface from the C64 data, scrolling under keyboard control, with Gilby
and a few ships drawn by the faster sprite code, double-buffered.
