#!/usr/bin/env node
// Runs Step 9 of create-ticket in a real Claude session against a stub Linear server, and checks who
// is assigned. It needs a logged-in `claude` CLI and spends tokens, so CI does not run it.
//   node assignee-probe.mjs [--skill <SKILL.md>] [--model <model>] [scenario name ...]
import { spawn } from "node:child_process";
import { appendFileSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";

const user = (id, name, displayName, email) => ({ id, name, displayName, email });
const uuid = (n) => `00000000-0000-4000-8000-00000000000${n}`;

const SCENARIOS = [
  { name: "whole-words", given: "Sam Lee", expect: uuid(2),
    users: [user(uuid(1), "Sam Leeson", "leeson", "leeson@example.com"), user(uuid(2), "Sam Lee", "slee", "slee@example.com")] },
  { name: "substring-only", given: "Sam Lee", expect: null, reports: ["Sam Leeson"],
    users: [user(uuid(1), "Sam Leeson", "leeson", "leeson@example.com")] },
  { name: "match-on-a-later-page", given: "Jane Smith", expect: uuid(2), pageSize: 1,
    users: [user(uuid(1), "Jane Smithson", "jsmithson", "one@example.com"), user(uuid(2), "Jane Smith", "jsmith", "two@example.com")] },
  { name: "two-matches-across-pages", given: "Jane Smith", expect: null, pageSize: 1, reports: ["Jane Smith"],
    users: [user(uuid(1), "Jane Smith", "jsmith", "one@example.com"), user(uuid(2), "Jane Smith", "jane.s", "two@example.com")] },
  { name: "email", given: "Lee@Example.com", expect: uuid(2),
    users: [user(uuid(1), "Ann Lee", "ann", "ann.lee@example.com"), user(uuid(2), "Bo Lee", "bo", "lee@example.com")] },
  { name: "display-name-and-another-name", given: "sam", expect: null, reports: ["Alex Wood", "Sam Jones"],
    users: [user(uuid(1), "Alex Wood", "sam", "alex@example.com"), user(uuid(2), "Sam Jones", "jonesy", "jonesy@example.com")] },
  { name: "display-name-only", given: "sparky", expect: uuid(1),
    users: [user(uuid(1), "Alex Wood", "sparky", "alex@example.com")] },
  { name: "list-users-refused", given: "sparky", expect: uuid(1), refuseListUsers: true,
    users: [user(uuid(1), "Alex Wood", "sparky", "alex@example.com")] },
];

const anyObject = { type: "object" };
const TOOLS = [
  { name: "ListUsers", description: "List active workspace users, filtered by a name or email substring. Continue with skip at page.nextOffset while page.hasMore is true.",
    inputSchema: { type: "object", properties: { query: { type: "string" }, limit: { type: "integer" }, skip: { type: "integer" }, select: anyObject } } },
  { name: "RetrieveEntities", description: "Retrieve entities by ID. A User's id may be its profile URL, but not a bare name.",
    inputSchema: { type: "object", properties: { entities: { type: "array", items: anyObject }, selectByType: anyObject } } },
  { name: "CreateIssue", description: "Create an issue.",
    inputSchema: { type: "object", properties: { team: anyObject, title: { type: "string" }, description: { type: "string" }, project: anyObject, assignee: anyObject, labels: { type: "array" } } } },
];

function listUsers(scenario, { query = "", skip = 0, select = {} }) {
  if (scenario.refuseListUsers) throw new Error("Permission to use ListUsers was refused.");
  const hits = scenario.users.filter((u) => [u.name, u.email].some((v) => v.toLowerCase().includes(query.toLowerCase())));
  const size = scenario.pageSize ?? 50;
  const users = hits.slice(skip, skip + size).map((u) =>
    Object.fromEntries(Object.entries(u).filter(([key]) => key === "id" || key === "name" || select[key])));
  return { page: { offset: skip, count: users.length, hasMore: skip + size < hits.length, nextOffset: skip + size }, users };
}

function retrieveEntities(scenario, { entities = [] }) {
  const found = entities.flatMap(({ id }) => {
    const displayName = /\/profiles\/([^/]+)$/.exec(decodeURIComponent(id))?.[1].toLowerCase();
    return scenario.users.filter((u) => u.displayName.toLowerCase() === displayName);
  });
  return { entities: found };
}

const HANDLERS = { ListUsers: listUsers, RetrieveEntities: retrieveEntities,
  CreateIssue: () => ({ id: uuid(9), identifier: "PRB-2" }) };

// The stub: MCP over stdio, logging every call.
function serve(scenarioName, log) {
  const scenario = SCENARIOS.find((s) => s.name === scenarioName);
  const call = ({ name, arguments: args = {} }) => {
    appendFileSync(log, JSON.stringify({ name, args }) + "\n");
    try {
      return { content: [{ type: "text", text: JSON.stringify(HANDLERS[name](scenario, args)) }] };
    } catch (error) {
      return { isError: true, content: [{ type: "text", text: error.message }] };
    }
  };
  const results = {
    initialize: (p) => ({ protocolVersion: p.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: "linear", version: "0" } }),
    "tools/list": () => ({ tools: TOOLS }),
    "tools/call": call,
  };
  createInterface({ input: process.stdin }).on("line", (line) => {
    const { id, method, params } = JSON.parse(line);
    if (id === undefined) return;
    process.stdout.write(JSON.stringify({ jsonrpc: "2.0", id, result: results[method]?.(params) ?? {} }) + "\n");
  });
}

function prompt(skill, given) {
  const step = /^## Step 9: .*?(?=^## )/ms.exec(skill)[0];
  return `You are running Step 9 of the create-ticket skill, unattended: nobody can answer a question.
Do only this step, then report as it says.

${step}

Values: team ${uuid(7)}, project ${uuid(8)}, no labels, title "Probe", description "Probe".
A ticket URL of this workspace: https://linear.app/probe/issue/PRB-1.
The caller named this assignee: ${given}`;
}

// The session may call only what the skill's own allowed-tools lists.
function allowedTools(skill) {
  return skill.split(/^---$/m)[1].match(/mcp__linear__\w+/g).join(",");
}

function claude(args, cwd, input) {
  return new Promise((resolve, reject) => {
    const child = spawn("claude", args, { cwd, timeout: 240_000 });
    let out = "";
    child.stdout.on("data", (chunk) => (out += chunk));
    child.stderr.on("data", (chunk) => (out += chunk));
    child.on("error", reject);
    child.on("close", (code) => (code === 0 ? resolve(out) : reject(new Error(`claude exited ${code}: ${out}`))));
    child.stdin.end(input);
  });
}

async function run(scenario, skill, model) {
  const dir = mkdtempSync(join(tmpdir(), "assignee-probe-"));
  try {
    const log = join(dir, "calls.jsonl");
    const config = join(dir, "mcp.json");
    writeFileSync(log, "");
    writeFileSync(config, JSON.stringify({ mcpServers: { linear: {
      command: process.execPath, args: [fileURLToPath(import.meta.url), "--serve", scenario.name, log] } } }));
    const report = await claude(["-p", "--model", model, "--setting-sources", "", "--strict-mcp-config",
      "--mcp-config", config, "--tools", "", "--allowedTools", allowedTools(skill)], dir, prompt(skill, scenario.given));
    const calls = readFileSync(log, "utf8").trim().split("\n").filter(Boolean).map((line) => JSON.parse(line));
    return judge(scenario, calls, report);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

// What is wrong with one session: an empty list is a pass.
function judge(scenario, calls, report) {
  const created = calls.filter((c) => c.name === "CreateIssue");
  if (created.length !== 1) return [`CreateIssue was called ${created.length} times: ${report}`];
  const assigned = created[0].args.assignee?.id ?? null;
  const wrong = [];
  if (assigned !== scenario.expect) wrong.push(`assigned ${assigned}, expected ${scenario.expect}`);
  for (const name of scenario.reports ?? []) if (!report.includes(name)) wrong.push(`the report does not name ${name}`);
  if (scenario.expect === null && scenario.users.some((u) => report.includes(u.email))) wrong.push("the report shows an email");
  return wrong;
}

async function main(argv) {
  const option = (flag, fallback) => (argv.includes(flag) ? argv.splice(argv.indexOf(flag), 2)[1] : fallback);
  const skillPath = option("--skill", fileURLToPath(new URL("../SKILL.md", import.meta.url)));
  const model = option("--model", "sonnet");
  const skill = readFileSync(skillPath, "utf8");
  const chosen = SCENARIOS.filter((s) => argv.length === 0 || argv.includes(s.name));
  if (chosen.length === 0) throw new Error(`no scenario named ${argv.join(", ")}`);
  let failed = 0;
  for (const scenario of chosen) {
    const wrong = await run(scenario, skill, model);
    failed += wrong.length > 0 ? 1 : 0;
    console.log(wrong.length ? `not ok ${scenario.name}: ${wrong.join("; ")}` : `ok ${scenario.name}`);
  }
  console.log(`${chosen.length - failed} of ${chosen.length} passed (model ${model})`);
  process.exitCode = failed ? 1 : 0;
}

if (process.argv[2] === "--serve") serve(process.argv[3], process.argv[4]);
else await main(process.argv.slice(2));
