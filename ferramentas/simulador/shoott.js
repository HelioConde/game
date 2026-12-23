const {chromium}=require('playwright'),fs=require('fs'),http=require('http'),path=require('path');
const [,,file,prefix,list,scale]=process.argv;(async()=>{const srv=http.createServer((q,s)=>{const f=path.join(__dirname,q.url);s.setHeader('content-type',f.endsWith('js')?'text/javascript':'text/html');s.end(fs.readFileSync(f))}).listen(0);
const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader']});const p=await b.newPage({viewport:{width:1280,height:720},deviceScaleFactor:+(scale||1)});p.on('pageerror',e=>console.log(''+e));
await p.goto(`http://127.0.0.1:${srv.address().port}/viewt.html`);await p.waitForFunction('window.ready');const fr=JSON.parse(fs.readFileSync(file));
const idx=list==='all'?fr.map((_,i)=>i):list.split(',').map(Number);for(const i of idx){if(!fr[i])continue;await p.evaluate(f=>show(f),fr[i]);await p.screenshot({omitBackground:true,path:`${prefix}${String(i).padStart(4,'0')}.${list==='all'?'jpg':'png'}`,...(list==='all'?{type:'jpeg',quality:88}:{})})}
await b.close();srv.close()})()
