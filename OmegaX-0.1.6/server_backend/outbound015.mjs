// Ordered logical messages over bounded WebSocket frames. Snapshot supersession
// applies only before a logical message starts; an in-flight chunk group is atomic.
export const MAX_MESSAGE_BYTES=2*1024*1024;
export const MAX_PACKET_BYTES=48*1024;
export const CHUNK_BYTES=32*1024;
export const CHUNK_THRESHOLD=40*1024;
const MAX_QUEUE_BYTES=8*1024*1024,MAX_QUEUE_MESSAGES=128;
const COALESCED=new Set(['stage_state','snapshot','battle_state','world_state','zombies','pvp_state','clock']);

export function createOutbound015(ws){
 let serial=0,queue=[],current=null,pendingBytes=0,sending=false,stopped=false;
 function stop(code,reason){if(stopped)return;stopped=true;queue=[];current=null;pendingBytes=0;if(ws.readyState===1)ws.close(code,reason);}
 function pump(){
  if(stopped||sending)return;
  if(ws.readyState!==1){stop();return;}
  current??=queue.shift();if(!current)return;
  const packet=current.packets[current.index];sending=true;
  try{ws.send(packet.text,error=>{
   sending=false;if(stopped)return;
   if(error){stop(1011,'Falha de transporte.');return;}
   pendingBytes-=packet.bytes;current.index++;
   if(current.index===current.packets.length)current=null;
   pump();
  });}catch{sending=false;stop(1011,'Falha de transporte.');}
 }
 function send(message){
  if(stopped||ws.readyState!==1)return false;
  let json;try{json=JSON.stringify(message);}catch{stop(1011,'Mensagem inválida.');return false;}
  if(typeof json!=='string'){stop(1011,'Mensagem inválida.');return false;}
  const bytes=Buffer.from(json,'utf8');
  if(bytes.length>MAX_MESSAGE_BYTES){stop(1009,'Mensagem excede 2 MiB.');return false;}
  if(message?.type==='message_chunk'){stop(1008,'Chunk aninhado inválido.');return false;}
  const packets=[];
  if(bytes.length<=CHUNK_THRESHOLD)packets.push({text:json,bytes:bytes.length});
  else{
   const total=Math.ceil(bytes.length/CHUNK_BYTES),id=++serial;
   if(total>64){stop(1009,'Mensagem excede 64 partes.');return false;}
   for(let part=0;part<total;part++){
    const text=JSON.stringify({type:'message_chunk',id,part,total,payload:bytes.subarray(part*CHUNK_BYTES,(part+1)*CHUNK_BYTES).toString('base64')});
    const size=Buffer.byteLength(text);if(size>MAX_PACKET_BYTES){stop(1009,'Parte excede limite.');return false;}
    packets.push({text,bytes:size});
   }
  }
  if(COALESCED.has(message?.type))queue=queue.filter(entry=>{if(entry.type!==message.type)return true;pendingBytes-=entry.bytes;return false;});
  const size=packets.reduce((sum,packet)=>sum+packet.bytes,0);
  if(pendingBytes+size>MAX_QUEUE_BYTES||queue.length+(current?1:0)>=MAX_QUEUE_MESSAGES){stop(1013,'Conexão lenta.');return false;}
  queue.push({type:message?.type,packets,index:0,bytes:size});pendingBytes+=size;pump();return true;
 }
 return {send,dispose(){stop();},get pendingBytes(){return pendingBytes;},get pendingMessages(){return queue.length+(current?1:0);}};
}
