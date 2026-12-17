import sys
from pathlib import Path
from subprocess import Popen, PIPE
from zlib import crc32
import random
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from tools.a200t_update import Link, Status, packet, approved, APP, manifest, MAX_APP

class Model:
    def __init__(self):
        self.p=Popen(['build/loader_sim/Vloader'],stdin=PIPE,stdout=PIPE,text=True)
        self.in_waiting=28
        self.out=b''
    def line(self,x):
        self.p.stdin.write(x+'\n')
        self.p.stdin.flush()
        got=self.p.stdout.readline().strip()
        assert got, x[:30]
        return got
    def write(self,data):
        self.out=bytes.fromhex(self.line(data.hex()))
        return len(data)
    def read(self,n):
        assert self.out
        data,self.out=self.out[:n],self.out[n:]
        return data
    def reset(self,action='reset'):
        return Status.parse(bytes.fromhex(self.line(action)))
    def frame(self,data):
        return Status.parse(bytes.fromhex(self.line(data.hex())))

m=Model()
l=Link(m)
def attach():
    assert m.reset().op==0
    return l.request(1)
try:
    assert m.reset('unknown').flags & 8
    assert m.frame(packet(1)).op==1
    assert m.frame(packet(2,4096,1)).op==0xe2
    s=attach()
    assert s.flags==16
    for size in (0,0x1001,MAX_APP+4096,0xfffff000):
        assert m.frame(packet(2,size)).op==0xe3
    assert m.frame(packet(2,4096)[:-1]+b'!').op==0xe1
    assert m.frame(packet(2,4096)[:-3]).op==0xe0
    a=random.Random(444).randbytes(69632)
    b=random.Random(555).randbytes(4096)
    first=l.update(s,a)
    assert first.flags==19 and first.generation==1 and attach().crc==crc32(a)
    l.request(2,len(b),crc32(b))
    for off in (4096, 0x200000, 0xffffffff):
        assert m.frame(packet(3,off,crc32(b),b)).op==0xe4
    assert m.frame(packet(4,len(b),crc32(b))).op==0xe5
    l.request(3,0,crc32(b),b)
    assert attach().crc==crc32(a) # power loss before commit
    l.request(2,len(b),crc32(b)+1)
    l.request(3,0,crc32(b)+1,b)
    assert m.frame(packet(4,len(b),crc32(b)+1)).op==0xee
    second=l.update(attach(),b)
    assert second.generation==2 and second.flags==18
    assert m.reset().crc==crc32(b) and m.line('auto')=='200000'
    m.reset()
    m.reset('!200121')
    assert m.reset().crc==crc32(a) and m.line('auto')=='900000'
    m.reset()
    m.reset('!ff0007')
    assert not m.reset().flags & 2
    assert m.frame(packet(5)).op==0xe2
    print('PASS protected address ranges, CRCs, sequence, bad JEDEC, timeout, power loss, slot selection and fallback')
finally:
    m.p.stdin.close()
    assert m.p.wait()==0
