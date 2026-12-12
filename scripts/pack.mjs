import {readFileSync as read, mkdirSync, writeFileSync} from "node:fs";
const load = p => read(p,"utf8");
const bundle = load("_build/js/release/build/bridge/bridge.js");
const example = load("examples/stations.json");
const legal = ["LICENSE","third_party/core.LICENSE","third_party/core.NOTICE"]
  .map(p=>p+"\n\n"+load(p)).join("\n\n").replaceAll("&","&amp;").replaceAll("<","&lt;");
const engine = bundle.replace(/export\s*\{\s*(\w+)\s+as\s+run_json\s*,?\s*\}\s*;?\s*$/, "return $1;");
if(engine===bundle || /<\/script/i.test(engine+example)) throw Error("Check compiler output before embedding");
const page = load("web/index.html")
  .replace("/*ENGINE*/",()=>engine)
  .replace("/*EXAMPLE*/",()=>example)
  .replace("<!--LICENSES-->",()=>legal);
mkdirSync("dist",{recursive:true});
writeFileSync("dist/FoldFence.html",page);
console.log("Offline demo: dist/FoldFence.html");
