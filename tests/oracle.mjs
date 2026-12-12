// Direct O(n^2) comparisons, arbitrary precision and exhaustive enumeration.
// This file shares only the JSON protocol with the implementation under test.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import { run_json } from "../_build/js/release/build/bridge/bridge.js";
const execute = p => JSON.parse(run_json(JSON.stringify(p)));
const example = JSON.parse(readFileSync("examples/stations.json", "utf8"));

function reference(rows, window, p) {
  const cut = BigInt(window.cut), end = BigInt(window.until);
  const test = rows.filter(s => cut <= s.at && s.at < end);
  const train = [], excluded = [], future = [];
  const witness = list => list.sort((a,b) =>
    a.start === b.start ? (a.id < b.id ? -1 : a.id > b.id ? 1 : 0) :
    a.start < b.start ? -1 : 1)[0]?.id;
  for (const s of rows) {
    if (s.at >= end) future.push(s.id);
    if (s.at >= cut) continue;
    const reasons = [];
    if (p.lookback !== "0" && cut - s.at > BigInt(p.lookback)) reasons.push("expired");
    if (s.ready > cut) reasons.push("unavailable");
    else if (s.ready + BigInt(p.gap) > cut) reasons.push("gap");
    const group = p.isolate && witness(test.filter(x => x.group === s.group));
    const overlap = p.purge !== "none" && witness(test.filter(x =>
      (p.purge === "global" || x.group === s.group) &&
      x.start < s.ready && s.start < x.ready));
    if (group) reasons.push("group");
    if (overlap) reasons.push("overlap");
    if (reasons.length) {
      const reason = {id:s.id, reasons};
      if (overlap) reason.overlap_with = overlap;
      if (group) reason.group_with = group;
      excluded.push(reason);
    } else train.push(s.id);
  }
  return {window, train, test_ids:test.map(x=>x.id), future, excluded,
    usable: train.length > 0 && test.length > 0};
}

let seed = 21012026;
function rand(n) {
  seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
  return Math.floor(seed / 4294967296 * n);
}
const wire = o => JSON.parse(JSON.stringify(o, (_,v) =>
  typeof v === "bigint" ? v.toString() : v));
let total = 0;
for (let i=0; i<600; ++i) {
  const origin = [0n, 2n**60n, -(2n**63n)+32n, 2n**63n-80n][i%4];
  const samples = Array.from({length: rand(70)}, (_,j) => {
    const at = origin + BigInt(rand(42)-15);
    return {id:"s"+j, group:["A","B","C","site 4","组5"][rand(5)],
      at, start:at-BigInt(rand(15)), ready:at+1n+BigInt(rand(14))};
  });
  const windows = [0n,5n,11n].map(x => ({cut:origin+x, until:origin+x+BigInt(rand(10)+1)}));
  const policy = {purge:["none","group","global"][i%3], isolate:i%2===1,
    gap:String(i%11===0?40:rand(6)), lookback:String(i%5===0?0:rand(46))};
  const input = wire({samples,windows,policy});
  const actual = execute(input);
  assert.deepEqual(actual, {folds:input.windows.map(w => reference(samples,w,policy))},
    "direct pairwise comparison, plan " + i);
  total += windows.length;
}
console.log(total + " folds matched the pairwise BigInt oracle");

// Enumerate every possible legal cut placement on small weighted timelines.
function optimal(weights, parts) {
  if (parts === 1) return weights.reduce((a,b)=>a+b,0);
  let sum=0, best=Infinity;
  for (let end=1;end<=weights.length-parts+1;end++) {
    sum+=weights[end-1];
    best=Math.min(best,Math.max(sum,optimal(weights.slice(end),parts-1)));
  }
  return best;
}
for(let i=0;i<300;i++) {
  const sizes = Array.from({length:rand(9)+1},()=>rand(7)+1);
  const samples = sizes.flatMap((n,t) => Array.from({length:n},(_,j)=>({
    id:t+"-"+j, group:"r", start:"-1", at:String(t*3), ready:String(t*3+1)
  }))).reverse();
  const parts = rand(sizes.length)+1;
  const x = execute({samples,policy:example.policy,balance:{first:"-5",until:"30",parts}});
  assert.equal(x.folds.length,parts);
  assert.equal(x.folds[0].window.cut,"-5");
  assert.equal(x.folds.at(-1).window.until,"30");
  assert.deepEqual(x.folds.flatMap(f=>f.test_ids).sort(),samples.map(s=>s.id).sort());
  for (const [j,f] of x.folds.entries()) {
    assert.ok(f.test_ids.length);
    if(j>0) assert.equal(f.window.cut,x.folds[j-1].window.until);
  }
  assert.equal(Math.max(...x.folds.map(f=>f.test_ids.length)),optimal(sizes,parts));
}
console.log("300 balanced plans matched exhaustive search");

const bad = [
  {...example, policy:{...example.policy,isloate:true}},
  {...example, samples:[{...example.samples[0],at:"1_0"}]},
  {...example, windows:[{cut:"0xA",until:"15"}]},
  {...example, windows:[]},
  {...example, balance:{first:"0",until:"30",parts:2}},
  {...example, windows:[{cut:"0",until:"1"},{cut:"0",until:"2"}]},
  {...example, samples:[example.samples[0],example.samples[0]]},
  {...example, policy:{...example.policy,gap:"-1"}},
  {...example, policy:{...example.policy,purge:"typo"}},
  {...example, policy:{...example.policy,gap:0}},
  {...example, windows:[{cut:"0",until:"9223372036854775808"}]},
  {...example, samples:[{...example.samples[0],id:" "}]},
  {...example, samples:[{...example.samples[0],ready:"1"}]},
  {...example, windows:undefined,balance:{first:"0",until:"1",parts:4}}
];
for (const obj of bad) assert.ok(execute(obj).error);
assert.ok(JSON.parse(run_json('{"windows":[],"windows":[]}')).error);
console.log((bad.length+1) + " invalid inputs rejected");
function cli(input) {
  return spawnSync(process.execPath, ["cli.mjs","-"],{input,encoding:"utf8"});
}
const ok=cli(JSON.stringify(example));
assert.equal(ok.status,0);
assert.deepEqual(JSON.parse(ok.stdout),execute(example));
assert.equal(cli("{").status,2);
assert.equal(cli(JSON.stringify({...example, samples:[]})).status,3);
console.log("CLI exit codes 0, 2 and 3 verified");
