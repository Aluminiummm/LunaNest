'use strict';
(() => {
 const video = document.querySelector('video'), canvas = document.querySelector('canvas');
 const g = canvas.getContext('2d');
 const config = {rotation:100, stars:100, drift:10, react:false};
 let paused = false, bass = 0, level = 0, lastAudio = -5000, listening = false;
 const stars = [];
 const focal = 1080 / Math.tan(Math.PI / 8);
 const sprite = document.createElement('canvas');
 sprite.width = sprite.height = 64;
 const brush = sprite.getContext('2d'), glow = brush.createRadialGradient(32,32,0,32,32,32);
 for(const [offset,a] of [[0,1],[.12,.93],[.24,.58],[.4,.21],[.66,.06],[1,0]])
   glow.addColorStop(offset,'rgba(255,255,255,'+a+')');
 brush.fillStyle = glow; brush.fillRect(0,0,64,64);
 function spawn(age) {
   const angle=Math.random()*Math.PI*2, radius=Math.sqrt(Math.random())*1024;
   stars.push({age, x:radius*Math.cos(angle), y:radius*Math.sin(angle),
     size:3+2*Math.random(), luminance:.55+.45*Math.random()});
 }
 function seed(){
   stars.length=0;
   for(let i=0;i<Math.round(125*config.stars/100);i++) spawn(5*Math.random());
 }
 function paint(){
   g.clearRect(0,0,3840,2160);
   for(const star of stars) {
     const t=star.age, distance=1250*(t-5*(1-Math.exp(-t/5)));
     const zoom=focal/(focal-distance);
     const x=star.x*zoom+1920, y=star.y*zoom+1080;
     if(x < -36 || x>3876 || y < -36 || y>2196)continue;
     if(Math.hypot(x-3221.92,y-1155.6)<1278)continue;
     const d=star.size*zoom*2.05;
     g.globalAlpha=star.luminance*Math.max(0,Math.min(1,t*2,(5-t)*2));
     g.drawImage(sprite,x-d/2,y-d/2,d,d);
   }
   g.globalAlpha=1;
 }
 function listen(){
   if(listening || !config.react || typeof window.wallpaperRegisterAudioListener!=='function')return;
   window.wallpaperRegisterAudioListener(data=>{
     if(!config.react || !data || !data.length)return;
     const n=Math.floor(data.length/2), band=Math.max(1,Math.floor(n/16));
     let sum=0;
     for(let i=0;i<band;i++)sum+=(data[i]||0)+(data[n+i]||0);
     bass=Math.min(1,Math.max(0,sum/(2*band))); lastAudio=performance.now();
   });
   listening=true;
 }
 function play(){
   if(paused) video.pause();
   else {video.playbackRate=config.rotation/100; video.play().catch(()=>{});}
 }
 window.wallpaperPropertyListener={
   applyUserProperties(props){
     for(const key in config) if(props[key] && props[key].value!=null) {
       const v=props[key].value;
       if(key==='react')config[key]=!!v;
       else if(Number.isFinite(+v))config[key]=Math.max(key==='rotation'?25:0,Math.min(300,+v));
     }
     if(props.stars){ seed();paint(); }
     video.playbackRate=config.rotation/100; listen();
   },
   setPaused(value){paused=value;play();}
 };
 let last=performance.now(), carry=0;
 function frame(now){

   if(paused){last=now;return;}
   if(now-last<22)return;
   const dt=Math.min(.1,(now-last)/1000); last=now;
   const step=dt*config.drift/100;
   level+=((config.react && now-lastAudio<450 ? bass : 0)-level)*(1-Math.exp(-16*dt));
   for(let i=stars.length-1;i>=0;i--) if((stars[i].age+=step)>=5)stars.splice(i,1);
   carry+=step*250*(.1+.9*level)*config.stars/100;
   while(carry>=1){spawn(0);carry--;}
   paint();
 }
 document.addEventListener('visibilitychange',play);
 video.addEventListener('loadedmetadata',play);
 addEventListener('load',()=>{listen();play()});
 seed();paint();listen();play();setInterval(()=>frame(performance.now()), 1000/30);
})();
