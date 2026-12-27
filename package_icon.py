from pathlib import Path
from struct import pack
data=bytearray()
for name,dim in [('icp4',16),('icp5',32),('icp6',64),('ic07',128),('ic08',256),('ic09',512),('ic10',1024),('ic11',32),('ic12',64),('ic13',256),('ic14',512)]:
    retina=dim in (1024,64) or name in ('ic11','ic12','ic13','ic14')
    n=dim//2 if retina else dim
    scale='@2x' if retina else ''
    img=Path(f'build/AppIcon.iconset/icon_{n}x{n}{scale}.png').read_bytes()
    data.extend(name.encode()+pack('>I',8+len(img))+img)
Path('Resources/AppIcon.icns').write_bytes(b'icns'+pack('>I',len(data)+8)+data)
