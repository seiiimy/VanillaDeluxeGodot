// Muted, single-process campaign test on the target platform. All inputs
// come from an ephemeral pipe. The verifier writes no files on the guest.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "console.h"
#include "vd.h"

static unsigned char rom[33554432], expected_save[8192], result_save[8192];
static const char *fields[] = {"kind","turn","world","level","lives","coins","score","time","x","y"};
static int value(const char *state, int key, int *out) {
    char needle[32];
    if (key>=8) {
        state=strstr(state,"\"players\":[");
        if (!state) return 0;
        if (state[11]==']') { *out=0; return 1; }
    }
    snprintf(needle,sizeof needle,"\"%s\":",fields[key]);
    const char *found=strstr(state,needle);
    if (!found) return 0;
    char *end;
    found+=strlen(needle);
    *out=(int)strtol(found,&end,10);
    return end!=found;
}

int main(void) {
    uint32_t counts[3];
    if (fread(counts,sizeof counts,1,stdin)!=1 || counts[0]>5000000 ||
        counts[1]>counts[0] || counts[2]>counts[0] || !counts[1] || !counts[2]) return 2;
    int32_t (*keys)[4]=calloc(counts[1],sizeof *keys);
    int32_t (*ref)[11]=calloc(counts[2],sizeof *ref);
    if (!keys || !ref ||
        fread(keys,sizeof *keys,counts[1],stdin)!=counts[1] ||
        fread(ref,sizeof *ref,counts[2],stdin)!=counts[2] ||
        fread(expected_save,sizeof expected_save,1,stdin)!=1 ||
        fread(rom,sizeof rom,1,stdin)!=1) return 3;
    Console *c=console_new();
    if (!console_boot(c,rom,sizeof rom,NULL,0) || !console_start(c,0,0,1)) return 4;
    w2c_vd *v=(w2c_vd *)c;
    w2c_vd_memory(v)->data[*w2c_vd_hw_no_draw(v)]=1;
    uint32_t cursor=0, checked=0;
    int pad=0,x=-1,y=-1;
    for (uint32_t step=0;step<counts[0];step++) {
        if (cursor<counts[1] && keys[cursor][0]==step) {
            pad=keys[cursor][1]; x=keys[cursor][2]; y=keys[cursor][3]; cursor++;
        }
        if (!console_step(c,pad,x,y)) {
            fprintf(stderr,"Error at %u: %s\n",step,console_error(c));
            return 5;
        }
        if (checked>=counts[2] || ref[checked][0]!=step+1) continue;
        const char *state=console_state(c);
        if (!state) return 6;
        for (int k=0;k<10;k++) {
            int actual=0;
            if (!value(state,k,&actual) || actual!=ref[checked][k+1]) {
                fprintf(stderr,"Mismatch at step %u: %s expected %d, got %d\n",step+1,fields[k],ref[checked][k+1],actual);
                return 7;
            }
        }
        checked++;
        if (checked==1 || checked%500==0) {
            printf("%u steps, world %d, %u checkpoints matched\n",step+1,ref[checked-1][3]+1,checked);
            fflush(stdout);
        }
    }
    console_save(c,result_save);
    console_destroy(c);
    free(ref);
    free(keys);
    if (checked!=counts[2] || cursor!=counts[1] || memcmp(result_save,expected_save,sizeof result_save)) return 8;
    printf("PASS %u steps, %u checkpoints, final 8192-byte save identical\n",counts[0],checked);
    return 0;
}
