\ Shared assembler macros.

\ One MODE 2 screen byte: left pixel colour l, right pixel colour r.
\ Left pixel uses bits 7,5,3,1; right pixel bits 6,4,2,0.
MACRO PIX l, r
    lb = (l AND 8) * 16 + (l AND 4) * 8 + (l AND 2) * 4 + (l AND 1) * 2
    rb = (r AND 8) * 8 + (r AND 4) * 4 + (r AND 2) * 2 + (r AND 1)
    EQUB lb + rb
ENDMACRO
