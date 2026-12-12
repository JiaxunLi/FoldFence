// Process-local timing. Includes the MoonBit JSON reader and writer.
// Excludes input generation and parsing of the resulting report by Node.
import {run_json} from "../_build/js/release/build/bridge/bridge.js";
import assert from "node:assert/strict";
import {performance} from "node:perf_hooks";
for (const n of [1000, 10000, 50000]) {
  const samples = Array.from({length:n}, (_,i)=>({
    id:"s"+i, group:"station-"+(i%17), at:String(i), start:String(i-30-i%7), ready:String(i+1+i%21)
  }));
  const input = JSON.stringify({
    samples, policy:{gap:"2",lookback:"0",purge:"group",isolate:false},
    balance:{first:String(n/2),until:String(n),parts:5}
  });
  const latency=[];
  let out;
  for (let i=0;i<7;i++) {
    const start=performance.now();
    out=run_json(input);
    if(i>=2) latency.push(performance.now()-start);
  }
  const {folds}=JSON.parse(out);
  assert.equal(folds.length,5);
  for(const f of folds) {
    assert(f.usable);
    assert.equal(f.train.length+f.test_ids.length+f.excluded.length+f.future.length,n);
    assert.equal(f.test_ids.length,n/10);
  }
  latency.sort((a,b)=>a-b);
  console.log(n,"rows, 5 folds: median",latency[2].toFixed(1),"ms, range",
    latency[0].toFixed(1),"-",latency[4].toFixed(1),"ms");
}
