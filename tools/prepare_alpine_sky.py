import math
import os
import subprocess
import sys

import numpy as np

try:
    import bpy
except ImportError:
    bpy = None

SUN = np.array([-0.85, -0.53, 0.32])
SUN /= np.linalg.norm(SUN)

SOURCE = r"""
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <dispatch/dispatch.h>
typedef float F;
static F hs(int x,int y,int z,int s){unsigned v=(unsigned)x*374761393u+(unsigned)y*668265263u+(unsigned)z*2147483647u+(unsigned)s*1274126177u;v=(v^(v>>13))*1274126177u;v^=v>>16;v*=2246822519u;v^=v>>13;return (v&0xFFFFFF)/16777215.f;}
static F fade(F t){return t*t*t*(t*(t*6-15)+10);}
static F clampf(F v,F a,F b){return v<a?a:v>b?b:v;}
static F sm(F a,F b,F v){F t=clampf((v-a)/(b-a),0,1);return t*t*(3-2*t);}
static F grad(int x,int y,int z,int s,F a,F b,F c){int h=(int)(hs(x,y,z,s)*15.99f);F u=h<8?a:b,v=h<4?b:(h==12||h==14?a:c);return ((h&1)?-u:u)+((h&2)?-v:v);}
static F perlin(F x,F y,F z,int P,int s){int X=floorf(x),Y=floorf(y),Z=floorf(z);F a=x-X,b=y-Y,c=z-Z,u=fade(a),v=fade(b),w=fade(c);
#define W(i) (((i)%P+P)%P)
#define G(i,j,k) grad(W(X+i),W(Y+j),W(Z+k),s,a-i,b-j,c-k)
#define L(p,q,t) ((p)+((q)-(p))*(t))
 return L(L(L(G(0,0,0),G(1,0,0),u),L(G(0,1,0),G(1,1,0),u),v),L(L(G(0,0,1),G(1,0,1),u),L(G(0,1,1),G(1,1,1),u),v),w);}
int main(int c,char**v){int WD=atoi(v[1]),HT=WD/4;
 F*O=malloc(WD*HT*4);
 dispatch_apply(HT,DISPATCH_APPLY_AUTO,^(size_t r){for(int i=0;i<WD;i++){F el=(1-(r+.5f)/HT)*M_PI/2,az=((i+.5f)/WD-.5f)*2*M_PI;F dx=sinf(az)*cosf(el),dy=cosf(az)*cosf(el),dz=sinf(el);
  F ci=0;if(dz>.02f){for(int q=0;q<2;q++){F t=(q?7200:10500)/dz,x=dx*t,y=dy*t;F a=q?.95f:.50f,u=(x*cosf(a)+y*sinf(a)),w=(-x*sinf(a)+y*cosf(a));F wx=perlin(u/15000,w/15000,1+q*9,64,91)*5600,wy=perlin(u/8000,w/8000,2+q*9,64,93)*2400;F p=0,m=.5f,f=1;for(int k=0;k<8;k++){p+=perlin((u+wx)/(q?10500:17000)*f,(w+wy)/(q?1900:2500)*f,3+k+q*11,1<<16,95+k)*m;m*=.56f;f*=2.03f;}
   F mask=sm(q?.0f:-.22f,q?.42f:.34f,perlin(x/(q?17000:24000)+.3f,y/(q?17000:24000)+q*3.3f,5,64,97));F c1=sm(.0f,.62f,p+(q?.10f:.18f));c1=powf(c1,1.25f)*mask*sm(.025f,.16f,dz)*(q?.75f:.95f);ci=ci+c1*(1-ci);}}
  O[r*WD+i]=ci;
 }});
 FILE*f=fopen("clouds.f32","wb");fwrite(O,4,WD*HT,f);fclose(f);return 0;}
"""


def air(work):
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    sys.argv = sys.argv[:sys.argv.index("--")] + ["--", work, "16"]
    import prepare_alpine_trees as plants
    scene = plants.setup()
    scene.render.film_transparent = False
    tree = scene.world.node_tree
    dome, ground = tree.nodes.new("ShaderNodeTexSky"), tree.nodes["Background"]
    dome.sky_type, dome.sun_disc, dome.altitude = "MULTIPLE_SCATTERING", False, 1800
    dome.sun_elevation, dome.sun_rotation = math.asin(SUN[2]), math.atan2(SUN[0], SUN[1])
    for joint in list(ground.inputs["Strength"].links) + list(ground.inputs["Color"].links):
        tree.links.remove(joint)
    tree.links.new(dome.outputs[0], ground.inputs["Color"])
    ground.inputs["Strength"].default_value = 0.11
    eye = bpy.data.cameras.new("sky")
    eye.type, eye.panorama_type = "PANO", "EQUIRECTANGULAR"
    camera = bpy.data.objects.new("sky", eye)
    camera.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.resolution_x, scene.render.resolution_y = 2048, 1024
    scene.render.filepath = f"{work}/air.exr"
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(f"{work}/air.exr")
    data = np.empty(2048 * 1024 * 4, np.float32)
    image.pixels.foreach_get(data)
    np.save(f"{work}/air.npy", data.reshape(1024, 2048, 4)[::-1])


def compose(work, wide=4096):
    from scipy import ndimage
    half = wide // 4
    dome = np.load(f"{work}/air.npy")[..., :3]
    dome = np.stack([ndimage.zoom(dome[..., k], wide / 2048, order=1, mode="nearest", grid_mode=True) for k in range(3)], -1)[:half]
    wisps = np.clip(np.fromfile(f"{work}/clouds.f32", "<f4").reshape(half, wide, 1), 0, 1)
    horizon = dome[-8:].mean(0, keepdims=True) * 0.45
    rise = (1 - (np.arange(half) + 0.5) / half) * np.pi / 2
    turn = ((np.arange(wide) + 0.5) / wide - 0.5) * 2 * np.pi
    toward = np.cos(rise)[:, None] * (np.sin(turn) * SUN[0] + np.cos(turn) * SUN[1]) + np.sin(rise)[:, None] * SUN[2]
    lift = np.clip(rise / np.radians(24), 0, 1)[:, None, None]
    base = dome * 1.32 * np.array([1.04, 1.04, 1.0]) * (0.78 + 0.22 * lift * lift * (3 - 2 * lift))
    near = np.clip(toward, 0, 1)[..., None]
    low = np.exp(-rise / np.radians(13))[:, None, None]
    base = base + np.array([0.52, 0.32, 0.17]) * low * (0.22 + 0.78 * near ** 2)
    veil = np.array([2.05, 1.84, 1.70]) * (0.78 + 0.22 * low) + np.array([0.75, 0.50, 0.28]) * near ** 5
    base = base + (veil - base) * wisps * 0.72
    glow = np.exp((toward - 1) * 4200) * 14 + np.exp((toward - 1) * 240) * 1.1 + np.exp((toward - 1) * 14) * 0.20
    above = base + glow[..., None] * np.array([1.0, 0.88, 0.70])
    fade = np.clip(np.arange(half) / half * 14, 0, 1)[:, None, None]
    below = np.broadcast_to(horizon * 0.8 * (1 - fade) + np.array([0.075, 0.092, 0.052]) * fade, (half, wide, 3))
    return np.vstack([above, below]).astype(np.float32)


def write(path, image):
    tall, wide, _ = image.shape
    peak = np.maximum(image.max(-1), 1e-9)
    power = np.floor(np.log2(peak)) + 1
    pixels = np.zeros((tall, wide, 4), np.uint8)
    pixels[..., :3] = np.clip(image * np.exp2(8 - power)[..., None], 0, 255)
    pixels[..., 3] = np.clip(power + 128, 0, 255)
    out = bytearray(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (tall, wide))
    for row in range(tall):
        out += bytes([2, 2, wide >> 8, wide & 255])
        for channel in range(4):
            line = pixels[row, :, channel]
            starts = np.concatenate([[0], np.flatnonzero(np.diff(line)) + 1])
            loose = []

            def flush():
                for index in range(0, len(loose), 128):
                    part = loose[index:index + 128]
                    out.append(len(part))
                    out.extend(part)
                loose.clear()
            for start, count in zip(starts.tolist(), np.diff(np.concatenate([starts, [wide]])).tolist()):
                value = int(line[start])
                if count < 4:
                    loose.extend([value] * count)
                    continue
                flush()
                while count > 0:
                    size = min(count, 127)
                    out.append(128 + size)
                    out.append(value)
                    count -= size
            flush()
    open(path, "wb").write(out)


if __name__ == "__main__":
    if bpy:
        air(sys.argv[sys.argv.index("--") + 1])
    else:
        work, target = sys.argv[1:3]
        open(f"{work}/sky.c", "w").write(SOURCE)
        subprocess.run(["/usr/bin/clang", "-O3", "-ffast-math", "-fblocks", "-o", "sky", "sky.c"], cwd=work, check=True)
        subprocess.run(["./sky", "4096"], cwd=work, check=True)
        full = np.minimum(compose(work), 18)
        os.makedirs(f"{target}/alpine_morning.skybox", exist_ok=True)
        write(f"{target}/alpine_morning.skybox/alpine_morning.hdr", full.reshape(512, 4, 1024, 4, 3).mean((1, 3)))
        from PIL import Image
        dome = full[:1024]
        dome = dome / (1 + dome.max(-1, keepdims=True) * 0.25) / 2
        dome = np.where(dome <= 0.0031308, dome * 12.92, 1.055 * np.clip(dome, 1e-6, 1) ** (1 / 2.4) - 0.055) * 255
        dome = np.clip(dome + np.random.default_rng(1).random(dome.shape), 0, 255).astype(np.uint8)
        for half in range(2):
            Image.fromarray(dome[:, half * 2048:(half + 1) * 2048]).save(f"{work}/sky_{half}.png")
            subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "86", f"{work}/sky_{half}.png", "--out", f"{target}/alpine_sky_{half}.heic"], check=True, stdout=subprocess.DEVNULL)
        np.save(f"{work}/sky_small.npy", np.minimum(full[512:1024], 4).reshape(256, 2, 2048, 2, 3).mean((1, 3)))
        os.remove(f"{work}/clouds.f32")
