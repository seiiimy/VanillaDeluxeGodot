#include "console.h"
#include <stdio.h>
#ifdef VD_SAMPLE_RENDER
#include "vd.h"
#endif
#include <stdlib.h>
static unsigned char rom[33554432], screen[256*384*4];
int main(void){
#ifdef VD_SAMPLE_RENDER
    const int counts[]={1,1,1,1,1,1,1,1};
#else
    const int counts[]={9,10,10,11,11,12,11,12};
#endif
    if(fread(rom,1,sizeof rom,stdin)!=sizeof rom)return 1;
    for(int w=0;w<8;w++)for(int n=0;n<counts[w];n++){
        Console *g=console_new();
        if(!console_boot(g,rom,sizeof rom,NULL,0)||!console_start(g,0,0,1)||!console_check_course(g,w,n))return 2;
        int frames=0;
        for(int i=0;i<760;i++){
            int a=(i>=130&&i<=140)||(i>=200&&i<=211)||(i>=365&&i<=385)||(i>=700&&i<=727);
#ifdef VD_SAMPLE_RENDER
            // For slow ARM translation keep the same 554-step lead-in, first
            // visible frame and final two frames. Every game tick mixes sound.
            if(i>=555){
                w2c_vd *v=(w2c_vd*)g;
                w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)]=i<758;
            }
#endif
            if(!console_step(g,a|(i>=300?16:0),-1,-1))return 3;
            const int16_t *buf;
            frames+=console_audio(g,&buf);
        }
        console_image(g,screen);
        printf("%d %d %d %s\n",w+1,n,frames,console_state(g));
        if(fwrite(screen,1,sizeof screen,stdout)!=sizeof screen)return 4;
        fflush(stdout);
        console_destroy(g);
    }
    return 0;
}
