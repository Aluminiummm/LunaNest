'use strict';
(() => {
const canvas=document.getElementById('sky');
const config={rotation:25,stars:100,drift:10,react:false,brightness:100};
let gl,moon,points,turn,buffer,ready=false,paused=false,angle=0,prev=0,carry=0;
let listening=false,bass=0,level=0,lastAudio=-1000;
const stars=[],data=new Float32Array(4096*4);
const focal=1080/Math.tan(Math.PI/8);
const diskVS=`#version 300 es
void main(){
  vec2 p=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
  gl_Position=vec4(p*2.-1.,0.,1.);
}`;
const diskFS=`#version 300 es
precision highp float;
precision highp sampler2D;
uniform sampler2D relief;
uniform sampler2D albedo;
uniform float angle;
out vec4 frag;
const float pi=3.14159265359;
void main(){
  vec2 p=(gl_FragCoord.xy-vec2(3221.916,1004.4))/1274.4;
  float r=length(p);
  if(r>1.007){frag=vec4(0.,0.,0.,1.);return;}
  vec2 q=mat2(.98722728,.1593182,-.1593182,.98722728)*p;
  vec3 sun=normalize(vec3(-.50,.75,.49));
  vec3 n=normalize(vec3(q,sqrt(max(0.,1.-r*r))));
  float lon=atan(n.x,n.z);
  float co=max(.001,length(n.xz));
  vec2 uv=vec2(.541+lon/(2.*pi)-angle,.5-asin(n.y)/pi);
  float lod=max(0.,log2(.48/max(.01,min(co,n.z))));
  vec3 geom=textureLod(relief,uv,lod).rgb*255.-128.;
  float height=geom.z/11.;
  float edge=clamp((1.-r+height/1737.4*smoothstep(.985,1.,r))*1274.4+.5,0.,1.);
  vec3 east=vec3(n.z,0.,-n.x)/co,south=cross(east,n);
  vec3 normal=normalize(n-(1.48/184.)*(geom.x*east+geom.y*south));
  vec3 tex=textureLod(albedo,uv,lod+.28).rgb;
  vec3 soft=textureLod(albedo,uv,lod+2.1).rgb;
  tex+=.41*(tex-soft);
  float y=dot(tex,vec3(.3,.6,.1));
  vec3 c=mix(vec3(y),tex,.51)*vec3(.983,1.,1.028);
  float mu=dot(sun,n),light=dot(sun,normal);
  float shadow=smoothstep(-.045,.065,mu);
  if(mu<.32 && mu>-.05){
    vec2 dir=vec2(dot(sun,east)/max(.15,co),dot(sun,south)*2.)/(2.*pi*1737.4);
    for(float d=2.;d<85.;d*=1.75){
       float cliff=(textureLod(relief,uv+d*dir,max(lod,log2(d*.1))).b*255.-128.)/11.-height-d*d/3474.8;
       shadow=min(shadow,smoothstep(-.025,.018,mu-cliff/d));
    }
  }
  float f=max(0.,light)*shadow;
  float disk=pow(f,.54)*(.89+.11*sqrt(2./max(.14,n.z+f)));
  vec3 rgb=max((c-.31)*1.32+.315,vec3(.03))*(1.10*disk+.029*vec3(.75,.89,1.15));
  rgb=mix(rgb,1.-.12*exp(-(rgb-.88)/.12),step(.88,rgb));
  frag=vec4(rgb*edge,1.);
}`;
const starVS=`#version 300 es
layout(location=0) in vec4 star;
out float luminance;
void main(){
  gl_Position=vec4(star.xy/vec2(1920.,1080.)-1.,0.,1.);
  gl_PointSize=star.z;
  luminance=star.w;
}`;
const starFS=`#version 300 es
precision highp float;
in float luminance;
out vec4 frag;
void main(){
  float r=length(gl_PointCoord-.5)*2.;
  float core=1.-smoothstep(.19,.43,r);
  float veil=.19*exp(-4.6*r*r)*(1.-smoothstep(.72,1.,r));
  frag=vec4(vec3((core+veil)*luminance),1.);
}`;
function program(a,b){
  const p=gl.createProgram();
  for(const [type,code] of [[gl.VERTEX_SHADER,a],[gl.FRAGMENT_SHADER,b]]){
    const shader=gl.createShader(type);
    gl.shaderSource(shader,code); gl.compileShader(shader);
    if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader));
    gl.attachShader(p,shader);gl.deleteShader(shader);
  }
  gl.linkProgram(p);
  if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(p));
  return p;
}
function texture(name,unit,img){
  gl.activeTexture(gl.TEXTURE0+unit);
  gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());
  gl.pixelStorei(gl.UNPACK_COLORSPACE_CONVERSION_WEBGL,gl.NONE);
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,img);
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR);
  gl.generateMipmap(gl.TEXTURE_2D);
  gl.uniform1i(gl.getUniformLocation(moon,name),unit);
}
function spawn(age){
  const a=Math.random()*Math.PI*2,r=Math.sqrt(Math.random())*1024;
  stars.push({age,x:r*Math.cos(a),y:r*Math.sin(a),size:3+Math.random()*2});
}
function seed(){
  stars.length=0;
  for(let i=0;i<Math.round(125*config.stars/100);i++)spawn(5*Math.random());
}
function draw(dt,now){
  angle=(angle+dt*config.rotation/24000)%1;
  gl.disable(gl.BLEND);gl.clear(gl.COLOR_BUFFER_BIT);
  gl.enable(gl.SCISSOR_TEST);gl.scissor(1934,0,1906,2160);
  gl.useProgram(moon);gl.uniform1f(turn,angle);gl.drawArrays(gl.TRIANGLES,0,3);
  gl.disable(gl.SCISSOR_TEST);
  const step=dt*config.drift/100;
  level+=((config.react && now-lastAudio<450 ? bass : 0)-level)*(1-Math.exp(-16*dt));
  carry+=step*250*(.1+.9*level)*config.stars/100;
  while(carry>=1){spawn(0);carry--;}
  let j=0;
  for(let i=stars.length-1;i>=0;i--){
    const s=stars[i],t=s.age+=step;
    if(t>=5){stars.splice(i,1);continue;}
    const zoom=focal/(focal-1250*(t-5*(1-Math.exp(-t/5))));
    const x=s.x*zoom+1920, y=s.y*zoom+1080;
    if(x < -50 || x>3890 || y < -50 || y>2210)continue;
    const limb=Math.hypot(x-3221.916,y-1004.4)-1277;
    if(limb<=0)continue;
    data[j++]=x;data[j++]=y;data[j++]=s.size*3.55*(1+2.1*Math.tanh((zoom-1)/2.1));
    data[j++]=Math.min(1,2*t,(5-t)*2,limb/25)*config.brightness/100;
  }
  gl.enable(gl.BLEND);gl.blendFunc(gl.ONE,gl.ONE);gl.useProgram(points);
  gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferSubData(gl.ARRAY_BUFFER,0,data,0,j);
  gl.drawArrays(gl.POINTS,0,j/4);
}
function frame(now){
  if(!ready || paused)return;
  requestAnimationFrame(frame);
  if(prev && now-prev<15)return;
  draw(prev?Math.min(.1,(now-prev)*.001):0,now);prev=now;
}
function listen(){
 if(listening || !config.react || typeof window.wallpaperRegisterAudioListener!=='function')return;
 window.wallpaperRegisterAudioListener(samples=>{
   if(!config.react || !samples?.length)return;
   const n=Math.floor(samples.length/2),band=Math.max(1,Math.floor(n/16));
   let sum=0;
   for(let i=0;i<band;i++)sum+=(samples[i]||0)+(samples[n+i]||0);
   bass=Math.min(1,Math.max(0,sum/(2*band)));lastAudio=performance.now();
 });
 listening=true;
}
window.wallpaperPropertyListener={
 applyUserProperties(props){
   const old=config.stars;
   for(const key in config)if(props[key]?.value!=null){
     const v=props[key].value;
     if(key==='react')config[key]=!!v;
     else if(Number.isFinite(+v))config[key]=Math.max(0,Math.min(300,+v));
   }
   if(old!==config.stars)seed();
   listen();
 },
 setPaused(value){
   if(paused===!!value)return;
   paused=!!value;prev=0;
   if(ready&&!paused)requestAnimationFrame(frame);
 }
};
async function init(){
  gl=canvas.getContext('webgl2',{alpha:false,antialias:false,depth:false,stencil:false});
  if(!gl)throw Error('WebGL2 unavailable');
  moon=program(diskVS,diskFS);points=program(starVS,starFS);
  turn=gl.getUniformLocation(moon,'angle');
  const maps=await Promise.all([window.lunarMap,window.terrainMap].map(async src=>{
    const img=new Image();img.src=src;await img.decode();return img;
  }));
  gl.useProgram(moon);texture('albedo',0,maps[0]);texture('relief',1,maps[1]);
  if(gl.getError()!==gl.NO_ERROR)throw Error('Map upload failed');
  buffer=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,buffer);
  gl.bufferData(gl.ARRAY_BUFFER,data.byteLength,gl.DYNAMIC_DRAW);
  gl.enableVertexAttribArray(0);gl.vertexAttribPointer(0,4,gl.FLOAT,false,0,0);
  gl.clearColor(0,0,0,1);
  seed();ready=true;prev=0;draw(0,performance.now());listen();
  canvas.style.visibility='visible';
  if(!paused)requestAnimationFrame(frame);
}
function start(){init().catch(e=>{canvas.style.visibility='hidden';console.error(e);window.renderError=String(e);});}
canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();ready=false;canvas.style.visibility='hidden';});
canvas.addEventListener('webglcontextrestored',start);
addEventListener('load',start);
})();
