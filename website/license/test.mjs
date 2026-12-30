import { strict as assert } from 'node:assert'
import worker,{issue} from './worker.mjs'
const pair=await crypto.subtle.generateKey('Ed25519',true,['sign','verify'])
const paid={id:'cs_live_'+'a'.repeat(52),payment_status:'paid',status:'complete',mode:'payment',livemode:true,amount_subtotal:2900,amount_total:3100,currency:'usd',metadata:{fold_price:'price_1UsArP2fSBGgB9eQntiGJfgN'}}
for(const change of [{amount_total:2000},{livemode:false},{payment_status:'unpaid'},{status:'expired'},{mode:'subscription'},{amount_subtotal:2500},{currency:'eur'},{metadata:{}},{id:'cs_test_abc'}]){
 assert.equal(await issue({...paid,...change},pair.privateKey),null)
}
const license=await issue(paid,pair.privateKey)
assert.equal(license,await issue(paid,pair.privateKey))
const [v,id,s]=license.split('.')
assert(await crypto.subtle.verify('Ed25519',pair.publicKey,Buffer.from(s,'base64url'),new TextEncoder().encode(v+'.'+id)))
const env={FOLD_STRIPE_KEY:'rk_live_fixture',FOLD_SIGNER:Buffer.from(await crypto.subtle.exportKey('pkcs8',pair.privateKey)).toString('base64')}
const root='https://license.writewithfold.com'
const req=new Request(root+'/success?session_id='+paid.id)
globalThis.fetch=async()=>Response.json(paid)
assert((await (await worker.fetch(req,env)).text()).includes(license))
assert.equal((await worker.fetch(req,{})).status,503)
assert.equal((await worker.fetch(new Request(root+'/buy',{method:'POST'}),env)).status,403)
assert.equal((await worker.fetch(new Request(root+'/success?session_id=abc'),env)).status,400)
globalThis.fetch=async()=>Response.json({...paid,payment_status:'unpaid'})
assert.equal((await worker.fetch(req,env)).status,409)
console.log('Payment validation and signed activation passed')
assert.equal((await worker.fetch(new Request(root),env)).headers.get('Referrer-Policy'),'same-origin')
assert.equal((await worker.fetch(req,env)).headers.get('Referrer-Policy'),'no-referrer')
globalThis.fetch=async()=>Response.json({...paid,url:'https://checkout.stripe.com/example'})
assert.equal((await worker.fetch(new Request(root+'/buy',{method:'POST',headers:{Origin:root}}),env)).status,303)
