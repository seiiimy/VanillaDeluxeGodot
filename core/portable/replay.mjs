// Replay a stored local input tape without drawing or writing to the user's saves.
import {e,step,bytes,ints,cstr,fibers} from './runner.mjs'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const tape = fs.readFileSync(process.argv[3],'utf8')
const n = Number(process.env.END_AT) || +tape.match(/steps (\d+)/)[1]
const keys = tape.trim().split(/\r?\n/).filter(l=>l && l[0]!=='#').map(l=>l.trim().split(/\s+/))
const reference = new Map(fs.readFileSync(process.argv[4],'utf8').trim().split(/\r?\n/).map(l=>[+l.split(' ')[0],l.split(' ').map(Number)]))
const buffer = e.malloc(16384)
let current=0, pad=0, x=-1, y=-1, compared=0, mismatches=0, last=0
ints(e.hw_no_draw)[0]=1
const start=Date.now()
for(let i=0;i<n;i++){
    if (current<keys.length && i==+keys[current][0]) {
        const row=keys[current++]
        pad=parseInt(row[1],16); x=+row[3]; y=+row[4]
    }
    try {await step(pad,x,y)} catch(err) {console.error('Replay failure at frame',i);throw err}
    e.snd_mix(buffer,e.snd_ready())
    if (reference.has(i+1) || i===n-1) {
        const info=JSON.parse(cstr(e.hw_state_json()))
        const row=reference.get(i+1)
        if(row) {
            compared++
            const player=info.players[0]
            const actual=[i+1,info.kind,info.turn,info.world,info.level,info.lives,info.coins,info.score,info.time,player?.x||0,player?.y||0]
            if(row.some((v,k)=>v!==actual[k])){
                if(mismatches++<3) console.log('Differences',i+1,row.join(','),actual.join(','))
            }
        }
        if(process.env.TAPE_DEBUG && i>=21000) {
            console.log('T',i+1,info.kind,info.level,info.node,info.time,info.ds_sound,info.ds_buttons,info.players[0]?.x,info.players[0]?.y)
        }
        if(i+1-last>=6000 || i===n-1) {
            const heap=e.state_check_heaps()
            if(heap) throw new Error(cstr(heap))
            console.log(i+1,info.kind,info.world+1,info.node,info.score,info.lives,info.star_total,compared,mismatches,(Date.now()-start)/1000)
            last=i+1
        }
    }
}
const save=Buffer.from(bytes(e.hw_save_get(0),8192))
const expected=fs.readFileSync(process.argv[5])
const match=save.equals(expected)
console.log("FINAL",cstr(e.hw_state_json()),"Save matches:",match)
if(!match) console.log("Bytes different:",save.reduce((n,b,i)=>n+Number(b!==expected[i]),0))
e.hw_shutdown()
assert.equal(fibers.size,1)
assert.equal(mismatches,0)
if (!process.env.END_AT) {
    assert.equal(compared,reference.size)
    assert(match,"Final save does not match reference")
}
