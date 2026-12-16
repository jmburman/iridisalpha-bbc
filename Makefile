# Build the BBC Master version of Iridis Alpha.
# Needs BeebAsm (https://github.com/stardot/beebasm) on PATH, or set BEEBASM=...
BEEBASM ?= beebasm
PYTHON ?= python3
SSD = build/iridis.ssd

.PHONY: all clean

all: $(SSD) build/iridis.dsd

build/planet2.bin build/planet3.bin build/planet4.bin build/planet5.bin: tools/make_planet.py tools/c64mem.py c64/src/graphics/planet_surface.asm c64/src/graphics/planet_textures.asm
	mkdir -p build
	for n in 2 3 4 5; do $(PYTHON) -I tools/make_planet.py $$n build/planet$$n.bin; done

build/planet1.bin: tools/make_planet.py tools/c64mem.py c64/src/graphics/planet_surface.asm c64/src/graphics/planet_textures.asm
	mkdir -p build
	$(PYTHON) -I tools/make_planet.py 1 $@

# Every planet has its own sprite set (the enemies its waves use); all
# tables have the same SPRITE_ENTRIES rows so the game code does not change.
SPRITE_ENTRIES = 176
SPRITES2 = $(foreach n,2 3 4 5,build/sprites_$(n).asm build/load_$(n).txt)
SPRITE_SRC = tools/make_sprites.py tools/c64mem.py c64/src/graphics/sprites.asm c64/src/graphics/charset.asm c64/src/graphics/enemy_sprites.asm bbc/src/wavedata_*.asm

build/sprites.asm build/sprite_defs.asm build/boot.txt: $(SPRITE_SRC)
	mkdir -p build
	$(PYTHON) -I tools/make_sprites.py build/sprites.asm build/sprite_defs.asm build/boot.txt bbc/src/wavedata_1.asm --entries $(SPRITE_ENTRIES)

$(SPRITES2): $(SPRITE_SRC) build/sprite_defs.asm
	mkdir -p build
	for n in 2 3 4 5; do $(PYTHON) -I tools/make_sprites.py build/sprites_$$n.asm build/defs_$$n.asm build/load_$$n.txt bbc/src/wavedata_$$n.asm --planet $$n --entries $(SPRITE_ENTRIES) && cmp build/sprite_defs.asm build/defs_$$n.asm || exit 1; done

build/panel_data.asm: tools/make_panel.py tools/c64mem.py c64/src/graphics/charset.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_panel.py $@

build/titleg_data.asm: build/titlex_data.asm
build/titlex_data.asm: tools/make_titlex.py tools/c64mem.py c64/src/graphics/sprites.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_titlex.py $@

build/boot.txt build/sprites.asm build/sprite_defs.asm: build/loading.bin build/instr.asm
build/instr.asm: tools/make_instructions.py
	mkdir -p build
	$(PYTHON) -I tools/make_instructions.py $@
build/loading.bin: tools/make_loading.py assets/logo_c64.png assets/boxart_clean.png
	mkdir -p build
	$(PYTHON) -I tools/make_loading.py assets/boxart_clean.png build/loading.bin build/loading_pal.txt - 1,3,4

build/title.bin build/title2.bin build/title_data.asm: tools/make_title.py tools/c64mem.py c64/src/graphics/charset.asm c64/src/graphics/sprites.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_title.py build/title.bin build/title_data.asm

build/bonus_const.asm: build/bonus_data.asm
build/bonus_data.asm: tools/make_bonus.py tools/make_planet.py tools/c64mem.py c64/src/bonusphase.asm c64/src/graphics/bonusphase_graphics.asm c64/src/graphics/bonusphase_sprites.asm
	mkdir -p build
	$(PYTHON) -I tools/make_bonus.py $@

build/breakout_data.asm: tools/make_breakout.py
	mkdir -p build
	$(PYTHON) -I tools/make_breakout.py $@

build/sound_data2.asm: build/sound_data.asm
build/sound_data.asm: tools/make_sound.py c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_sound.py c64/src/iridisalpha.asm $@ build/sound_data2.asm

$(SSD): build/warp_cmds.asm build/instr.asm bbc/src/*.asm build/planet1.bin build/sprites.asm build/sprite_defs.asm build/boot.txt build/panel_data.asm build/sound_data.asm build/sound_data2.asm build/loading.bin build/title.bin build/title2.bin build/title_data.asm build/titlex_data.asm build/titleg_data.asm build/bonus_data.asm build/breakout_data.asm build/bload_tab.asm
	mkdir -p build
	$(BEEBASM) -i bbc/src/disc.asm -do $(SSD) -opt 3 -title IRIDIS -v > build/listing.txt

# one planet's wave records and sprite routines, each in its own scope
build/side2_2.asm build/side2_3.asm build/side2_4.asm build/side2_5.asm: $(SPRITES2) bbc/src/wavedata_*.asm
	for n in 2 3 4 5; do ( echo 'CLEAR &0000, &FFFF'; echo '{'; echo 'ORG WAVEDATA_ORG'; cat bbc/src/wavedata_$$n.asm; echo "SAVE \"WAVE$$n\", WAVEDATA_ORG, wd_end"; echo '}'; echo 'CLEAR &0000, &FFFF'; echo '{'; cat build/sprites_$$n.asm; echo '}' ) > build/side2_$$n.asm; done

build/bload_tab.asm build/boot_disc.txt: tools/make_bload.py build/boot.txt
	$(PYTHON) -I tools/make_bload.py build/boot.txt build/bload_tab.asm build/boot_disc.txt

build/warp_cmds.asm: tools/make_warp.py build/boot.txt $(SPRITES2)
	$(PYTHON) -I tools/make_warp.py build/boot.txt $(foreach n,2 3 4 5,build/load_$(n).txt) $@

# main-program addresses the side 2 sprite routines call
build/syms.asm: $(SSD) $(SPRITES2) tools/make_syms.py
	$(PYTHON) -I tools/make_syms.py build/listing.txt $@ $(foreach n,2 3 4 5,build/sprites_$(n).asm)

build/side2.ssd: bbc/src/disc2.asm build/syms.asm build/side2_2.asm build/side2_3.asm build/side2_4.asm build/side2_5.asm build/sprite_defs.asm build/planet2.bin build/planet3.bin build/planet4.bin build/planet5.bin
	$(BEEBASM) -i bbc/src/disc2.asm -do $@ -opt 3 -title IRIDIS2 -v > build/listing2.txt

build/iridis.dsd: $(SSD) build/side2.ssd tools/make_dsd.py
	$(PYTHON) -I tools/make_dsd.py $(SSD) build/side2.ssd $@

clean:
	rm -rf build
