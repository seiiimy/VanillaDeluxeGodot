// Run with --experimental-wasm-jspi and the local cartridge and full.keys paths.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {e,step,bytes,ints,cstr,build} from './runner.mjs'
import fs from 'node:fs'
const tape = fs.readFileSync(process.argv[3],'utf8')
const keys=tape.trim().split(/\r?\n/).filter(l=>l && l[0]!=='#').map(l=>l.trim().split(/\s+/))
const buffer=e.malloc(16384)
let current=0,pad=0,x=-1,y=-1
const map=fs.readFileSync(new URL('game.map',build),'utf8').split('\n')
function addr(name){return parseInt(map.find(s=>s.trim().endsWith(' '+name)).trim().split(' ')[0],16)}
const vis=addr('gIsCharacterModelDrawn'), allow=addr('gIsMapHandlersEnabled')

const idle=process.argv.includes('--idle')
const points=new Map([
 [23200,'5c3ac9c3756b3a410f7a659e2337e11e84dc5f1f13a4db53ec5f280d79ca7618'],
 ...idle ? [[24900,'b2eb005d65ca95e708ce54fc14c99c880aa9bb46f98db3414b03b3ffb1a6fe26']] : [
 [23340,'13bb6884302be329e4b50203a98be473717b65581838ae4b722c9f68dab6215e'],
 [24000,'29069498a8beb7405e3d3cf660a204a287ed5a4963558a747fe8fd45152a18bb']]])
const events=[]
let restored=0
for(let i=0;i<(idle?24900:24360);i++){
 if (current<keys.length && i==+keys[current][0]) {
  const row=keys[current++];pad=parseInt(row[1],16);x=+row[3];y=+row[4]
 }
 if(idle && i>=23200){pad=0;x=y=-1}
 ints(e.hw_no_draw)[0]=i>=22198 ? 0:1
 await step(pad,x,y)
 e.snd_mix(buffer,e.snd_ready())
 const n=i+1
 if(n<23200) continue
 const drawn=bytes(vis,1)[0], handlers=bytes(allow,1)[0]
 if(drawn && !restored) restored=n
 if(!points.has(n) && n!==24360) continue
 const {kind,world,level,node,star_total,lives}=JSON.parse(cstr(e.hw_state_json()))
 const record={frame:n,kind,world:world+1,level,node,star_total,lives,drawn,handlers}
 if(points.has(n)){
  const a=Buffer.from(bytes(e.hw_screen,256*384*4))
  const pixels=ints(e.hw_top_is_main)[0] ? a:Buffer.concat([a.subarray(a.length/2),a.subarray(0,a.length/2)])
  record.video=createHash('sha256').update(pixels).digest('hex')
  assert.equal(record.video,points.get(n),'frame '+n)
  assert.deepEqual([world,kind,level,node,star_total,lives,drawn],[0,9,4,13,4,5,+(!idle && n===24000)])
  if(n===24000) assert.equal(handlers,1)
 } else if(!idle) assert.deepEqual([kind,world,level],[3,0,5])
 events.push(record)
}
e.hw_shutdown()
assert.equal(restored,idle?0:23459)
console.log(JSON.stringify({idle,restored,events},null,2))
