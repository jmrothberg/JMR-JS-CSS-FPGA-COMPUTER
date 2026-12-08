from check_vm import compare
from check_modern import check

floats = """
var a=new Float32Array(200);
a[137]=-1.25;a[33]=16777217;
var zero=a[199], decimal=a[137], rounded=a[33];
"""
if __name__ == '__main__':
    for run in (compare,check):
        run(floats,dict(zero=0,decimal=-1.25,rounded=16777216))
    compare("""
var a=[], ref=a, keep={x:42};
for(var i=0;i<254;i++) a.push(i);
a.push(keep);var last=ref[254].x, high=a[200], low=a[72];
a.length=145;ref.push(keep);var retained=a[145].x, size=a.length;
""", dict(last=42,high=200,low=72,retained=42,size=146))
    compare("""
var maxCount=900, holder={list:[]},pool=[];
function update(){
 var a=holder.list;
 for(var i=0;i<300 && a.length<maxCount;i++)a.push(i);
 a[260]=42;
 pool.push(a.pop());
 return pool.pop()+a[260];
}
var answer=update(),used=holder.list.length;
""",dict(answer=341,used=299))
    compare('var record={a:2,b:1};var names=Object.keys(record);var count=names.length;',dict(count=2))
    compare("""
var bank=[];for(var r=0;r<127;r++){var row=[];row[254]=r;bank.push(row);}
var first=bank[0][254],last=bank[126][254],mid=bank[62][254];
""",dict(first=0,last=126,mid=62))
