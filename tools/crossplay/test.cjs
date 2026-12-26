const WebSocket = require(process.env.VD_WS || 'ws');
const assert=require('node:assert/strict');
const crypto=require('node:crypto');
const url=process.env.VD_ROOMS || 'wss://vanilla-deluxe-rooms.firescribe-share-worker.workers.dev/v1';
const code = Array.from(crypto.randomBytes(10), b=>'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[b%32]).join('');
function join(host){
  const socket = new WebSocket(url+'?host='+Number(host)+'&mode=6',{headers:{'X-Vanilla-Room':code}});
  const packets=[];
  socket.on('message',(data,binary)=>packets.push(binary ? data : JSON.parse(data.toString())));
  socket.on('error',e=>console.error(e.message));
  const next=async()=>{const until=Date.now()+10000;while(!packets.length){if(Date.now()>until)throw Error("no response");await new Promise(r=>setTimeout(r,10))}return packets.shift()};
  return {socket,next};
}
(async()=>{
 const players=[];
 assert.match((await join(false).next()).error,/not found/);
 for(let seat=0;seat<4;seat++){
   players.push(join(!seat));
   for(const [idx,p] of players.entries()){
     const status=await p.next();
     assert.equal(status.seat,idx);assert.equal(status.joined,seat+1);
     assert.equal(status.started,seat===3);
   }
 }
 assert.match((await join(false).next()).error,/full/);
 for(const p of players){
   for(let i=0;i<12;i++){const b=Buffer.alloc(14);b.writeUInt32LE(i);b.writeUInt16LE(16,4);p.socket.send(b);}
 }
 for(const [i,p] of players.entries()){
   const counts=[0,0,0,0];
   for(let j=0;j<36;j++){const msg=await p.next();assert(Buffer.isBuffer(msg));assert.notEqual(msg[0],i);assert.equal(msg.readUInt32LE(1),counts[msg[0]]++);}
   assert.equal(counts.filter(n=>n===12).length,3);
 }
 players[2].socket.send('pause');
 for(const p of players)assert.deepEqual((await p.next()).paused,[2]);
 players[2].socket.send('resume');
 for(const p of players)assert.deepEqual((await p.next()).paused,[]);
 players[3].socket.send(Buffer.alloc(15));
 for(const p of players)assert.match((await p.next()).error,/Invalid input/);
 console.log("PASS empty room, 4 seats, capacity, 144 deliveries, pause and resume, invalid frame rejection");
})().catch(e=>{console.error(e);process.exit(1)});
