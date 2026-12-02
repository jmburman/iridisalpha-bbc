"""Load the data-only parts of the C64 source into a 64K memory image.

Understands just enough 64tass for the data files: `*=$addr`, labels at the
start of a line, and `.BYTE` lists of hex/decimal values. Comments after `;`
are ignored. Returns (memory bytearray, {label: address}).
"""
import re

def _num(tok):
    tok = tok.strip()
    if tok.startswith('$'):
        return int(tok[1:], 16)
    if tok.startswith('%'):
        return int(tok[1:], 2)
    return int(tok)

def load(paths, mem=None, labels=None):
    mem = mem if mem is not None else bytearray(65536)
    labels = labels if labels is not None else {}
    pc = 0
    for path in paths:
        for line in open(path, encoding='latin-1'):
            code = line.split(';', 1)[0].rstrip()
            if not code.strip():
                continue
            m = re.match(r'^\s*\*\s*=\s*(\$[0-9A-Fa-f]+|\d+)', code)
            if m:
                pc = _num(m.group(1))
                continue
            m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*(.*)$', code)
            if m and not code[0].isspace():
                labels[m.group(1)] = pc
                code = ' ' + m.group(2)
            m = re.match(r'^\s*\.BYTE\s+(.*)$', code, re.I)
            if m:
                for tok in m.group(1).split(','):
                    if tok.strip():
                        mem[pc] = _num(tok) & 0xFF
                        pc += 1
    return mem, labels
