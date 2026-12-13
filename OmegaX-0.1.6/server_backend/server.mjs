// WSS é terminado pelo serviço de hospedagem; esta aplicação recebe HTTP/WebSocket internamente.
import http from 'node:http';
import {readFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {WebSocketServer, WebSocket} from 'ws';
import {GameService,createWorld,VERSION,MAX_PLAYERS} from './game.mjs';
import {createOutbound015} from './outbound015.mjs';

const data=JSON.parse(await readFile(new URL('./world.json',import.meta.url),'utf8'));
const service=new GameService({weapons:data.weapons,world:createWorld(data)});
const now=()=>performance.now()/1000;
const port=Number(process.env.PORT||8080);
const clients=new Map();
const server=http.createServer((req,res)=>{
  res.setHeader('Cache-Control','no-store');
  res.setHeader('X-Content-Type-Options','nosniff');
  if(req.url==='/health'||req.url==='/'){
    res.writeHead(200,{'Content-Type':'application/json; charset=utf-8'});
    res.end(JSON.stringify({service:'Omega X',version:VERSION,protocol:'websocket-json',max_players:MAX_PLAYERS,features_009:true,features_011:true,features_012:true,game_modes:['explore','zombies','pvp','battle_royale'],online:true}));
  } else {res.writeHead(404);res.end();}
});
const wss=new WebSocketServer({noServer:true,maxPayload:4096,perMessageDeflate:false});
server.on('upgrade',(req,socket,head)=>{
  if(req.url!=='/play'){socket.end('HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n');return;}
  if(clients.size>=768){socket.end('HTTP/1.1 503 Service Unavailable\r\nConnection: close\r\n\r\n');return;}
  wss.handleUpgrade(req,socket,head,ws=>wss.emit('connection',ws,req));
});
wss.on('connection',ws=>{
  let id;const outbound=createOutbound015(ws);
  try {
    id=service.connect(message=>outbound.send(message),now());
  } catch(error){ws.close(1013,'Serviço cheio.');return;}
  clients.set(id,ws);ws.isAlive=true;
  ws.on('pong',()=>{ws.isAlive=true;});
  ws.on('message',(bytes,isBinary)=>{
    if(isBinary){ws.close(1003,'Use JSON.');return;}
    let message;
    try {message=JSON.parse(bytes.toString('utf8'));} catch {ws.close(1007,'JSON inválido.');return;}
    try {service.receive(id,message,now());} catch(error) {
      // Nenhuma posição/token/conteúdo de mensagem é registrado.
      console.error('Falha ao processar uma ação:',error.name);
      ws.close(1011,'Erro interno. Tente novamente.');
    }
    if(!service.peers.has(id))ws.close(1000,'Sala encerrada.');
  });
  const cleanup=()=>{outbound.dispose();service.disconnect(id);clients.delete(id);};
  ws.on('close',cleanup);ws.on('error',cleanup);
});
const tick=setInterval(()=>{
  service.tick(now());
  for(const [id,ws] of clients)if(!service.peers.has(id))ws.close(1000,'Sessão encerrada.');
},100);
const heartbeat=setInterval(()=>{
  for(const ws of clients.values()){
    if(!ws.isAlive){ws.terminate();continue;}
    ws.isAlive=false;ws.ping();
  }
},10000);
server.listen(port,'0.0.0.0',()=>console.log(`Omega X ${VERSION}: serviço WebSocket pronto.`));
function shutdown(){
  clearInterval(tick);clearInterval(heartbeat);
  for(const ws of clients.values())ws.close(1001,'Servidor reiniciando.');
  server.close(()=>process.exit(0));
  setTimeout(()=>process.exit(0),5000).unref();
}
process.on('SIGTERM',shutdown);process.on('SIGINT',shutdown);
