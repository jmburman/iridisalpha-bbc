// Frame-time profiler for the BBC build, run headless in jsbeeb.
//
// Usage (from a jsbeeb checkout, so its imports resolve):
//   cd /tmp/jsbeeb && node /path/to/tools/profile.mjs /path/to/build [frames] [shot.png]
//
// Boots build/iridis.ssd on a Master, waits for the game's main loop, then
// plays a scripted run of key presses (fly right fast, dive over the
// planet, turn, land, ...). It times every phase of main_loop from the
// addresses after each JSR in build/listing.txt, and prints the worst and
// average time of each phase and of the whole frame's work (main_loop up
// to the vsync wait). Interrupts that land inside a phase count against it.
//
// Testing hooks (env):
//   POKE="frame:label[+n]=value;..."  write a byte at that frame (through
//                                    the current memory map: bank 4 is
//                                    normally paged in between frames)
//   PEEK="label[+n],..."             print those bytes at the end

import { readFileSync, writeFileSync } from "fs";
import path from "path";
const JS = process.env.JSBEEB || "/tmp/jsbeeb";
const { MachineSession } = await import(path.join(JS, "src/machine-session.js"));

const buildDir = process.argv[2];
const FRAMES = parseInt(process.argv[3] || "1500", 10);
const shot = process.argv[4];

// The last main_loop in the listing is the game's
const lst = readFileSync(path.join(buildDir, "listing.txt"), "utf8").split("\n");
let start = -1;
lst.forEach((l, i) => { if (l.trim() === ".main_loop") start = i; });
const loop = [];
for (let i = start + 1; i < lst.length; i++) {
    const m = lst[i].match(/^\s+([0-9A-F]{4})\s+((?:[0-9A-F]{2} ){1,3})\s+(\S+)\s*(.*)$/);
    if (!m) continue;
    loop.push({ addr: parseInt(m[1], 16), len: m[2].trim().split(" ").length, op: m[3], arg: m[4] });
    if (m[3] === "JMP") break;
}
// Label names for JSR targets
const labels = {};
let pending = null;
for (const l of lst) {
    const lm = l.match(/^\.(\w+)/);
    if (lm) { pending = lm[1]; continue; }
    const am = l.match(/^\s+([0-9A-F]{4})\s/);
    if (am && pending) { labels[parseInt(am[1], 16)] = pending; pending = null; }
}
const checkpoints = []; // address at which a phase ends -> phase name
for (const ins of loop) {
    if (ins.op === "JSR") {
        const t = parseInt(ins.arg.replace("&", ""), 16);
        checkpoints.push({ start: ins.addr, end: ins.addr + 3, name: labels[t] || ins.arg });
    }
}
const loopAddr = loop[0].addr;
const vsyncAddr = loop.find((i) => i.op === "JSR" && i.arg === "&FFF4").addr;

const s = new MachineSession("Master");
await s.initialise();
await s.bootDisc("file:" + path.resolve(buildDir, "iridis.ssd"));
const cpu = s._machine.processor;
// SNDLOG=1: print each frame's sound chip writes (after the game starts)
const sndLog = [];
if (process.env.SNDLOG) {
    const chip = s._soundChip;
    const orig = chip.poke.bind(chip);
    chip.poke = (v) => { sndLog.push(v); return orig(v); };
}
const now = () => cpu.cycleSeconds * 2000000 + cpu.currentCycles;

let inGame = false;
const stats = {};
for (const c of checkpoints) stats[c.name] = { max: 0, sum: 0, n: 0 };
const work = { max: 0, sum: 0, n: 0, over: 0 };
let loopT = null, phaseT = null, phaseName = null;
// Optional: count calls to named routines inside the worst run of a phase
const countNames = (process.env.COUNT || "").split(",").filter(Boolean);
const countAddrs = new Map(Object.entries(labels).filter(([a, n]) => countNames.includes(n)).map(([a, n]) => [+a, n]));
let counts = {}, worstCounts = {};
let framePhases = {}, worstFrame = {};
const allWork = [];
const byStart = new Map(checkpoints.map((c) => [c.start, c]));
const byEnd = new Map(checkpoints.map((c) => [c.end, c]));
cpu.debugInstruction.add((addr) => {
    if (addr === loopAddr) {
        inGame = true;
        loopT = now();
    }
    if (!inGame) return false;
    const e = byEnd.get(addr);
    if (e && phaseName === e.name && phaseT !== null) {
        const d = (now() - phaseT) / 2000;
        const st = stats[e.name];
        if (e.name !== "FFF4" && e.start !== vsyncAddr) {
            framePhases[e.name] = d;
            if (d > st.max) { st.max = d; worstCounts[e.name] = counts; }
            st.sum += d; st.n++;
        }
        phaseT = null;
    }
    const c = byStart.get(addr);
    if (c) { phaseT = now(); phaseName = c.name; counts = {}; }
    const cn = countAddrs.get(addr);
    if (cn) counts[cn] = (counts[cn] || 0) + 1;
    if (addr === vsyncAddr && loopT !== null) {
        const d = (now() - loopT) / 2000;
        if (d > work.max) worstFrame = { ...framePhases };
        framePhases = {};
        work.max = Math.max(work.max, d); work.sum += d; work.n++;
        if (d > 19.9) work.over++;
        allWork.push(d);
        loopT = null;
    }
    return false;
});

// Wait for the game to start (boot loads everything from disc)
let bootFrames = 0;
// (pressing RETURN now and then, to start a game from the title screen)
for (; bootFrames < 4000 && !inGame; bootFrames += 10) {
    if (bootFrames % 100 === 50) s.keyDown("Enter");
    if (bootFrames % 100 === 70) s.keyUp("Enter");
    await s.runFrames(10);
}
s.keyUp("Enter");
if (!inGame) { console.log("game never reached main_loop"); process.exit(1); }
console.log(`boot: about ${(bootFrames / 50).toFixed(1)}s`);

// Scripted play: [frame, keys held]
const script = [
    [0, ["KeyX", "Enter"]],              // accelerate right, firing
    [200, ["KeyX", "Slash", "Enter"]],   // dive while flying fast
    [330, ["KeyX", "Enter"]],
    [400, ["KeyZ", "Enter"]],            // turn and go left fast
    [650, ["KeyZ", "Comma"]],            // climb
    [760, []],                           // coast to a stop
    [900, ["Slash"]],                    // down to the surface
    [1000, ["Enter"]],                   // land if over land
    [1100, ["KeyX"]],                    // walk
    [1250, ["Comma"]],                   // hop / take off
    [1300, ["KeyX", "Comma"]],
    [1400, ["KeyZ"]],
];
const addrOf = {};
for (const [a, n] of Object.entries(labels)) addrOf[n] = parseInt(a, 10);
const where = (spec) => {
    const [n, off] = spec.split("+");
    if (!(n in addrOf)) throw new Error("no label " + n);
    return addrOf[n] + parseInt(off || "0", 10);
};
const pokes = (process.env.POKE || "").split(";").filter(Boolean).map((p) => {
    const [f, rest] = p.split(":");
    const [spec, v] = rest.split("=");
    return { f: parseInt(f, 10), addr: where(spec), v: parseInt(v, 16) };
});
let held = [];
for (let f = 0; f < FRAMES; f++) {
    for (const p of pokes) if (p.f === f) cpu.writemem(p.addr, p.v);
    const step = script.filter((x) => x[0] <= f).pop();
    if (step && step[1] !== held) {
        for (const k of held) s.keyUp(k);
        for (const k of step[1]) s.keyDown(k);
        held = step[1];
    }
    await s.runFrames(1);
    if (process.env.SNDLOG && sndLog.length) {
        // the chip's state after this frame's writes, when it changed
        const att = [15, 15, 15, 15], per = [0, 0, 0, 0];
        let latch = 0;
        for (const v of sndLog) {
            if (v & 0x80) latch = v & 0x70;
            const ch = (latch >> 5) & 3;
            if (latch & 0x10) att[ch] = v & 15;
            else if (ch === 3) per[3] = v & 7;
            else if (v & 0x80) per[ch] = (per[ch] & ~15) | (v & 15);
            else per[ch] = (per[ch] & 15) | ((v & 63) << 4);
        }
        sndLog.length = 0;
        const line = [0, 1, 2].map((c) => (att[c] === 15 ? "  -  " : `${per[c]}/${att[c]}`.padStart(7))).join(" ") +
            (att[3] === 15 ? "" : `  noise ${per[3]}/${att[3]}`);
        if (line !== globalThis.lastSnd) console.log(`snd ${String(f).padStart(5)}: ${line}`);
        globalThis.lastSnd = line;
    }
}
for (const k of held) s.keyUp(k);

console.log(`frames timed: ${work.n}, worst work ${work.max.toFixed(2)}ms, average ${(work.sum / work.n).toFixed(2)}ms, frames over 19.9ms: ${work.over}`);
{
    const w = [...allWork].sort((a, b) => b - a);
    console.log(`slowest frames: ${w.slice(0, 12).map((x) => x.toFixed(1)).join(" ")}; 99th percentile ${w[Math.floor(w.length / 100)].toFixed(2)}ms`);
}
for (const c of checkpoints) {
    const st = stats[c.name];
    if (!st.n) continue;
    const wc = worstCounts[c.name] && Object.keys(worstCounts[c.name]).length ? "  " + JSON.stringify(worstCounts[c.name]) : "";
    console.log(`  ${c.name.padEnd(20)} worst ${st.max.toFixed(2).padStart(6)}ms  avg ${(st.sum / st.n).toFixed(2).padStart(6)}ms${wc}`);
}
console.log("worst frame: " + Object.entries(worstFrame).map(([k, v]) => `${k} ${v.toFixed(2)}`).join(", "));
for (const spec of (process.env.PEEK || "").split(",").filter(Boolean))
    console.log(`${spec} = &${cpu.readmem(where(spec)).toString(16).toUpperCase().padStart(2, "0")}`);
if (shot) writeFileSync(shot, await s.screenshot());
process.exit(0);
