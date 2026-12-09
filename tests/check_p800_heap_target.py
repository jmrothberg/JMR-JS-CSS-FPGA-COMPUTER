"""Compare the next P800 heap boundary values on the software model and RTL."""
from check_vm import compare


if __name__ == '__main__':
    fields = ','.join('f%d:%d' % (i, i) for i in range(64))
    compare('var obj={' + fields + '};' + """
var other={last:71}, kept=obj, keys=Object.keys(obj);
var a=[], b=[], alias=a;
for(var i=0;i<1024;i++){a.push(i);b.push(1023-i);}
var firstHigh=alias[255], last=alias[1023], neighbor=b[1023];
alias.length=255;a.push(35);
var resized=alias[255], originalField=kept.f63, neighborField=other.last, count=keys.length;
""", dict(firstHigh=255,last=1023,neighbor=0,resized=35,originalField=63,neighborField=71,count=64))
