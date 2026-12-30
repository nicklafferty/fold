import { track, deliver, recover, tick } from './delivery.mjs'
const origin = 'https://license.writewithfold.com'
const sessions = 'https://api.stripe.com/v1/checkout/sessions'
const price = 'price_1UsArP2fSBGgB9eQntiGJfgN'
const encode = (bytes) =>
  btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replaceAll('+', '-')
    .replaceAll('/', '_')
    .replaceAll('=', '')
const headers = {
  'Cache-Control': 'no-store',
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff',
}
function page(body, status = 200, policy = 'no-referrer') {
  return new Response(
    `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Fold for Mac</title><style>body{font:18px/1.55 system-ui;background:#19191f;color:#f6f4ff;max-width:32em;margin:12vh auto;padding:24px}a{color:#c8bcff}button,input,textarea{font:inherit;border:0;border-radius:10px;padding:14px;background:#bfb4ff;color:#16151b;cursor:pointer}input,textarea{width:100%;box-sizing:border-box;cursor:text;font:16px/1.5 monospace;background:#30303d;color:white}h1{letter-spacing:-.04em;line-height:1.15}</style><main><a href="https://writewithfold.com">Fold for Mac</a>${body}</main></html>`,
    {
      status,
      headers: {
        ...headers,
        'Referrer-Policy': policy,
        'Content-Type': 'text/html;charset=utf-8',
        'Content-Security-Policy':
          "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'",
      },
    },
  )
}
export async function issue(session, key) {
  if (
    session.livemode !== true ||
    session.mode !== 'payment' ||
    session.status !== 'complete' ||
    session.payment_status !== 'paid' ||
    session.amount_subtotal !== 2900 ||
    !Number.isSafeInteger(session.amount_total) ||
    session.amount_total < 2900 ||
    session.currency !== 'usd' ||
    session.metadata?.fold_price !== price ||
    !/^cs_live_[a-zA-Z0-9]{20,160}$/.test(session.id)
  )
    return null
  const data = new TextEncoder()
  const message =
    'FOLD1.' +
    encode(await crypto.subtle.digest('SHA-256', data.encode(session.id)))
  return (
    message +
    '.' +
    encode(await crypto.subtle.sign('Ed25519', key, data.encode(message)))
  )
}
async function stripe(env) {
  const key = await crypto.subtle.importKey(
    'pkcs8',
    Uint8Array.from(atob(env.FOLD_SIGNER), (c) => c.charCodeAt(0)),
    'Ed25519',
    false,
    ['sign'],
  )
  const auth = { Authorization: 'Bearer ' + env.FOLD_STRIPE_KEY }

  async function read(path) {
    const res = await fetch(sessions + path, {
      headers: auth,
      redirect: 'error',
    })
    if (!res.ok) throw Error('Checkout lookup unavailable')
    return res.json()
  }
  return {
    auth,
    sign: (s) => issue(s, key),
    load: (id) => read('/' + id),
    list: (cursor) =>
      read(
        '?limit=20&status=complete' +
          (cursor ? '&starting_after=' + encodeURIComponent(cursor) : ''),
      ),
  }
}
export default {
  async scheduled(event, env) {
    const { load, sign, list } = await stripe(env)
    await tick(env, load, sign, list)
  },
  async fetch(request, env, ctx) {
    const url = new URL(request.url)
    if (!['/', '/buy', '/success', '/recover'].includes(url.pathname))
      return new Response(null, { status: 404 })
    const unavailable = () =>
      page(
        '<h1>Checkout is unavailable</h1><p>Please try again later. If you paid, reopen your confirmation page to retrieve your license. Do not purchase again.</p>',
        503,
      )
    if (!env.FOLD_SIGNER || !env.FOLD_STRIPE_KEY?.startsWith('rk_live_'))
      return unavailable()
    try {
      if (url.pathname === '/recover') {
        if (request.method === 'GET')
          return page(
            '<h1>Recover your license</h1><p>Enter the email you used to buy Fold. We’ll send your original code to that address.</p><form method="post" action="/recover"><label>Checkout email<input type="email" name="email" autocomplete="email" required maxlength="254"></label><p><button>Email my license</button></p></form>',
            200,
            'same-origin',
          )
        if (
          request.method !== 'POST' ||
          request.headers.get('Origin') !== origin
        )
          return new Response(null, { status: 403 })
        if (
          !request.headers
            .get('Content-Type')
            ?.startsWith('application/x-www-form-urlencoded') ||
          Number(request.headers.get('Content-Length') ?? 1025) > 1024
        )
          return new Response(null, { status: 400 })
        const email = new URLSearchParams(await request.text()).get('email')
        if (
          (
            await env.RECOVERY.limit({
              key: request.headers.get('CF-Connecting-IP') || 'unknown',
            })
          ).success
        )
          ctx.waitUntil(
            recover(env.DB, email).catch(() =>
              console.error('Recovery unavailable'),
            ),
          )
        return page(
          '<h1>Check your inbox</h1><p>If that address matches a Fold purchase, we’ll send the license there. Check spam and allow a few minutes. You can request another copy after 15 minutes.</p><p>On your Mac, open Fold and paste the code. During a trial, choose Fold → Activate Fold.</p>',
        )
      }
      const { load, sign, auth } = await stripe(env)
      if (url.pathname === '/success') {
        const id = url.searchParams.get('session_id')
        if (!/^cs_live_[a-zA-Z0-9]{20,160}$/.test(id))
          return page('<p>Open the confirmation link from checkout.</p>', 400)
        const session = await load(id)
        const code = session.id === id && (await sign(session))
        if (!code)
          return page(
            '<h1>Payment unconfirmed</h1><p>Refresh this page after payment clears. You do not need to pay again.</p>',
            409,
          )
        ctx.waitUntil(
          track(env.DB, id)
            .then(() => deliver(env, id, load, sign, session))
            .catch(() => console.error('License email unavailable')),
        )
        return page(
          '<h1>Your Fold license</h1><p>We also send your code to your checkout email. <a href="/recover">Need another copy?</a></p><p>Save this code in your password manager. Paste it into Fold and click Activate. Keep the code and this link private.</p><textarea readonly rows="5" aria-label="Fold license">' +
            code +
            '</textarea><p><a href="https://github.com/nicklafferty/fold/releases/latest/download/Fold.zip">Download Fold for Mac ↓</a></p>',
        )
      }
      if (request.method === 'GET')
        return page(
          '<h1>Fold for Mac</h1><p>One license · $29 USD · One-time payment. Applicable tax appears at checkout.</p><p>Requires macOS 26 or later on Apple silicon. After checkout, your license appears here and goes to your checkout email.</p><p><a href="/recover">Already purchased? Email my license</a></p><form method="post" action="/buy"><button>Continue to Stripe</button></form>',
          200,
          'same-origin',
        )
      if (
        request.method !== 'POST' ||
        request.headers.get('Origin') !== origin ||
        url.pathname != '/buy'
      )
        return new Response(null, { status: 403 })
      const body = new URLSearchParams({
        mode: 'payment',
        'line_items[0][price]': price,
        'line_items[0][quantity]': '1',
        'metadata[fold_price]': price,
        success_url: origin + '/success?session_id={CHECKOUT_SESSION_ID}',
        cancel_url: origin + '/',
      })
      const res = await fetch(sessions, {
        method: 'POST',
        headers: auth,
        body,
        redirect: 'error',
      })
      if (!res.ok) return unavailable()
      const checkout = await res.json()
      if (
        !checkout.livemode ||
        checkout.amount_subtotal !== 2900 ||
        checkout.currency !== 'usd' ||
        new URL(checkout.url).origin !== 'https://checkout.stripe.com'
      )
        return unavailable()
      if (!/^cs_live_[a-zA-Z0-9]{20,160}$/.test(checkout.id))
        return unavailable()
      await track(env.DB, checkout.id)
      return new Response(null, {
        status: 303,
        headers: { ...headers, Location: checkout.url },
      })
    } catch {
      return unavailable()
    }
  },
}
