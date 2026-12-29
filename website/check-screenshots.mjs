import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const expected = {
  evals:[1080,290,2], 'fold-editor':[1260,790,2],
  'chat-images':[840,540,3], 'inline-diff':[680,206,3], 'live-astro':[1260,790,2],
  'write-highlights':[680,184,3], library:[1260,790,2], 'voice-results':[850,606,3],
  history:[878,548,3], push:[560,530,3], polish:[570,552,3], 'site-picker':[258,146,2]
}
const read = name => readFileSync(new URL('./public/'+name,import.meta.url))
const html = read('index.html').toString()
for(const [,name] of html.matchAll(/data-view="([^"]+)"/g)) assert(name in expected,'Add dimensions for '+name)
for (const folder of ['', 'paper/', 'studio/']) {
  assert(read(folder+"fold.png").length > 0)
  for(const [name,[w,h,scale]] of Object.entries(expected)){
    const bytes = read(folder+name+'.png')
    if(folder) assert(!bytes.equals(read(name+'.png')),folder+name+' duplicates Midnight')
    if(folder === "studio/") assert(!bytes.equals(read("paper/"+name+".png")),name+" duplicates Paper")
    assert.equal(bytes.subarray(0,8).toString('hex'),'89504e470d0a1a0a')
    assert.deepEqual([bytes.readUInt32BE(16),bytes.readUInt32BE(20)],[w*scale,h*scale],name+' needs a fresh native capture')
  }
}
console.log('Verified '+3*Object.keys(expected).length+' Retina screenshots')
