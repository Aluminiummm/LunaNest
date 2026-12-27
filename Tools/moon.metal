#include <metal_stdlib>
using namespace metal;
constexpr sampler smp(coord::normalized, s_address::repeat,t_address::clamp_to_edge,filter::linear,mip_filter::linear);
float alt(texture2d<float> t,float2 uv,float l) {
    return (t.sample(smp,uv,level(l)).r*32.7675f-10.f);
}
kernel void moon(texture2d<float> albedo [[texture(0)]],texture2d<float> dem [[texture(1)]],texture2d<float,access::write> out [[texture(2)]],constant float &t [[buffer(0)]],uint2 gid [[thread_position_in_grid]]) {
    float2 size=float2(out.get_width(),out.get_height());
    float R=size.y*.59f;
    float2 p=(float2(gid)+.5f-float2(size.x-.485f*R,size.y*.535f))*float2(1,-1)/R;
    float r=length(p);
    float3 bg=float3(.001f,.002f,.004f);
    if(r>1.006f){out.write(float4(bg,1),gid);return;}
    float a=-.16f;
    float2 q=float2(cos(a)*p.x+sin(a)*p.y,cos(a)*p.y-sin(a)*p.x);
    float3 sun=normalize(float3(-.50f,.75f,.49f));
    float3 n=normalize(float3(q,sqrt(max(0.f,1.f-r*r))));
    float lon=atan2(n.x,n.z);
    float co=max(.001f,length(n.xz));
    float2 uv=float2(.5f+lon/(2*M_PI_F)+.041f-t,.5f-asin(n.y)/M_PI_F);
    float lod=max(0.f,log2(.48f/max(.01f,min(co,n.z))));
    float height=alt(dem,uv,lod);
    float edge=saturate((1-r+height/1737.4f*smoothstep(.985f,1.f,r))*R+.5f);
    float2 du=float2(1.f/5760.f,0),dv=float2(0,1.f/2880.f);
    float dx=(alt(dem,uv+du*.68f,lod)-alt(dem,uv-du*.68f,lod))/(2.578f*max(.15f,co));
    float dy=(alt(dem,uv+dv*.68f,lod)-alt(dem,uv-dv*.68f,lod))/2.578f;
    float3 east=float3(cos(lon),0,-sin(lon)),south=cross(east,n);
    float3 normal=normalize(n-1.48f*(dx*east+dy*south));
    float3 tex=albedo.sample(smp,uv,level(max(0.f,lod+.28f))).rgb;
    float3 soft=albedo.sample(smp,uv,level(lod+2.1f)).rgb;
    tex=tex+.41f*(tex-soft);
    float y=dot(tex,float3(.3,.6,.1));
    float3 c=mix(float3(y),tex,.51f)*float3(.983f,1.f,1.028f);
    float mu=dot(sun,n),light=dot(sun,normal);
    float shadow=smoothstep(-.045f,.065f,mu);
    if(mu<.32f && mu>-.05f){
        float2 dir=float2(dot(sun,east)/max(.15f,co),dot(sun,south)*2)/(2*M_PI_F*1737.4f);
        for(float d=2.f;d<85.f;d*=1.75f){
            float cliff=alt(dem,uv+d*dir,max(lod,log2(d*.10f)))-height-d*d/3474.8f;
            shadow=min(shadow,smoothstep(-.025f,.018f,mu-cliff/d));
        }
    }
    float f=saturate(light)*shadow;
    float disk=pow(f,.54f)*(.89f+.11f*sqrt(2.f/max(.14f,n.z+f)));
    float3 rgb=(c-.31f)*1.32f+.315f;
    rgb=max(rgb,.03f)*(1.10f*disk+.029f*float3(.75f,.89f,1.15f));
    rgb=mix(rgb,1.f-.12f*exp(-(rgb-.88f)/.12f),step(.88f,rgb));
    out.write(float4(mix(bg,rgb,edge),1),gid);
}
