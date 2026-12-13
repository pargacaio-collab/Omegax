// Utilitário de testes: desde a 0.1.6 a partida passa por uma barreira de
// carregamento (match_start -> world_ready de todos -> match_ready). Clientes
// reais confirmam o mapa; testes diretos confirmam por eles aqui.
export function completeLoading(game,id,now){
  const room=game.roomFor(id);
  if(room?.loading)for(const member of [...room.loadPending])game.receive(member,{type:'world_ready',load_token:room.loadToken},now);
  return room;
}
export function startLoaded(game,id,now){
  game.receive(id,{type:'start_match'},now);
  return completeLoading(game,id,now);
}
