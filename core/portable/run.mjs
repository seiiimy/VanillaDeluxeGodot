import assert from 'node:assert/strict'
import fs from 'node:fs'
import {createHash} from 'node:crypto'
import {build,e,step,bytes,ints,cstr,fibers,failure} from './runner.mjs'
let frame
const world = Number(process.argv[4] ?? 1)
const level = Number(process.argv[5] ?? 0)
const area = Number(process.argv[6] ?? 0)
const map = fs.readFileSync(new URL('game.map',build),'utf8')
function address(symbol) {
    const hit = map.split('\n').find(line => line.trim().endsWith(' '+symbol))
    assert(hit,'Missing symbol '+symbol)
    return parseInt(hit.trim().split(' ')[0],16)
}
const groupAddress = address("gCurrentGroup")
const courseAddress = address("gCurrentSubgroup")
if(world!==1 || level || area) ints(e.hw_level_override,5).set([world-1,level,area,-1,-1])
const audio = e.malloc(4096*4)
const total = Number(process.argv[3] || 180)
let samples = 0
for(frame=1;frame<=total;frame++){
    if (process.env.SWEEP) ints(e.hw_no_draw)[0] = frame < 555 ? 1 : 0
    const turn = e.state_turn()
    const pad = (turn>=130 && turn<=140 || turn>=200 && turn<=211 || turn>=365 && turn<=385 || turn>=700 && turn<=727 ? 1 : 0) | (turn>=300 && turn<=875 ? 16 : 0)
    await step(pad,-1,-1).catch(failure)
    const n=e.snd_ready()
    assert(n<=4096)
    e.snd_mix(audio,n)
    samples+=n
    if(frame%60===0 || frame===total) {
        const heap = e.state_check_heaps()
        if(heap) throw new Error(cstr(heap))

        const rgb = bytes(e.hw_screen,256*384*4)
        console.log(frame, samples, [bytes(groupAddress,1)[0],bytes(courseAddress,1)[0]].join(","), createHash('sha256').update(rgb).digest('hex').slice(0,16), cstr(e.hw_state_json()))
    }
}
e.hw_shutdown()
assert.equal(fibers.size,1)
