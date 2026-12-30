import { message } from './message.mjs'

const now = () => Math.floor(Date.now() / 1000)
const address = async (email) =>
  Array.from(
    new Uint8Array(
      await crypto.subtle.digest(
        'SHA-256',
        new TextEncoder().encode(email.trim().toLowerCase()),
      ),
    ),
    (b) => b.toString(16).padStart(2, '0'),
  ).join('')
const validEmail = (s) =>
  typeof s === 'string' &&
  s.length <= 254 &&
  /^[^\s@,<>]+@[^\s@,<>]+\.[^\s@,<>]+$/.test(s)

export async function track(db, id) {
  const t = now()
  await db
    .prepare(
      'INSERT OR IGNORE INTO deliveries(session,created,due) VALUES(?,?,?)',
    )
    .bind(id, t, t + 60)
    .run()
}

// Only queue a resend. The actual destination always comes from Stripe.
export async function recover(db, email) {
  if (!validEmail(email)) return
  const t = now()
  await db
    .prepare(
      `UPDATE deliveries SET due=?, requested=?, attempts=0 WHERE session=(
   SELECT session FROM deliveries WHERE recipient=? ORDER BY created DESC LIMIT 1)
   AND due IS NULL AND coalesce(requested,0) <= ? AND coalesce(sent,0) <= ?`,
    )
    .bind(t, t, await address(email), t - 900, t - 60)
    .run()
}

export async function deliver(env, id, load, sign, confirmed = null) {
  const db = env.DB,
    t = now()
  // A short lease makes simultaneous redirects and timer ticks safe.
  const row = await db
    .prepare(
      `UPDATE deliveries SET due=?,attempts=attempts+1
   WHERE session=? AND due IS NOT NULL AND (due<=? OR (attempts=0 AND ?=1))
   RETURNING created, attempts`,
    )
    .bind(t + 300, id, t, confirmed ? 1 : 0)
    .first()
  if (!row) return
  try {
    const session = confirmed || (await load(id))
    if (session.id !== id) throw Error()
    if (session.status === 'expired') {
      await db
        .prepare('DELETE FROM deliveries WHERE session=? AND sent IS NULL')
        .bind(id)
        .run()
      return
    }
    const code = await sign(session)
    if (!code) {
      const delay = row.attempts < 6 ? 60 : row.attempts < 16 ? 300 : 1800
      await db
        .prepare('UPDATE deliveries SET due=? WHERE session=?')
        .bind(t - row.created > 14 * 86400 ? null : t + delay, id)
        .run()
      return
    }
    const email = session.customer_details?.email
    if (!validEmail(email)) throw Error()
    await db
      .prepare('UPDATE deliveries SET recipient=? WHERE session=?')
      .bind(await address(email), id)
      .run()
    const result = await env.EMAIL.send(message(email, code))
    if (!result?.messageId) throw Error()
    await db
      .prepare('UPDATE deliveries SET due=NULL,sent=? WHERE session=?')
      .bind(t, id)
      .run()
  } catch {
    // Never log checkout IDs, keys, addresses or provider errors.
    console.error('Fold license delivery failed')
    await db
      .prepare('UPDATE deliveries SET due=? WHERE session=?')
      .bind(t + Math.min(3600, 60 * 2 ** Math.min(row.attempts, 6)), id)
      .run()
  }
}

// Index pre-launch orders for recovery without sending unsolicited back copies.
export async function indexPrevious(db, list, sign) {
  const state = await db
    .prepare("SELECT cursor FROM imports WHERE name='stripe'")
    .first()
  if (state?.cursor === 'done') return
  const page = await list(state?.cursor)
  for (const s of page.data) {
    if (!validEmail(s.customer_details?.email) || !(await sign(s))) continue
    await db
      .prepare(
        'INSERT OR IGNORE INTO deliveries(session,created,recipient) VALUES(?,?,?)',
      )
      .bind(s.id, s.created, await address(s.customer_details.email))
      .run()
  }
  await db
    .prepare("INSERT OR REPLACE INTO imports(name,cursor) VALUES('stripe',?)")
    .bind(page.has_more ? page.data.at(-1).id : 'done')
    .run()
}

export async function tick(env, load, sign, list) {
  const { results } = await env.DB.prepare(
    'SELECT session FROM deliveries WHERE due<=? ORDER BY due LIMIT 15',
  )
    .bind(now())
    .all()
  for (const { session } of results) await deliver(env, session, load, sign)
  await indexPrevious(env.DB, list, sign)
}
