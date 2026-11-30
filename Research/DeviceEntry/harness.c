/* Self-authored R3 fixture only. No third-party guest loading. */
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include "entry_offset.h"
__attribute__((visibility("default"))) int pl_r3_probe(const char *fixture) {
    if (!fixture) return 2;
    void *h=dlopen(fixture,RTLD_NOW|RTLD_LOCAL);
    if (!h) return 3;
    int result=4;
    void *s=dlsym(h,"pl_fixture_marker"); Dl_info d;
    if (!s || !dladdr(s,&d) || !d.dli_fbase) goto done;
    char a[PATH_MAX],b[PATH_MAX];
    if (!realpath(fixture,a)||!realpath(d.dli_fname,b)||strcmp(a,b)) goto done;
    if (((int(*)(void))s)()!=0x504c) goto done;
    const struct mach_header_64 *m=d.dli_fbase;
    const uint64_t off=PL_ENTRY_OFFSET;
    result=5;
    if (m->magic!=MH_MAGIC_64||m->filetype!=MH_DYLIB||m->sizeofcmds>1048576||m->ncmds>4096) goto done;
    const unsigned char *p=(const unsigned char*)(m+1), *end=p+m->sizeofcmds;
    int ok=0;
    for (uint32_t i=0;i<m->ncmds;i++) {
        if ((size_t)(end-p)<sizeof(struct load_command)) goto done;
        const struct load_command *lc=(const void*)p;
        if (lc->cmdsize<8||lc->cmdsize>(size_t)(end-p)) goto done;
        if(lc->cmd==LC_SEGMENT_64&&lc->cmdsize>=sizeof(struct segment_command_64)) {
            const struct segment_command_64 *g=(const void*)p;
            if(!strncmp(g->segname,"__TEXT",16)&&!g->fileoff&&(g->initprot&4)&&off>=sizeof(*m)+m->sizeofcmds&&off<g->filesize&&off<g->vmsize&&off%4==0) ok=1;
        }
        p+=lc->cmdsize;
    }
    if(p!=end||!ok) goto done;
    typedef int(*entry)(int,char**);
    entry f=(entry)((uintptr_t)m+off);
    result=6;
    for (int n=1;n<5;n++) if(f(n,NULL)!=((n^0x35)+7)) goto done;
    result=0;
done:
    dlclose(h);
    return result;
}
