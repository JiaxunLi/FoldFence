#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { run_json } from "./_build/js/release/build/bridge/bridge.js";

const args = process.argv.slice(2);
if (args.length !== 1 || args[0] === "--help") {
  console.error("Usage: node cli.mjs PLAN.json   (use - to read stdin)");
  process.exitCode = args[0] === "--help" ? 0 : 2;
} else {
  try {
    const text = readFileSync(args[0] === "-" ? 0 : args[0], "utf8").replace(/^\uFEFF/, "");
    const result = JSON.parse(run_json(text));
    if (result.error) throw Error(result.error);
    process.stdout.write(JSON.stringify(result, null, 2) + "\n");
    if (result.folds.some(f => !f.usable)) process.exitCode = 3;
  } catch (error) {
    console.error(error.message);
    process.exitCode = 2;
  }
}
