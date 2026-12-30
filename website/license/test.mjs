import { strict as assert } from 'node:assert'
import { DatabaseSync } from 'node:sqlite'
import { readFileSync } from 'node:fs'
import worker, { issue } from './worker.mjs'
const pair = await crypto.subtle.generateKey('Ed25519', true, [
  'sign',
  'verify',
])
const paid = {
  created: 12345,
  customer_details: { email: 'Buyer@example.com' },
  id: 'cs_live_' + 'a'.repeat(52),
  payment_status: 'paid',
  status: 'complete',
  mode: 'payment',
  livemode: true,
  amount_subtotal: 2900,
  amount_total: 3100,
  currency: 'usd',
  metadata: { fold_price: 'price_1UsArP2fSBGgB9eQntiGJfgN' },
}
for (const change of [
  { amount_total: 2000 },
  { livemode: false },
  { payment_status: 'unpaid' },
  { status: 'expired' },
  { mode: 'subscription' },
  { amount_subtotal: 2500 },
  { currency: 'eur' },
  { metadata: {} },
  { id: 'cs_test_abc' },
]) {
  assert.equal(await issue({ ...paid, ...change }, pair.privateKey), null)
}
const license = await issue(paid, pair.privateKey)
assert.equal(license, await issue(paid, pair.privateKey))
const [v, id, s] = license.split('.')
assert(
  await crypto.subtle.verify(
    'Ed25519',
    pair.publicKey,
    Buffer.from(s, 'base64url'),
    new TextEncoder().encode(v + '.' + id),
  ),
)
const env = {
  FOLD_STRIPE_KEY: 'rk_live_fixture',
  FOLD_SIGNER: Buffer.from(
    await crypto.subtle.exportKey('pkcs8', pair.privateKey),
  ).toString('base64'),
}
const db = new DatabaseSync(':memory:')
db.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'))
env.DB = {
  prepare(sql) {
    const statement = db.prepare(sql)
    return {
      bind(...args) {
        return {
          first: () => statement.get(...args),
          run: () => statement.run(...args),
          all: () => ({ results: statement.all(...args) }),
        }
      },
      first: () => statement.get(),
    }
  },
}
const jobs = [],
  ctx = { waitUntil: (job) => jobs.push(job) }
const sent = []
env.EMAIL = {
  send: async (mail) => {
    sent.push(mail)
    return { messageId: 'example' }
  },
}
env.RECOVERY = { limit: async () => ({ success: true }) }
const root = 'https://license.writewithfold.com'
const req = new Request(root + '/success?session_id=' + paid.id)
globalThis.fetch = async () => Response.json(paid)
assert((await (await worker.fetch(req, env, ctx)).text()).includes(license))
assert.equal((await worker.fetch(req, {})).status, 503)
assert.equal(
  (await worker.fetch(new Request(root + '/buy', { method: 'POST' }), env))
    .status,
  403,
)
assert.equal(
  (await worker.fetch(new Request(root + '/success?session_id=abc'), env))
    .status,
  400,
)
globalThis.fetch = async () =>
  Response.json({ ...paid, payment_status: 'unpaid' })
assert.equal((await worker.fetch(req, env, ctx)).status, 409)
console.log('Payment validation and signed activation passed')
assert.equal(
  (await worker.fetch(new Request(root), env)).headers.get('Referrer-Policy'),
  'same-origin',
)
assert.equal(
  (await worker.fetch(req, env, ctx)).headers.get('Referrer-Policy'),
  'no-referrer',
)
globalThis.fetch = async () =>
  Response.json({ ...paid, url: 'https://checkout.stripe.com/example' })
assert.equal(
  (
    await worker.fetch(
      new Request(root + '/buy', { method: 'POST', headers: { Origin: root } }),
      env,
    )
  ).status,
  303,
)
await Promise.all(jobs)
assert.equal(sent.length, 1)
assert.equal(sent[0].to, paid.customer_details.email)
assert.deepEqual(sent[0].from, { name: 'Nick', email: 'license@mail.writewithfold.com' })
assert.equal(sent[0].replyTo, 'nick.lafferty@gmail.com')
assert(sent[0].text.includes(license) && sent[0].html.includes(license))
assert(!sent[0].text.includes(paid.id))
globalThis.fetch = async () => Response.json(paid)
await Promise.all([worker.fetch(req, env, ctx), worker.fetch(req, env, ctx)])
await Promise.all(jobs)
assert.equal(sent.length, 1)
const requestCopy = async (email) => {
  const result = await worker.fetch(
    new Request(root + '/recover', {
      method: 'POST',
      headers: { Origin: root, 'Content-Length': '40' },
      body: new URLSearchParams({ email }),
    }),
    env,
    ctx,
  )
  await Promise.all(jobs)
  assert.equal(result.status, 200)
  return result.text()
}
assert(
  (await (await worker.fetch(new Request(root), env)).text()).includes(
    'href="/recover"',
  ),
)
const previous = {
  ...paid,
  id: paid.id + 'B',
  customer_details: { email: 'previous@example.com' },
}
globalThis.fetch = async (url) =>
  Response.json(
    url.includes('?limit=') ? { data: [previous], has_more: false } : paid,
  )
await worker.scheduled({}, env)
assert.equal(sent.length, 1)
db.exec('UPDATE deliveries SET sent=1')
const unknown = await requestCopy('nobody@example.com')
assert.equal(unknown, await requestCopy('buyer@example.com'))
await Promise.all([worker.scheduled({}, env), worker.scheduled({}, env)])
assert.equal(sent.length, 2)
assert.deepEqual(sent[1], sent[0])
await requestCopy('buyer@example.com')
await worker.scheduled({}, env)
assert.equal(sent.length, 2)
await requestCopy(previous.customer_details.email)
globalThis.fetch = async () => Response.json(previous)
await worker.scheduled({}, env)
assert.equal(sent[2].to, previous.customer_details.email)
assert.equal(sent.length, 3)
// Checkout closes before the redirect. An unpaid session must wait for payment.
const closed = {
  ...paid,
  id: paid.id + 'C',
  url: 'https://checkout.stripe.com/example',
}
globalThis.fetch = async () =>
  Response.json({ ...closed, status: 'open', payment_status: 'unpaid' })
assert.equal(
  (
    await worker.fetch(
      new Request(root + '/buy', { method: 'POST', headers: { Origin: root } }),
      env,
    )
  ).status,
  303,
)
const due = () => db.exec('UPDATE deliveries SET due=1 WHERE due IS NOT NULL')
due()
await worker.scheduled({}, env)
assert.equal(sent.length, 3)
globalThis.fetch = async () => Response.json(closed)
const send = env.EMAIL.send
env.EMAIL.send = async () => {
  throw Error('temporary failure')
}
due()
await worker.scheduled({}, env)
env.EMAIL.send = send
due()
await worker.scheduled({}, env)
assert.equal(sent.length, 4)
assert(sent[3].text.includes(await issue(closed, pair.privateKey)))
console.log(
  'Email delivery, duplicates, historical orders, recovery, closed browser and retries passed',
)
