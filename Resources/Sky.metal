#include <metal_stdlib>
using namespace metal;
constexpr sampler smp(coord::normalized,s_address::repeat,t_address::clamp_to_edge,filter::linear,mip_filter::linear);
struct Settings {
  float4 disc; // center, radius, rotation
  float4 light; // brightness, azimuth, phase, output height
};
vertex float4 screenQuad(uint id [[vertex_id]]) {
  return float4(id==1?3.f:-1.f,id==2?3.f:-1.f,0,1);
}
fragment half4 moon(float4 pos [[position]],texture2d<float> albedo [[texture(0)]],texture2d<float> dem [[texture(1)]],constant Settings &s [[buffer(0)]]) {
    float R=s.disc.z;
    float2 p=(pos.xy-s.disc.xy)*float2(1,-1)/R;
    float r=length(p);
    if(r>1.007f)return half4(0,0,0,1);
    float2 q=float2(.98722728f*p.x-.1593182f*p.y,.1593182f*p.x+.98722728f*p.y);
    float3 sun=normalize(float3(cos(s.light.y),sin(s.light.y),s.light.z));
    float3 n=normalize(float3(q,sqrt(max(0.f,1.f-r*r))));
    float lon=atan2(n.x,n.z);
    float co=max(.001f,length(n.xz));
    float2 uv=float2(.541f+lon/(2*M_PI_F)-s.disc.w,.5f-asin(n.y)/M_PI_F);
    float lod=max(0.f,log2(612.f/(R*max(.01f,min(co,n.z)))));
    float3 geom=dem.sample(smp,uv,level(lod)).rgb*255.f-128.f;
    float height=geom.z/11.f;
    float edge=saturate((1-r+height/1737.4f*smoothstep(.985f,1.f,r))*R+.5f);
    float3 east=float3(n.z,0,-n.x)/co,south=cross(east,n);
    float3 normal=normalize(n-(1.48f/184.f)*(geom.x*east+geom.y*south));
    float tex=albedo.sample(smp,uv,level(lod+.28f)).r;
    tex+=.41f*(tex-albedo.sample(smp,uv,level(lod+2.1f)).r);
    float mu=dot(sun,n),light=dot(sun,normal);
    float shadow=smoothstep(-.045f,.065f,mu);
    if(mu<.32f && mu>-.05f){
        float2 dir=float2(dot(sun,east)/max(.15f,co),dot(sun,south)*2)/(2*M_PI_F*1737.4f);
        for(float d=2.f;d<85.f;d*=1.75f){
            float cliff=(dem.sample(smp,uv+d*dir,level(max(lod,log2(d*.10f)))).b*255.f-128.f)/11.f-height-d*d/3474.8f;
            shadow=min(shadow,smoothstep(-.025f,.018f,mu-cliff/d));
        }
    }
    float f=saturate(light)*shadow;
    float disk=pow(f,.54f)*(.89f+.11f*sqrt(2.f/max(.14f,n.z+f)));
    float grey=max(.03f,(tex-.31f)*1.32f+.315f)*(1.10f*disk+.028f);
    grey=grey>.61f ? .61f+.32f*(1.f-exp(-3.125f*(grey-.61f))) : grey;
    grey*=s.light.x*edge;
    return half4(half3(.994h,1.h,1.009h)*half(grey),1);
}
struct Grain {float4 pos;float4 optics;float4 shape;};
struct Dot {float4 pos [[position]];float size [[point_size]];float power;float4 optics;float4 shape;};
vertex Dot points(const device Grain *stars [[buffer(0)]],uint id [[vertex_id]]) {
    Grain g=stars[id];
    return {float4(g.pos.xy,0,1),g.pos.z,g.pos.w,g.optics,g.shape};
}
fragment half4 star(Dot p [[stage_in]],float2 uv [[point_coord]],constant float &glow [[buffer(0)]]) {
    float2 d=(uv-.5f)*2.f;
    float r=length(d),blur=p.optics.x,flash=p.optics.y,amount=p.optics.z;
    float falloff=1.f-smoothstep(.68f,1.f,r);
    float original=1.f-smoothstep(.19f,.43f,r)+.19f*exp(-4.6f*r*r)*falloff*glow;
    float2 axis=float2(cos(p.optics.w),sin(p.optics.w));
    float2 q=float2(dot(d,axis),dot(d,float2(-axis.y,axis.x)))*.5f*p.shape.xy;
    // Each flake has a different taper and a small displaced reflective facet.
    float skew=p.shape.z, chip=p.shape.w;
    float sharp=1.f-blur;
    float2 u=q;
    u.y+=skew*sharp*.25f*abs(q.x);
    u.y*=1.f+.42f*chip*sharp*clamp(q.x,-.95f,.95f);
    float body=exp(-3.05f*dot(u,u));
    float2 v=(q-float2(.38f*chip,.32f*skew))*float2(1.2f,1.55f);
    float facet=exp(-3.3f*dot(v,v))*(.19f+.52f*flash)*sharp;
    float veil=(.025f+.12f*blur+.055f*flash)*exp(-.96f*dot(q,q))*glow;
    float dust=(body+facet+veil)*falloff;
    float value=mix(original,dust,amount)*p.power;
    float3 tint=mix(float3(1.f),float3(1.f,.969f,.907f),amount*(.23f+.72f*flash));
    return half4(half3(value*tint),1);
}
