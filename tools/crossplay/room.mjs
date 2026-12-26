import { DurableObject } from 'cloudflare:workers';

const respond = (status, text) => new Response(text, { status });
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/health') return respond(200, 'Vanilla Deluxe rooms v1');
    if (url.pathname !== '/v1' || request.headers.get('Upgrade')?.toLowerCase() !== 'websocket')
      return respond(404, 'Use a Crossplay build');
    const code = request.headers.get('X-Vanilla-Room') || '';
    if (!/^[A-HJ-NP-Z2-9]{10}$/.test(code) || request.headers.has('Origin'))
      return respond(400, 'Invalid invitation');
    return env.ROOM.get(env.ROOM.idFromName(code)).fetch(request);
  }
};

function tell(socket, msg) {
  if (socket.readyState === WebSocket.OPEN) socket.send(JSON.stringify(msg));
}
function deny(socket, reason) {
  socket.accept();
  tell(socket, { error: reason });
  socket.close(1000, reason);
}
export class Room extends DurableObject {
  get players() {
    return this.ctx.getWebSockets().filter(s => s.readyState === WebSocket.OPEN);
  }
  async fetch(request) {
    const [client, socket] = Object.values(new WebSocketPair());
    const reply = new Response(null, { status: 101, webSocket: client });
    const q = new URL(request.url).searchParams;
    const peers = this.players;
    const host = q.get('host') === '1';
    let config;
    if (host && !peers.length) {
      const mode = Number(q.get('mode'));
      if (![0,1,3,4,5,6].includes(mode)) {
        deny(socket, 'Unsupported mode');
        return reply;
      }
      config = {mode, count: Math.max(2,mode-2), wide:q.get('wide')==='1', powers:q.get('powers')==='1'};
    } else if (!host && peers.length) {
      config = peers[0].deserializeAttachment().config;
    } else {
      deny(socket, host ? 'Choose another code' : 'Room not found');
      return reply;
    }
    if (peers.length >= config.count || peers.some(s => s.deserializeAttachment().started)) {
      deny(socket, 'Room is full');
      return reply;
    }
    const seat = peers.length;
    this.ctx.acceptWebSocket(socket);
    socket.serializeAttachment({seat, config, started:false, paused:false, frame:0, since:Date.now(), requests:0});
    const players = [...peers,socket];
    const started = players.length === config.count;
    for (const s of players) {
      const state = s.deserializeAttachment();
      state.started = started;
      s.serializeAttachment(state);
      tell(s, {...config, seat:state.seat, joined:players.length, started});
    }
    if (host || started) await this.ctx.storage.setAlarm(Date.now() + (started ? 14400000 : 600000));
    return reply;
  }
  webSocketMessage(socket, data) {
    const state = socket.deserializeAttachment();
    const players = this.players;
    if (!state.started || players.length !== state.config.count) return this.finish('Room closed');
    const now=Date.now();
    if (now - state.since >= 1000) {state.since=now; state.requests=0;}
    if (++state.requests > 150) return this.finish('Too many packets');
    if (typeof data === 'string') {
      if (!['pause','resume'].includes(data)) return this.finish('Unsupported command');
      state.paused = data==='pause';
      socket.serializeAttachment(state);
      const paused = players.filter(s=>s.deserializeAttachment().paused).map(s=>s.deserializeAttachment().seat);
      for (const s of players) tell(s,{paused});
      return;
    }
    // Only numbered control frames and a periodic 32-bit state check can pass.
    if (data.byteLength !== 14) return this.finish('Invalid input');
    const view = new DataView(data);
    const frame = view.getUint32(0, true);
    const x = view.getInt16(6,true), y = view.getInt16(8,true);
    if (state.frame !== frame || view.getUint16(4,true)>0x7fff ||
        !((x===-1 && y===-1) || (x>=0 && x<256 && y>=0 && y<192)) ||
        (frame%120 && view.getUint32(10,true))) return this.finish('Invalid frame');
    if (players.some(s=>s.deserializeAttachment().frame + 60 < frame)) return this.finish('Connection too slow');
    state.frame++;
    socket.serializeAttachment(state);
    const msg = new Uint8Array(15);
    msg[0]=state.seat;
    msg.set(new Uint8Array(data),1);
    for (const s of players) if (s !== socket) s.send(msg);
  }
  finish(message) {
    for (const s of this.players) {
      try { tell(s,{error:message}); s.close(1000,message); } catch {}
    }
    return this.ctx.storage.deleteAlarm();
  }
  webSocketClose(ws, code, reason) {
    if(ws.readyState !== WebSocket.CLOSED) ws.close(1000,'Left');
    return this.finish('A player left');
  }
  webSocketError() {return this.finish('Connection lost');}
  alarm() {return this.finish('Room expired');}
}
