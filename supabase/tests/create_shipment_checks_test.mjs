// Regression test for create_shipment: label signing stays in the seller folder, and delivery
// options are kept only when the listing offers them. Runs the real handler against fake Supabase,
// storage and carriers: global fetch is replaced and unknown hosts throw.
// From the repo root (PowerShell 5: run the "git show" line with cmd /c to keep the bytes):
//   mkdir tmp; npm install --prefix tmp @supabase/supabase-js@2.116.0 --save-exact
//   git show cd34deb:supabase/functions/create_shipment/index.ts > tmp/before.ts
//   node supabase/tests/create_shipment_checks_test.mjs tmp/before.ts supabase/functions/create_shipment/index.ts tmp
// 2.116.0 is the library version production resolved; newer ones hide one of the cases.
import { readFileSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [originalPath, patchedPath, workDir] = process.argv.slice(2);
const SELLER = '11111111-1111-1111-1111-111111111111';
const OTHER = '99999999-9999-9999-9999-999999999999';
const HOST = 'https://supabase.test';

let world;
const json = (body, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
const settings = { api_key: '123456', api_secret: 'test-secret', sender_id: '1', extra: {}, consecutive_failures: 0 };

globalThis.fetch = async (input, init = {}) => {
  const req = new Request(input, init);
  const url = new URL(req.url);
  const rows = (list) =>
    (req.headers.get('accept') ?? '').includes('vnd.pgrst.object') ? json(list[0] ?? null) : json(list);
  const text = req.method === 'GET' || req.method === 'HEAD' ? '' : await req.text();

  if (url.origin === HOST) {
    const p = url.pathname;
    if (p === '/auth/v1/user') return json({ id: SELLER, aud: 'authenticated', role: 'authenticated' });
    if (p === '/rest/v1/rpc/consume_rate_limit') return json(true);
    if (p === '/rest/v1/rpc/get_seller_delivery_settings_secure') return json([settings]);
    if (p.startsWith('/rest/v1/rpc/')) return json(null);
    if (p === '/rest/v1/orders') return req.method === 'GET' ? rows([world.order]) : json([]);
    if (p === '/rest/v1/shipments') return req.method === 'GET' ? rows(world.shipment ? [world.shipment] : []) : json([], 201);
    if (p === '/rest/v1/products') return rows(world.product ? [world.product] : []);
    if (p === '/rest/v1/seller_delivery_settings') return req.method === 'GET' ? rows([settings]) : json([]);
    if (p === '/rest/v1/courier_parcel_rules') return rows([]);
    if (p.startsWith('/storage/v1/object/sign/')) {
      const target = decodeURIComponent(p.slice('/storage/v1/object/sign/'.length));
      world.signed.push(target);
      return json({ signedURL: `/object/sign/${target}?token=new` });
    }
    if (p.startsWith('/storage/v1/object/labels/')) return json({ Key: p.slice('/storage/v1/object/'.length) });
    world.unexpected.push(`${req.method} ${p}`);
    return json([]);
  }
  if (['api.yalidine.app', 'api.guepex.app', 'api.ecotrack.dz'].includes(url.hostname)) {
    let body = text;
    try { body = JSON.parse(text); } catch { /* form or empty body */ }
    world.carrier.push({ host: url.hostname, path: url.pathname, query: Object.fromEntries(url.searchParams), body });
    const item = { success: true, tracking: 'TEST123', label: 'https://labels.test/label.pdf' };
    return json({ ref: item, success: true, tracking: 'TEST123', data: { ref: item } });
  }
  if (url.hostname === 'labels.test') return new Response(new Uint8Array([37, 80, 68, 70]));
  world.unexpected.push(`EXTERNAL ${url.host}${url.pathname}`);
  throw new Error(`blocked external call: ${url.host}`);
};

globalThis.Deno = {
  env: { get: (k) => ({ SUPABASE_URL: HOST, SUPABASE_SERVICE_ROLE_KEY: 'test-service-key' })[k] },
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
  const file = join(resolve(workDir), `under_test_${tag}.ts`);
  writeFileSync(file, src);
  await import(pathToFileURL(file).href);
  return globalThis.__handler;
}

const choice = (on) => ({
  senderWilaya: 'Alger', receiverWilaya: 'Oran', receiverCommune: 'Oran', firstname: 'A', familyname: 'B',
  phone_main: '0550000000', address: 'rue test', price: 1000, weight: 1, height: 10, width: 10, length: 10,
  freeshipping: on, insuranceActive: on, insurance_active: on, hasExchange: on,
});
const listing = (on) => ({
  id: 5, title: 'Article test', declared_value: null, weight_kg: 1, height_cm: 10, width_cm: 10, length_cm: 10,
  shipping_free: on, insurance_active: on, exchange_after_delivery: on,
});

async function run(handler, sc) {
  const courier = sc.courier ?? 'yalidine';
  world = {
    signed: [], carrier: [], unexpected: [],
    product: sc.product === undefined ? listing(false) : sc.product,
    shipment: sc.shipment ?? null,
    order: {
      id: 101, product_id: 5, seller_id: SELLER, buyer_id: OTHER, agreed_price: null, sale_price: 1000,
      courier_id: courier, courier_name: courier, delivery_method: 'courier', shipping_option: 'standard',
      shipping_cost: 500, delivery_cost: 500, tracking_number: null, label_url: null, status: 'pending',
      shipping_selection: sc.stored ?? choice(false), ...sc.order,
    },
  };
  const res = await handler(new Request('https://fn.test/create_shipment', {
    method: 'POST',
    headers: { authorization: 'Bearer user-token', 'content-type': 'application/json' },
    body: JSON.stringify({ order_id: '101', ...sc.payload }),
  }));
  const out = await res.json();
  const sent = world.carrier.find((c) => c.body && typeof c.body === 'object') ?? world.carrier[0];
  const parcel = Array.isArray(sent?.body) ? sent.body[0] : sent?.body;
  const all = { ...(sent?.query ?? {}), ...(parcel && typeof parcel === 'object' ? parcel : {}) };
  const anon = (s) => s.replace(/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[0-9a-f]{4}-[0-9a-f]{12}-/g, '<id>-');
  return {
    status: res.status, ok: out.ok === true, message: out.message ?? '',
    flags: sent ? [all.freeshipping, all.do_insurance, all.has_exchange] : null,
    type: sent ? all.type : undefined,
    signed: world.signed.map(anon), link: anon(String(out.label_url ?? '')),
    parcel: JSON.stringify(sent?.body ?? null) + JSON.stringify(sent?.query ?? null),
    unexpected: world.unexpected,
  };
}

const link = (path) => `${HOST}/storage/v1/object/sign/${path}?token=old`;
const stored = (path) => ({ shipment: { tracking_number: 'T1', label_url: link(path) } });
const mine = `labels/${SELLER}/abc-yalidine-101.pdf`;

const off = [false, false, false];
const on = [true, true, true];
const flagsAre = (want) => (r) => JSON.stringify(r.flags) === JSON.stringify(want);
const same = (r, before) => r.parcel === before.parcel && r.ok === before.ok && JSON.stringify(r.signed) === JSON.stringify(before.signed) && r.link === before.link;
const onlyMine = (r) => r.signed.every((s) => s.startsWith(`labels/${SELLER}/`) && !s.includes('..'));
const noSign = (path) => (r) => r.ok && r.signed.length === 0 && r.link === link(path);

const scenarios = [
  // Paid options
  ['yalidine: listing offers nothing, buyer selection asks all', { stored: choice(true) }, flagsAre(off)],
  ['yalidine: listing offers all, selection asks all (unchanged)', { stored: choice(true), product: listing(true) }, (r, b) => flagsAre(on)(r) && same(r, b)],
  ['yalidine: listing offers all, selection asks none (unchanged)', { product: listing(true) }, same],
  ['yalidine: normal paid order (unchanged)', {}, same],
  ['yalidine: options sent by the seller app, not offered', { payload: { selection: choice(true) } }, flagsAre(off)],
  ['yalidine: listing unreadable (unchanged)', { stored: choice(true), product: null }, same],
  ['guepex: listing offers nothing, selection asks all', { courier: 'guepex', stored: { ...choice(true), product_to_collect: 'x' } }, flagsAre(off)],
  ['guepex: listing offers all (unchanged)', { courier: 'guepex', stored: { ...choice(true), product_to_collect: 'x' }, product: listing(true) }, same],
  ['ecotrack: exchange not offered', { courier: 'ecotrack', stored: choice(true) }, (r) => String(r.type) === '1'],
  ['ecotrack: exchange offered (unchanged)', { courier: 'ecotrack', stored: choice(true), product: listing(true) }, (r, b) => String(r.type) === '2' && same(r, b)],
  // Stored label links
  ['label: own folder signed (unchanged)', stored(mine), (r, b) => r.signed.length === 1 && onlyMine(r) && same(r, b)],
  ['label: another seller folder', stored(`labels/${OTHER}/secret.pdf`), noSign(`labels/${OTHER}/secret.pdf`)],
  ['label: another bucket', stored(`private/${SELLER}/file.pdf`), noSign(`private/${SELLER}/file.pdf`)],
  ['label: traversal with encoded slash', stored(`labels/${SELLER}/..%2F${OTHER}%2Fsecret.pdf`), onlyMine],
  ['label: traversal with encoded backslash', stored(`labels/${SELLER}/..%5C..%5Cprivate%5Cfile.pdf`), onlyMine],
  ['label: traversal double encoded', stored(`labels/${SELLER}/%252e%252e%2F%252e%252e%2Fprivate%2Ffile.pdf`), onlyMine],
  ['label: traversal with tab', stored(`labels/${SELLER}/.%09.%2F${OTHER}%2Fsecret.pdf`), onlyMine],
  ['label: link climbing out of storage to another API path', stored(`labels/${SELLER}/${'..%2F'.repeat(6)}rest%2Fv1%2Fprobe_table%3Fcolumns=id`), (r) => r.signed.length === 0 && r.ok],
  ['label: same with backslashes', stored(`labels/${SELLER}/${'..%5C'.repeat(6)}rest%5Cv1%5Cprobe_table`), (r) => r.signed.length === 0 && r.ok],
  ['label: external carrier link (unchanged)', { shipment: { tracking_number: 'T1', label_url: 'https://carrier.example/l.pdf' } }, same],
  ['label: order link, own folder (unchanged)', { order: { tracking_number: 'T1', label_url: link(mine) } }, (r, b) => r.signed.length === 1 && same(r, b)],
  ['label: order link, another seller folder', { order: { tracking_number: 'T1', label_url: link(`labels/${OTHER}/secret.pdf`) } }, noSign(`labels/${OTHER}/secret.pdf`)],
];

const before = await load(originalPath, 'before');
const baseline = [];
for (const [, sc] of scenarios) baseline.push(await run(before, sc));
const after = await load(patchedPath, 'after');

let failed = 0;
const show = (r) => {
  const main = r.flags ? `flags=${r.flags.join('/')}${r.type ? ` type=${r.type}` : ''}` : `signed=[${r.signed.join(', ').replaceAll(SELLER, 'ME').replaceAll(OTHER, 'OTHER')}]`;
  return r.unexpected.length ? `${main} OTHER API CALLS: ${r.unexpected.join('; ')}` : main;
};
for (let i = 0; i < scenarios.length; i++) {
  const [name, sc, expect] = scenarios[i];
  const r = await run(after, sc);
  const pass = r.status === 200 && expect(r, baseline[i]) && r.unexpected.length === 0;
  if (!pass) failed++;
  console.log(`${pass ? 'PASS' : 'FAIL'} ${name}\n     before: ${show(baseline[i])}\n     after:  ${show(r)}${pass ? '' : `\n     status=${r.status} ${r.message} unexpected=${r.unexpected.join('; ')}`}`);
}
console.log(`passed ${scenarios.length - failed} / failed ${failed}`);
process.exit(failed ? 1 : 0);
