"""Rebuild DVOR's original 128² lacquer/zinc microfinish (no source asset).

Only Python's standard library. Toroidally filtered white noise: R/G are
encoded surface slopes, B is powder-coat roughness, A is fine brushed-zinc
roughness. Alpha is data, never opacity. Byte-stable explicit PNG/CRC layout.
"""
from pathlib import Path
import random, struct, zlib, binascii

N=128
rnd=random.Random(778_1705)
base=[[rnd.uniform(-1,1) for _ in range(N)] for _ in range(N)]

def sample(x,y):
    return base[y%N][x%N]

def dome(x,y):
    return (4*sample(x,y)+2*(sample(x-1,y)+sample(x+1,y)+sample(x,y-1)+sample(x,y+1))+sum(sample(x+i,y+j) for i in (-1,1) for j in (-1,1)))/16

def byte(v):return max(0,min(255,round(v)))
rows=bytearray()
for y in range(N):
    rows.append(0)
    for x in range(N):
        n=dome(x,y);dx=(dome(x+1,y)-dome(x-1,y))*.72;dy=(dome(x,y+1)-dome(x,y-1))*.72
        steel=sum(sample(x+i,y) for i in range(-6,7))/13
        rows.extend((byte(127.5-105*dx),byte(127.5-105*dy),byte(212+48*n+10*sample(x,y)),byte(215+62*steel+12*sample(x,y))))

def chunk(tag,payload):
    return struct.pack('>I',len(payload))+tag+payload+struct.pack('>I',binascii.crc32(tag+payload)&0xffffffff)

result=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',N,N,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(bytes(rows),9))+chunk(b'IEND',b'')
if __name__=='__main__':
    out=Path(__file__).resolve().parents[1]/'assets/hall/locker_finish.png';out.write_bytes(result)
