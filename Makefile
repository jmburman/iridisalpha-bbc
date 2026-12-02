# Build the BBC Master version of Iridis Alpha.
# Needs BeebAsm (https://github.com/stardot/beebasm) on PATH, or set BEEBASM=...
BEEBASM ?= beebasm
SSD = build/iridis.ssd

.PHONY: all clean

all: $(SSD)

$(SSD): bbc/src/*.asm bbc/boot.txt
	mkdir -p build
	$(BEEBASM) -i bbc/src/disc.asm -do $(SSD) -opt 3 -title IRIDIS -v > build/listing.txt

clean:
	rm -rf build
