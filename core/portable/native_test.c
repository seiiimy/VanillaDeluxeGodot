// No Godot, window, sound device, or save writes. Exercise the same native
// console and generated objects included in the GDExtension.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "console.h"
#ifdef VD_SAMPLE_RENDER
#include "vd.h"
// A native ARM instruction interpreter is slow. For this optional test,
// run every tick and mix every sample but only rasterize selected frames.
static void render(Console *c, int draw) {
    w2c_vd *v=(w2c_vd*)c;
    w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)] = !draw;
}
#endif
static unsigned char rom[33554432], save[8192], check[8192], rgba[256*384*4];
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    FILE *fp = fopen(argv[1], "rb");
    if (!fp || fread(rom,1,sizeof rom,fp) != sizeof rom || fgetc(fp)!=EOF) return 3;
    fclose(fp);
    Console *c = console_new();
    if (!console_boot(c,rom,sizeof rom,NULL,0) || !console_start(c,0,0,1)) {
        fprintf(stderr,"Boot failed: %s\n",console_error(c));
        return 4;
    }
    int total=0,peak=0;
    for(int i=0;i<800;i++) {
#ifdef VD_SAMPLE_RENDER
        render(c,i==119 || i==399 || i==599 || i>=798);
#endif
        int a = (i>=130 && i<=140) || (i>=200 && i<=211) ||
                (i>=365 && i<=385) || (i>=700 && i<=727);
        if (!console_step(c,a|(i>=300 ? 16 : 0),-1,-1)) {
            fprintf(stderr,"Frame %d: %s\n",i,console_error(c));
            return 5;
        }
        const int16_t *samples;
        int count=console_audio(c,&samples);
        total+=count;
        for (int j=0;j<count*2;j++) if(abs(samples[j])>peak) peak=abs(samples[j]);
    }
    console_image(c,rgba);
    const char *state=console_state(c);
    if (!state || !strstr(state,"\"kind\":3,") || !strstr(state,"\"x\":1212400,") ||
        !strstr(state,"\"time\":1624416,") || total!=437503 || peak!=26493) {
        fprintf(stderr,"Mismatch: %s (%d samples)\n",state?state:console_error(c),total);
        return 6;
    }
    console_save(c,save);
    console_destroy(c);
    c=console_new();
    if (!console_boot(c,rom,sizeof rom,save,sizeof save)) return 7;
    console_save(c,check);
    if (memcmp(save,check,sizeof save) || !console_start(c,0,17,0)) return 8;
#ifdef VD_SAMPLE_RENDER
    render(c,0);
#endif
    for(int i=0;i<120;i++) if(!console_step(c,0,-1,-1)) return 9;
    state=console_state(c);
    if (!state || !strstr(state,"\"kind\":9,") || !strstr(state,"\"character\":1,")) return 10;
    console_destroy(c);
    fprintf(stderr,"PASS 800 steps, %d audio frames, peak %d, save reload and Luigi\n",total,peak);
    return fwrite(rgba,1,sizeof rgba,stdout)==sizeof rgba ? 0 : 11;
}
