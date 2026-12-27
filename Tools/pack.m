#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
static CGImageRef load(NSString *p){
 CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:p],0);
 CGImageRef img=CGImageSourceCreateImageAtIndex(src,0,0);CFRelease(src);return img;
}
static void writeMap(CGImageRef img,BOOL png,NSString *key) {
 NSMutableData *data=[NSMutableData data];
 CGImageDestinationRef dst=CGImageDestinationCreateWithData((__bridge CFMutableDataRef)data,png?CFSTR("public.png"):CFSTR("public.jpeg"),1,0);
 CGImageDestinationAddImage(dst,img,(__bridge CFDictionaryRef)@{(id)kCGImageDestinationLossyCompressionQuality:@.96});
 if(!CGImageDestinationFinalize(dst))exit(2);
 CFRelease(dst);
 NSString *js=[NSString stringWithFormat:@"window.%@='data:image/%@;base64,%@';",key,png?@"png":@"jpeg",[data base64EncodedStringWithOptions:0]];
 [js writeToFile:[NSString stringWithFormat:@"Wallpapers/Realtime/%@.js",key] atomically:YES encoding:NSASCIIStringEncoding error:0];
}
static uint8_t pack(float v){return (uint8_t)fminf(255,fmaxf(0,roundf(v)));}
int main(){@autoreleasepool{
 CGImageRef dem=load(@"Originals/ldem_16_uint.tif");
 int w=CGImageGetWidth(dem),h=CGImageGetHeight(dem);
 CFDataRef bytes=CGDataProviderCopyData(CGImageGetDataProvider(dem));
 const uint16_t *a=(const uint16_t *)CFDataGetBytePtr(bytes);
 CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 CGContextRef ctx=CGBitmapContextCreate(NULL,w,h,8,w*4,rgb,kCGImageAlphaNoneSkipLast|kCGBitmapByteOrder32Big);
 uint8_t *p=CGBitmapContextGetData(ctx);
 for(int y=0;y<h;y++){
   float scale=fmax(.15,sin((y+.5)*M_PI/h));
   for(int x=0;x<w;x++){
    int i=y*w+x;
    float dx=(a[y*w+(x+1)%w]-a[y*w+(x+w-1)%w])*.0005/(3.79*scale);
    float dy=(a[i+(y<h-1?w:0)]-a[i-(y>0?w:0)])*.0005/3.79;
    p[4*i]=pack(128+dx*184);p[4*i+1]=pack(128+dy*184);p[4*i+2]=pack((a[i]*.0005-10)*11+128);
   }
 }
 CGImageRef terrain=CGBitmapContextCreateImage(ctx);
 writeMap(terrain,YES,@"terrainMap");
 writeMap(load(@"Originals/lroc_color_poles_8k.tif"),NO,@"lunarMap");
}return 0;}
