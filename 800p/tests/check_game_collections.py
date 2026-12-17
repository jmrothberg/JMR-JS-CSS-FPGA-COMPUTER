"""Conformance cases shared by the board model and the Verilated JavaScript CPU."""
from check_modern import check
from check_vm import compare

GRID = """
var map=new Uint8Array(1025), queue=new Int16Array(521), coords=new Uint16Array(1024);
var zero=map[32]+map[128]+queue[129]+coords[511];
map[31]=257;map[32]=42;map[128]=255;map[1024]=519;
queue[31]=-32769;queue[128]=65535;queue[520]=-9;
coords[32]=-1;coords[33]=65538;coords[512]=32768;
var grid=map[31]+map[32]+map[128]+map[1024];
var signedSum=queue[31]+queue[128]+queue[520],unsignedSum=coords[32]+coords[33]+coords[512];
coords[1024]=9;queue[-1]=23;
var bounds=coords[1024]===undefined && queue[-1]===undefined;
"""
VALUES = dict(zero=0, grid=305, signedSum=32757, unsignedSum=98305, bounds=True)

FILL = """
var cells=new Uint8Array(135),q=new Int16Array(513);
cells.fill(7);cells.fill(259,1,-2);q.fill(-777,32);
var edges=cells[0]+cells[1]+cells[132]+cells[133]+cells[134];
var words=q[31]+q[32]+q[512];
"""
if __name__ == "__main__":
    check(GRID,VALUES)
    check(FILL,dict(edges=27,words=-1554))
    compare(FILL,dict(edges=27,words=-1554))
    check("""
        var h={base:12,rnd(lo,hi){return this.base+lo+hi;}};
        var other={base:10,rnd:h.rnd};
        var result=h.rnd(10,20), second=other['rnd'](20,3);
        var missing=false;try{h.none();}catch(e){missing=e.name==='TypeError';}
    """,dict(result=42,second=33,missing=True))
    check("""
        var a=[1,,3];a[130]=42;var b=a.slice(-3);
        var c=[9,...b,7];var last=c[3],extent=c.length;
        var taken=a.splice(1,2,8,9,10);var v=taken[1], first=a.shift(), after=a[130];
        var empty=a.splice().length, tail=a.splice(-2), n=a.length, item=tail[1];
        var sparse=Object.keys(b).length;
    """,dict(last=42,extent=5,v=3,first=1,after=42,empty=0,n=129,item=42,sparse=1))
    compare(GRID,VALUES)
    for tag in ('','"use ku5p 1";'):
        compare(tag+"""var carry=(-9.999).toFixed(2)==="-10.00";
        var score=(1234567).toLocaleString("en-US")==="1,234,567";
        var rounded=(2.55).toFixed(1)==="2.5";
        var precision=(0.1).toFixed(20)==="0.10000000000000000555";
        var cents=(0.125).toFixed(2)==="0.13";""",dict(carry=True, score=True, cents=True, rounded=True, precision=True))
    print("PASS ordinary and versioned grid and number formatting")

    # A non-escaping append/read queue may pass the ordinary array boundary.
    compare("""
function consume(){
    var queue=[], head=0, sum=0;
    for(var i=0;i<160;i++)queue.push(i);
    while(head<queue.length){var value=queue[head++];sum+=value;}
    return sum;
}
var total=consume();
""", {"total":12720})
    # Static writes and dynamic reads must agree across record pages.
    table = "var entries={};" + "".join(f"entries.id{i}={i};" for i in range(66))
    compare(table + 'var k="id32";var last=entries.id65,mid=entries[k],first=entries.id0;',
            {"last":65,"mid":32,"first":0})
    from functional_model.game_source import split_lookup_tables, lower_game_source
    for unsafe in ("var alias=entries;", "entries[k]=42;", "entries.id1();"):
        assert split_lookup_tables(table + unsafe) == table + unsafe
    escaped = "function keep(){var q=[],i=0;q.push(1);var v=q[i++];return q;}"
    assert lower_game_source(escaped) == escaped
    print("PASS paged lookup, queue and alias checks")
