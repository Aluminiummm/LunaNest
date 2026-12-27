#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <ImageIO/ImageIO.h>
static CGImageRef load(NSString *file){
 NSString *p=[@"Originals" stringByAppendingPathComponent:file];
 CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:p],0);
 if(!src)exit(1);
 CGImageRef img=CGImageSourceCreateImageAtIndex(src,0,0); CFRelease(src);return img;
}
static uint8_t pack(float v){return (uint8_t)fminf(255,fmaxf(0,roundf(v)));}
int main(){@autoreleasepool{
 CGImageRef dem=load(@"ldem_16_uint.tif");
 int w=CGImageGetWidth(dem),h=CGImageGetHeight(dem);
 CFDataRef bytes=CGDataProviderCopyData(CGImageGetDataProvider(dem));
 const uint16_t *a=(const uint16_t *)CFDataGetBytePtr(bytes);
 NSMutableData *data=[NSMutableData dataWithLength:w*h*4];
 uint8_t *p=data.mutableBytes;
 for(int y=0;y<h;y++){
   float scale=fmax(.15,sin((y+.5)*M_PI/h));
   for(int x=0;x<w;x++){
    int i=y*w+x;
    float dx=(a[y*w+(x+1)%w]-a[y*w+(x+w-1)%w])*.0005/(3.79*scale);
    float dy=(a[i+(y<h-1?w:0)]-a[i-(y>0?w:0)])*.0005/3.79;
    p[4*i]=pack(128+dx*184);p[4*i+1]=pack(128+dy*184);p[4*i+2]=pack((a[i]*.0005-10)*11+128);p[4*i+3]=255;
   }
 }
 if(![data writeToFile:@"Resources/terrain.bin" atomically:YES])return 2;
 CGImageRef map=load(@"lroc_color_poles_8k.tif");
 w=CGImageGetWidth(map);h=CGImageGetHeight(map);
 CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 CGContextRef c=CGBitmapContextCreate(NULL,w,h,8,w*4,rgb,kCGImageAlphaNoneSkipLast|kCGBitmapByteOrder32Big);
 CGContextDrawImage(c,CGRectMake(0,0,w,h),map);
 p=CGBitmapContextGetData(c);
 for(int i=0;i<w*h;i++)p[i]=pack(.30*p[4*i]+.60*p[4*i+1]+.10*p[4*i+2]);
 if(![[NSData dataWithBytes:p length:w*h] writeToFile:@"Resources/moon.bin" atomically:YES])return 3;
}return 0;}
