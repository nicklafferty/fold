const origin = 'https://license.writewithfold.com'
const sessions = 'https://api.stripe.com/v1/checkout/sessions'
const price = 'price_1UsArP2fSBGgB9eQntiGJfgN'
const encode = bytes => btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll('+','-').replaceAll('/','_').replaceAll('=','')
const headers = {'Cache-Control':'no-store','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff'}
function page(body,status=200,policy='no-referrer') {
  return new Response(`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Fold for Mac</title><style>body{font:18px/1.55 system-ui;background:#19191f;color:#f6f4ff;max-width:32em;margin:12vh auto;padding:24px}a{color:#c8bcff}button,textarea{font:inherit;border:0;border-radius:10px;padding:14px;background:#bfb4ff;color:#16151b;cursor:pointer}textarea{width:100%;box-sizing:border-box;font:15px/1.5 monospace;background:#30303d;color:white}h1{letter-spacing:-.04em;line-height:1.15}</style><main><a href="https://writewithfold.com">Fold for Mac</a>${body}</main></html>`,{status,headers:{...headers,'Referrer-Policy':policy,'Content-Type':'text/html;charset=utf-8','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'"}})
}
export async function issue(session, key) {
  if(session.livemode!==true || session.mode!=='payment' || session.status!=='complete' ||
    session.payment_status!=='paid' || session.amount_subtotal!==2900 || session.amount_total<2900 || session.currency!=='usd' ||
    session.metadata?.fold_price!==price || !/^cs_live_[a-zA-Z0-9]{20,160}$/.test(session.id)) return null
  const data=new TextEncoder()
  const message='FOLD1.'+encode(await crypto.subtle.digest('SHA-256',data.encode(session.id)))
  return message+'.'+encode(await crypto.subtle.sign('Ed25519',key,data.encode(message)))
}
export default {
 async fetch(request,env) {
  const url=new URL(request.url)
  if(!['/','/buy','/success'].includes(url.pathname)) return new Response(null,{status:404})
  const unavailable=()=>page('<h1>Checkout is unavailable</h1><p>Please try again later. If you paid, reopen your confirmation page to retrieve your license. Do not purchase again.</p>',503)
  if(!env.FOLD_SIGNER || !env.FOLD_STRIPE_KEY?.startsWith('rk_live_')) return unavailable()
  try {
   const key=await crypto.subtle.importKey('pkcs8',Uint8Array.from(atob(env.FOLD_SIGNER),c=>c.charCodeAt(0)),'Ed25519',false,['sign'])
   const auth={Authorization:'Bearer '+env.FOLD_STRIPE_KEY}
   if(url.pathname==='/success'){
    const id=url.searchParams.get('session_id')
    if(!/^cs_live_[a-zA-Z0-9]{20,160}$/.test(id))return page('<p>Open the confirmation link from checkout.</p>',400)
    const res=await fetch(sessions+'/'+id,{headers:auth,redirect:'error'})
    if(!res.ok)return unavailable()
    const session=await res.json()
    const code=session.id===id && await issue(session,key)
    if(!code)return page('<h1>Payment unconfirmed</h1><p>Refresh this page after payment clears. You do not need to pay again.</p>',409)
    return page('<h1>Your Fold license</h1><p>Save this code in your password manager. Paste it into Fold and click Activate. Keep the code and this link private.</p><textarea readonly rows="5" aria-label="Fold license">'+code+'</textarea><p><a href="https://github.com/nicklafferty/fold/releases/latest/download/Fold.zip">Download Fold for Mac ↓</a></p>')
   }
   if(request.method==='GET')return page('<h1>Fold for Mac</h1><p>One license · $29 USD · One-time payment. Applicable tax appears at checkout.</p><p>Requires macOS 26 or later on Apple silicon. After checkout, save the license code shown on your confirmation page.</p><form method="post" action="/buy"><button>Continue to Stripe</button></form>',200,'same-origin')
   if(request.method!=='POST'||request.headers.get('Origin')!==origin||url.pathname!='/buy')return new Response(null,{status:403})
   const body=new URLSearchParams({mode:'payment','line_items[0][price]':price,'line_items[0][quantity]':'1','metadata[fold_price]':price,success_url:origin+'/success?session_id={CHECKOUT_SESSION_ID}',cancel_url:origin+'/'})
   const res=await fetch(sessions,{method:'POST',headers:auth,body,redirect:'error'})
   if(!res.ok)return unavailable()
   const checkout=await res.json()
   if(!checkout.livemode||checkout.amount_subtotal!==2900||checkout.currency!=='usd'||new URL(checkout.url).origin!=='https://checkout.stripe.com')return unavailable()
   return new Response(null,{status:303,headers:{...headers,Location:checkout.url}})
  } catch {return unavailable()}
 }
}
