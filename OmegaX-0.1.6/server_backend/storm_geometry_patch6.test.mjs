import test from 'node:test';
import assert from 'node:assert/strict';
import {Storm012} from './storm012.mjs';
import {coastContains} from './coastline012.mjs';
test('64 seeds keep all eight target circles nested and every perimeter on the irregular island',()=>{
  const firstCenters=new Set();
  for(let seed=0;seed<64;seed++) {
    const storm=new Storm012(seed,{heightAt:()=>2,safeAt:(x,z)=>coastContains(x,z,10)});
    assert.equal(storm.currentRadius,300);
    for(let phase=0;phase<8;phase++) {
      storm.warn(phase);
      assert.ok(Math.hypot(storm.nextCenter[0]-storm.center[0],storm.nextCenter[1]-storm.center[1])+storm.nextRadius<=storm.currentRadius+.001);
      assert.ok(storm.circleValid(storm.nextCenter,storm.nextRadius));
      for(let i=0;i<720;i++) {
        const angle=Math.PI*2*i/720;
        assert.ok(coastContains(storm.nextCenter[0]+Math.cos(angle)*storm.nextRadius,storm.nextCenter[1]+Math.sin(angle)*storm.nextRadius,8));
      }
      if(!phase)firstCenters.add(storm.nextCenter.join(','));
      storm.center=[...storm.nextCenter];storm.currentRadius=storm.nextRadius;
    }
  }
  assert.ok(firstCenters.size>50,'valid circles still move across seeds');
});
test('endgame disks avoid inland water and steep terrain, not just a valid center',()=>{
  const safe=(x,z)=>coastContains(x,z,10)&&Math.hypot(x-40,z+20)>18&&!(x>75&&z>20);
  const height=(x,z)=>Math.hypot(x+40,z-40)<16?-2:2;
  for(let seed=0;seed<24;seed++) {
    const storm=new Storm012(seed,{heightAt:height,safeAt:safe});
    for(let phase=0;phase<8;phase++) {
      storm.warn(phase);
      assert.ok(storm.valid(storm.nextCenter));
      if(storm.nextRadius<=38)assert.ok(storm.circleValid(storm.nextCenter,storm.nextRadius));
      storm.center=[...storm.nextCenter];storm.currentRadius=storm.nextRadius;
    }
  }
});
test('shared uint32 zone generator matches the Godot fixture for every phase',()=>{
  const expected=[[-10.1375644819,2.2678751719],[28.3326313819,-10.8121846916],[14.5090747908,-5.9596639829],[12.0537901048,-31.6515538185],[26.9728669192,-45.2986958734],[25.9269499138,-40.3450823684],[22.4311537728,-45.6354456823],[21.2217019605,-45.3655263947]];
  const storm=new Storm012(72,{heightAt:()=>2,safeAt:()=>true});
  for(let phase=0;phase<8;phase++) {
    storm.warn(phase);assert.ok(Math.hypot(storm.nextCenter[0]-expected[phase][0],storm.nextCenter[1]-expected[phase][1])<.0001);
    storm.center=[...storm.nextCenter];storm.currentRadius=storm.nextRadius;
  }
});
