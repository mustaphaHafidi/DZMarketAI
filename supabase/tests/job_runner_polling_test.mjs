// Regression test for job-runner: reminders already sent are not posted again, and old open
// orders are checked less often. Runs the real handler against a fake database and fake
// carriers with a controlled clock. Nothing leaves this machine.
//   mkdir tmp; npm install --prefix tmp @supabase/supabase-js@2.116.0 --save-exact
//   git show 4539236:supabase/functions/job-runner/index.ts > tmp/before.ts   (PowerShell 5: use cmd /c)
//   node supabase/tests/job_runner_polling_test.mjs tmp/before.ts supabase/functions/job-runner/index.ts tmp
import { readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [beforePath, afterPath, workDir] = process.argv.slice(2);
const HOST = 'https://supabase.test';
const KEY = 'test-service-key';
const RealDate = Date;
const START = RealDate.parse('2026-12-24T00:00:00Z');
let nowMs = START;
globalThis.Date = class extends RealDate {
  constructor(...a) { super(...(a.length ? a : [nowMs])); }
  static now() { return nowMs; }
};

const DAY = 86_400_000;
const ago = (days) => new RealDate(START - days * DAY).toISOString();
let world;

const split = (text) => {
  const out = []; let depth = 0; let cur = '';
  for (const c of text) {
    if (c === '(') depth += 1;
    if (c === ')') depth -= 1;
    if (c === ',' && depth === 0) { out.push(cur); cur = ''; } else cur += c;
  }
  if (cur) out.push(cur);
  return out;
};
const test = (row, column, expr) => {
  const [op, ...rest] = expr.split('.');
  const value = rest.join('.');
  if (op === 'not') return !test(row, column, value);
  const v = row[column];
  const list = () => value.slice(1, -1).split(',').map((s) => s.replace(/^"|"$/g, ''));
  if (op === 'eq') return String(v) === value;
  if (op === 'in') return list().includes(String(v));
  if (op === 'is') return value === 'null' ? v == null : String(v) === value;
  if (op === 'gte') return String(v) >= value;
  if (op === 'lt') return String(v) < value;
  if (op === 'like') return String(v).startsWith(value.replace(/[%*]$/, ''));
  throw new Error(`unsupported filter ${column}=${expr}`);
};
const select = (rows, params) => {
  let out = rows;
  for (const [k, v] of params) {
    if (['select', 'order', 'limit', 'offset', 'on_conflict', 'columns'].includes(k)) continue;
    if (k === 'or') {
      const parts = split(v.slice(1, -1));
      out = out.filter((r) => parts.some((p) => {
        const i = p.indexOf('.'); return test(r, p.slice(0, i), p.slice(i + 1));
      }));
    } else out = out.filter((r) => test(r, k, v));
  }
  const offset = Number(params.get('offset') ?? 0);
  return out.slice(offset, offset + Number(params.get('limit') ?? out.length));
};

const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

globalThis.fetch = async (input, init = {}) => {
  const req = new Request(input, init);
  const url = new URL(req.url);
  const body = req.method === 'GET' || req.method === 'HEAD' ? '' : await req.text();
  if (url.origin === HOST) {
    const p = url.pathname;
    if (p.startsWith('/rest/v1/rpc/')) {
      const name = p.slice('/rest/v1/rpc/'.length);
      if (name === 'post_order_event') {
        world.posted.push(JSON.parse(body).p_dedupe_key);
        return world.rpcError ? json({ message: 'boom' }, 500) : json(null);
      }
      if (name === 'consume_rate_limit') return json(true);
      if (name === 'cancel_stale_orders' || name === 'cleanup_app_errors') return json(0);
      return json([]);
    }
    const table = p.slice('/rest/v1/'.length);
    if (table === 'messages' && world.messagesError) return json({ message: 'boom' }, 500);
    // The production table has no "events" column: asking for it is refused.
    if (table === 'shipments' && (url.searchParams.get('select') ?? '').split(',').includes('events')) {
      world.refused += 1;
      return json({ code: '42703', message: 'column shipments.events does not exist' }, 400);
    }
    if (req.method === 'GET') {
      const rows = select(world.tables[table] ?? [], url.searchParams);
      return (req.headers.get('accept') ?? '').includes('vnd.pgrst.object')
        ? json(rows[0] ?? null) : json(rows);
    }
    if (table === 'buyer_return_events') world.returns.push(JSON.parse(body));
    return json([], 201);
  }
  if (['api.yalidine.app', 'api.guepex.app'].includes(url.hostname)) {
    const tracking = url.pathname.split('/').pop();
    world.calls[tracking] = (world.calls[tracking] ?? 0) + 1;
    return tracking === world.returned
      ? json({ data: [{ status: 'Retour vers vendeur' }] })
      : json({ message: 'not found' }, 404);
  }
  throw new Error(`blocked external call: ${url.host}`);
};

globalThis.Deno = {
  env: { get: (k) => ({ SUPABASE_URL: HOST, SUPABASE_SERVICE_ROLE_KEY: KEY })[k] },
};

async function load(path, tag) {
  let src = readFileSync(resolve(path), 'utf8');
  const swaps = [
    [/^import \{ serve \} from "https:\/\/deno\.land[^"]+";/m, 'const serve = (h: unknown) => { (globalThis as any).__handler = h; };'],
    [/from "https:\/\/esm\.sh\/@supabase\/supabase-js@2";/, 'from "@supabase/supabase-js";'],
  ];
  for (const [from, to] of swaps) {
    if (!from.test(src)) throw new Error(`import not found in ${path}`);
    src = src.replace(from, to);
  }
  const file = join(resolve(workDir), `runner_${tag}.ts`);
  writeFileSync(file, src);
  await import(pathToFileURL(file).href);
  return globalThis.__handler;
}

const run = async (handler) => {
  const res = await handler(new Request('https://fn.test/job-runner', {
    method: 'POST', headers: { authorization: `Bearer ${KEY}` }, body: '{}',
  }));
  return res.json();
};

const newWorld = (tables, extra = {}) => ({
  tables, posted: [], returns: [], calls: {}, refused: 0, ...extra,
});

const order = (id, days, more = {}) => ({
  id, status: 'shipped', created_at: ago(days), product_id: id * 10, buyer_id: `b${id}`,
  seller_id: 's1', courier_id: 'yalidine', courier_name: 'Yalidine', tracking_number: null,
  label_url: null, delivery_method: 'home', shipping_option: null, ...more,
});

// Orders 1-3 wait for a carrier scan, 4-5 wait for a label.
const reminderTables = () => {
  const conv = (id) => ({ id: `c${id}`, product_id: id * 10, buyer_id: `b${id}`, seller_id: 's1' });
  const msg = (id, key, conversation = `c${id}`) =>
    ({ conversation_id: conversation, dedupe_key: `order:${id}:${key}` });
  return {
    orders: [order(1, 10), order(2, 10), order(3, 10),
      order(4, 2.5, { status: 'pending' }), order(5, 2.5, { status: 'pending' })],
    shipments: [1, 2, 3].map((id) => ({
      order_id: id, status: 'shipped', label_url: 'x', tracking_number: null,
      created_at: ago(10),
    })),
    conversations: [conv(1), conv(2), conv(3), conv(4), conv(5), conv(99)],
    messages: [msg(1, 'carrier_scan_reminder_96h'), msg(3, 'carrier_scan_reminder_96h', 'c99'),
      msg(4, 'label_reminder_48h')],
  };
};

let passed = 0; let failed = 0;
const check = (name, ok, detail) => {
  if (ok) passed += 1; else failed += 1;
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail ? `\n     ${detail}` : ''}`);
};
const keys = () => [...world.posted].sort().join(' ');

const before = await load(beforePath, 'before');
const after = await load(afterPath, 'after');

const S = (id) => `order:${id}:carrier_scan_reminder_96h`;
const L = (id) => `order:${id}:label_reminder_48h`;
const all = [S(1), S(2), S(3), L(4), L(5)].sort().join(' ');
const open = [S(2), S(3), L(5)].sort().join(' ');

nowMs = START;
world = newWorld(reminderTables()); await run(before);
check('before: every reminder is posted again', keys() === all, keys());
world = newWorld(reminderTables()); let result = await run(after);
check('after: only the reminders not yet sent are posted', keys() === open, keys());
check('after: no shipments query is refused', world.refused === 0, String(world.refused));
check('after: counters', result.carrier_scan_reminders_sent === 2 &&
  result.carrier_scan_reminder_debug.skipped_already_sent === 1 && result.label_reminders_sent === 1,
JSON.stringify([result.carrier_scan_reminders_sent, result.label_reminders_sent]));
world = newWorld(reminderTables(), { messagesError: true }); await run(after);
check('after: if existing messages cannot be read, behaves as before', keys() === all, keys());
world = newWorld(reminderTables(), { rpcError: true }); result = await run(after);
check('after: a refused reminder is not counted as sent',
  result.carrier_scan_reminders_sent === 0 && result.label_reminders_sent === 0);

const ages = { 101: 1, 102: 10, 103: 30, 104: 50, 105: 65, 106: 200, 107: 201 };
const trackedTables = () => ({
  orders: Object.entries(ages).map(([id, days]) =>
    order(Number(id), days, { tracking_number: `T${id}` })),
  seller_delivery_settings: [{ owner_id: 's1', courier_id: 'yalidine', api_key: 'k', api_secret: 's', extra: {} }],
  buyer_return_events: [], rate_limits: [], shipments: [], messages: [], conversations: [],
});
const simulate = async (handler, minutes, extra) => {
  world = newWorld(trackedTables(), extra);
  let deferred = 0;
  for (let m = 0; m < minutes; m += 1) {
    nowMs = START + m * 60_000 + 700; // the cron fires just after the minute
    deferred += (await run(handler)).returns_metrics.deferred_orders ?? 0;
  }
  return deferred;
};
const table = () => Object.keys(ages).map((id) => world.calls[`T${id}`] ?? 0).join(',');

// Two simulated days. The ages stay away from the 14 and 60 day limits during that time.
await simulate(before, 2880);
check('before: every open order is checked every minute', table() === '2880,2880,2880,2880,2880,2880,2880', table());
const deferred = await simulate(after, 2880);
check('after: recent every minute, 15-60 days hourly, older daily', table() === '2880,2880,48,48,2,2,2', table());
check('after: deferred orders are reported', deferred === 7 * 2880 - (2880 * 2 + 48 * 2 + 2 * 3), String(deferred));
await simulate(after, 1440, { returned: 'T106' });
check('after: a return on a 200-day order is still recorded within a day',
  world.returns.length >= 1 && world.returns.every((r) => Number(r.order_id) === 106),
  `${world.returns.length} upsert(s)`);

console.log(`passed ${passed} / failed ${failed}`);
process.exit(failed ? 1 : 0);
