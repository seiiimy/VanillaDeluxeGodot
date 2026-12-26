// Muted integration runner. Usage: node --experimental-wasm-jspi run.mjs path/to/cartridge.nds [frames]
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'

export const build = new URL('../build/portable/' + (process.env.VD_ARM==='1' ? 'arm-codegen/' : 'full104/'),import.meta.url)
const module = new WebAssembly.Module(fs.readFileSync(new URL('game.wasm',build)))
const fibers = new Map([[0, {}]])
let current = 0, seq = 0, frame = 0
const bytes = (p, len) => new Uint8Array(e.memory.buffer, Number(p), len)
const ints = (p, len=1) => new Int32Array(e.memory.buffer, Number(p), len)
const cstr = p => {
    const s = bytes(p, 8192)
    return Buffer.from(s.subarray(0, s.indexOf(0))).toString()
}
function failure(err) {
    console.error('Frame', frame, 'fiber', current, err)
    process.exit(1)
}
const STACK = 1024 * 1024
const host = {
    log(p,fatal) {
        if (fatal) throw new Error(cstr(p))
        if (process.env.VERBOSE) console.error(frame, cstr(p))
    },
    exchange() { throw new Error('Peer exchange requires the native local group') },
    fiber_current: () => current,
    fiber_create(entry,arg) {
        const ptr = e.malloc(STACK)
        assert(ptr)
        fibers.set(++seq, {entry,arg,ptr,sp:ptr+STACK})
        return seq
    },
    fiber_delete(id) {
        assert.notEqual(id,current)
        e.free(fibers.get(id).ptr)
        fibers.delete(id)
    },
    fiber_switch: new WebAssembly.Suspending(id => new Promise(resolve => {
        const from = fibers.get(current), to = fibers.get(id)
        from.resolve = resolve
        from.sp = e.__stack_pointer.value
        current = id
        e.__stack_pointer.value = to.sp
        queueMicrotask(() => {
            if (to.resolve) {
                const resume = to.resolve
                to.resolve = null
                resume()
            } else {
                WebAssembly.promising(e.fiber_entry)(to.entry,to.arg)
                    .then(() => failure('Unexpected fiber exit'),failure)
            }
        })
    }))
}
const e = new WebAssembly.Instance(module, {host, wasi_snapshot_preview1: {poll_oneoff: () => 52}}).exports
const rom = fs.readFileSync(process.argv[2])
assert.equal(createHash('sha1').update(rom).digest('hex'),'a22713711b5cd58dfbafc9688dadea66c59888ce')
const cartridge = e.malloc(rom.length)
assert(cartridge)
bytes(cartridge, rom.length).set(rom)
ints(e.hw_fixed_clock)[0] = 1
assert.equal(e.hw_boot(cartridge,rom.length),0)
assert.equal(e.core_start(0,0,1),0)
bytes(0,0x8040).set(bytes(e.hw_low_memory,0x8040))
const advance = WebAssembly.promising(e.hw_step)
const step = (...args) => { frame++; return advance(...args) }

export {e,step,bytes,ints,cstr,fibers,failure}
