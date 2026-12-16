// --juego also requires the game to move by itself and to answer the arrow keys. It does NOT judge rules, shapes or looks.
const p=require('puppeteer-core'),path=require('path'),fs=require('fs');
let a=process.argv.slice(2);const game=a.includes('--juego');a=a.filter(x=>x!=='--juego');
if(!a.length)a=fs.readdirSync('.').filter(f=>f.endsWith('.html'));
if(!a.length){console.log('FAIL: there is no .html file in this folder');process.exit(1)}
const w=ms=>new Promise(r=>setTimeout(r,ms));let cur='',b;
setTimeout(()=>{console.log(`FAIL ${cur}: the page froze (probably an infinite loop)`);b?.process()?.kill('SIGKILL');process.exit(1)},60000*a.length);
(async()=>{let bad=0;
for(const f of a){cur=f;const why=[];
 try{b=await p.launch({executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true,protocolTimeout:20000,args:['--no-sandbox','--disable-crash-reporter','--disable-breakpad']})}
 catch(e){console.log('CHECKER ERROR, Chrome did not start: '+e.message);process.exit(125)}
 try{const g=await b.newPage();await g.setViewport({width:1000,height:900});const errs=new Map();
  const add=m=>errs.set(m,(errs.get(m)||0)+1);
  g.on('pageerror',e=>add('JavaScript error: '+String(e.stack||e.message).split('\n').slice(0,3).join(' | ').replace(/file:\/\/\S*\//g,'')));
  g.on('dialog',d=>d.dismiss().catch(()=>{}));
  await g.goto(require('url').pathToFileURL(path.resolve(f)).href,{waitUntil:'load'});await w(500);
  if(game){
   const shot=()=>g.evaluate(()=>[...document.querySelectorAll('canvas')].map(x=>x.toDataURL()).join()+document.body.innerHTML);
   const btn=await g.evaluate(()=>{const x=[...document.querySelectorAll('button')].filter(e=>e.offsetParent).find(e=>/start|jugar|iniciar|empezar|comenzar|play|nuev/i.test(e.textContent));if(x){x.click();x.blur();return 1}});
   if(!btn)await g.keyboard.press('Enter');await w(300);
   let s=await shot();await w(2500);if(s===await shot())why.push('nothing moves by itself 2.5 s after starting (pieces should fall)');
   let ok=0;for(const k of['ArrowLeft','ArrowRight','ArrowDown']){s=await shot();await g.keyboard.press(k);await w(60);if(s!==await shot())ok++}
   if(!ok)why.push('the left, right and down arrow keys do nothing');
   for(let i=0;i<4;i++){for(let j=0;j<i*2;j++)await g.keyboard.press(i%2?'ArrowLeft':'ArrowRight');await g.keyboard.press('Space');await w(250)}
  }
  await g.screenshot({path:f.replace(/\.html?$/i,'')+'.png'});
  why.unshift(...[...errs].slice(0,5).map(([m,n])=>m+(n>1?` (x${n})`:'')));
 }catch(e){why.push(/timed out/i.test(e.message)?'the page froze (probably an infinite loop)':e.message)}
 await Promise.race([b.close().catch(()=>{}),w(3000)]);b.process()?.kill('SIGKILL');
 if(why.length){bad=1;console.log(`FAIL ${f}:\n- `+why.join('\n- '))}else console.log(`OK ${f}`)}
process.exit(bad)})()
