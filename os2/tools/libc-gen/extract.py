#!/usr/bin/env python3
"""Extract constant values / struct sizes / field offsets from kLIBC headers.
Usage: extract.py  NAME [NAME...]  ;  'sizeof:struct stat'  'offsetof:struct stat:st_size'
Prints NAME=value lines."""
import subprocess, sys, re, os
FLAGS=open('/tmp/kl/flags').read().split()
HDRS='''sys/types.h sys/stat.h errno.h fcntl.h unistd.h signal.h time.h dirent.h pwd.h
sys/socket.h netinet/in.h netinet/tcp.h netdb.h sys/time.h sys/resource.h sys/utsname.h sys/select.h
sys/uio.h sys/wait.h termios.h locale.h stddef.h limits.h sys/statvfs.h sys/ioctl.h sys/un.h
stdio.h stdlib.h dlfcn.h sys/mman.h poll.h grp.h sys/times.h utime.h sys/ttycom.h'''.split()
def run(items):
    items=list(items); missing=[]
    while True:
        try:
            out=_run(items)
            for m in missing: out[m]=None
            return out
        except BadItems as e:
            for i in sorted(e.idx, reverse=True):
                missing.append(items.pop(i))
class BadItems(Exception):
    def __init__(s, idx): s.idx=idx
def _run(items):
    src=[]
    for h in HDRS:
        src.append('#if __has_include(<%s>)\n#include <%s>\n#endif'%(h,h))
    src.append('#include "/home/claude/pthread-os2/src/pthread.h"')
    keys=[]
    for i,it in enumerate(items):
        if it.startswith('sizeof:'):
            e='sizeof(%s)'%it[7:]
        elif it.startswith('alignof:'):
            e='__alignof__(%s)'%it[8:]
        elif it.startswith('offsetof:'):
            _,t,f=it.split(':'); e='offsetof(%s,%s)'%(t,f)
        else:
            e='(long long)(%s)'%it
        src.append('long long v%d = %s;'%(i,e)); keys.append(it)
    open('/tmp/kl/x.c','w').write('\n'.join(src)+'\n')
    r=subprocess.run(['gcc']+FLAGS+['-S','/tmp/kl/x.c','-o','/tmp/kl/x.s'],capture_output=True,text=True)
    if r.returncode:
        bad=set(int(x) for x in re.findall(r'long long v(\d+) =', '\n'.join(l for l in open('/tmp/kl/x.c').read().split('\n') if False)))
        lines=open('/tmp/kl/x.c').read().split('\n')
        for ln in re.findall(r'x\.c:(\d+):\d+: error', r.stderr):
            m=re.match(r'long long v(\d+) =', lines[int(ln)-1])
            if m: bad.add(int(m.group(1)))
        if not bad:
            print(r.stderr[-3000:],file=sys.stderr); sys.exit(1)
        raise BadItems(bad)
    s=open('/tmp/kl/x.s').read()
    out={}
    for i,k in enumerate(keys):
        m=re.search(r'^v%d:\n\t\.long\t(-?\d+)\n\t\.long\t(-?\d+)'%i,s,re.M)
        if not m:
            assert re.search(r'^v%d:\n\t\.zero\t8'%i,s,re.M), k
            out[k]=0; continue
        lo,hi=int(m.group(1))&0xffffffff,int(m.group(2))&0xffffffff
        v=(hi<<32)|lo
        if v>=1<<63: v-=1<<64
        out[k]=v
    return out
if __name__=='__main__':
    for k,v in run(sys.argv[1:]).items(): print('%s=%s'%(k,v))
