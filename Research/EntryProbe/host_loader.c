/* macOS arm64 host validation only. Loads the self-authored, normally signed fixture. */
#include <dlfcn.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <errno.h>
int main(int argc,char **argv) {
    if (argc!=3) return 2;
    char *tail; errno=0; unsigned long long off=strtoull(argv[2],&tail,10);
    if (errno || *tail || !off) return 2;
    void *h=dlopen(argv[1],RTLD_NOW|RTLD_LOCAL);
    if (!h) { fprintf(stderr,"dlopen: %s\n",dlerror()); return 3; }
    void *s=dlsym(h,"pl_fixture_marker"); Dl_info d;
    if (!s || !dladdr(s,&d) || !d.dli_fbase) return 4;
    char a[PATH_MAX],b[PATH_MAX];
    if (!realpath(argv[1],a)||!realpath(d.dli_fname,b)||strcmp(a,b)) return 4;
    const struct mach_header_64 *m=d.dli_fbase;
    if (m->magic!=MH_MAGIC_64||m->filetype!=MH_DYLIB||m->sizeofcmds>1048576||m->ncmds>4096) return 5;
    const unsigned char *p=(const unsigned char*)(m+1), *end=p+m->sizeofcmds;
    int ok=0;
    for (uint32_t i=0;i<m->ncmds;i++) {
        if ((size_t)(end-p)<sizeof(struct load_command)) return 5;
        const struct load_command *lc=(const void*)p;
        if (lc->cmdsize<8||lc->cmdsize>(size_t)(end-p)) return 5;
        if(lc->cmd==LC_SEGMENT_64&&lc->cmdsize>=sizeof(struct segment_command_64)) {
            const struct segment_command_64 *g=(const void*)p;
            if(!strncmp(g->segname,"__TEXT",16)&&!g->fileoff&&(g->initprot&4)&&off>=sizeof(*m)+m->sizeofcmds&&off<g->filesize&&off<g->vmsize&&off%4==0) ok=1;
        }
        p+=lc->cmdsize;
    }
    if(p!=end||!ok) return 5;
    typedef int(*entry)(int,char**);
    entry f=(entry)((uintptr_t)m+off);
    for (int n=1;n<5;n++) if(f(n,NULL)!=((n^0x35)+7)) return 6;
    puts("PASS: converted executable entry called with four challenges (macOS arm64 only)");
    return 0;
}
