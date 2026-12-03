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

build/sprites.asm build/sprite_defs.asm build/boot.txt: tools/make_sprites.py tools/c64mem.py c64/src/graphics/sprites.asm c64/src/graphics/charset.asm c64/src/graphics/enemy_sprites.asm bbc/src/wavedata_1.asm
	mkdir -p build
	$(PYTHON) -I tools/make_sprites.py build/sprites.asm build/sprite_defs.asm build/boot.txt bbc/src/wavedata_1.asm

build/panel_data.asm: tools/make_panel.py tools/c64mem.py c64/src/graphics/charset.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_panel.py $@

build/titlex_data.asm build/titleg_data.asm: tools/make_titlex.py tools/c64mem.py c64/src/graphics/sprites.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_titlex.py $@

build/boot.txt build/sprites.asm build/sprite_defs.asm: build/loading.bin build/instr.asm
build/instr.asm: tools/make_instructions.py
	mkdir -p build
	$(PYTHON) -I tools/make_instructions.py $@
build/loading.bin: tools/make_loading.py assets/logo_c64.png assets/boxart_clean.png
	$(PYTHON) -I tools/make_loading.py assets/boxart_clean.png build/loading.bin build/loading_pal.txt - 1,3,4

build/title.bin build/title2.bin build/title_data.asm: tools/make_title.py tools/c64mem.py c64/src/graphics/charset.asm c64/src/graphics/sprites.asm c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_title.py build/title.bin build/title_data.asm

build/sound_data.asm: tools/make_sound.py c64/src/iridisalpha.asm
	mkdir -p build
	$(PYTHON) -I tools/make_sound.py c64/src/iridisalpha.asm $@

$(SSD): build/instr.asm bbc/src/*.asm build/planet1.bin build/sprites.asm build/sprite_defs.asm build/boot.txt build/panel_data.asm build/sound_data.asm build/loading.bin build/title.bin build/title2.bin build/title_data.asm build/titlex_data.asm build/titleg_data.asm
	mkdir -p build
	$(BEEBASM) -i bbc/src/disc.asm -do $(SSD) -opt 3 -title IRIDIS -v > build/listing.txt

build/side2.ssd: bbc/src/disc2.asm build/planet2.bin build/planet3.bin build/planet4.bin build/planet5.bin
	$(BEEBASM) -i bbc/src/disc2.asm -do $@ -opt 3 -title IRIDIS2 -v > build/listing2.txt

build/iridis.dsd: $(SSD) build/side2.ssd tools/make_dsd.py
	$(PYTHON) -I tools/make_dsd.py $(SSD) build/side2.ssd $@

clean:
	rm -rf build
