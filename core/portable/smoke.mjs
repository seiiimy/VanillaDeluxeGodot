/** Test real compiled platform functions without any host stubs or ROM. */
import { readFileSync } from "node:fs";
import { strict as assert } from "node:assert";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const cwd = fileURLToPath(new URL("../build/portable/wasm32/", import.meta.url));
const ld = process.env.CORE_CLANG ? join(process.env.CORE_CLANG, "wasm-ld") : "wasm-ld";
const symbols = ["MTX_Identity44_", "MTX_Scale43_", "MIi_CpuClear32", "hw_save_get", "hw_save_set", "__heap_base"];
execFileSync(ld, ["--no-entry", "--fatal-warnings", "--initial-memory=16777216",
  ...symbols.map(s => "--export=" + s), "-o", "test.wasm",
  ...["math", "memory", "services"].map(s => "own_platform_sys_" + s + ".cpp.obj.o")], { cwd });
const mod = new WebAssembly.Module(readFileSync(join(cwd, "test.wasm")));
assert.deepEqual(WebAssembly.Module.imports(mod), []);
const c = new WebAssembly.Instance(mod).exports;
const heap = c.__heap_base.value;
const words = new Int32Array(c.memory.buffer, heap, 16);
c.MIi_CpuClear32(5, heap, 64);
assert.ok(words.every(v => v === 5));
c.MTX_Identity44_(heap);
assert.deepEqual([...words], Array.from({ length: 16 }, (_, i) => i % 5 === 0 ? 4096 : 0));
c.MTX_Scale43_(heap, 8192, 4096, -2048);
assert.deepEqual([...words.slice(0, 12)], [8192,0,0,0,4096,0,0,0,-2048,0,0,0]);
const input = new Uint8Array(c.memory.buffer, heap + 64, 8192);
input.set([1, 3, 5, 7]);
assert.equal(c.hw_save_set(heap + 64, 4), 0);
const save = new Uint8Array(c.memory.buffer, c.hw_save_get(heap), 8192);
assert.equal(words[0], 8192);
assert.deepEqual(save.slice(0, 4), input.slice(0, 4));
assert.ok(save.subarray(4).every(v => v === 255));
input.fill(91);
assert.equal(c.hw_save_set(heap + 64, 8192), 0);
assert.equal(c.hw_save_set(heap + 64, 8193), 1);
assert.deepEqual(save, input);
console.log("PASS: freestanding wasm32 matrix operations, memory fill and save boundaries");
