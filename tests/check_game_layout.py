"""Exercise host layouts on the serialized JavaScript machine."""
from check_vm import compare
from tools.game_export import about_text
from functional_model.compiler import compile_source
from functional_model.jsb_format import ProgramImage
from hardware_model.js_vm import JsHwVm

def run():
    from functional_model.game_layout import layout
    aliases = "var s=Math.sin,m=Math.max;function sample(x){return m(s(x),3);}var result=sample(0);"
    compare(aliases, {"result":3})
    for ambiguous in ["var s=Math.sin;s=f;s(1)", "var s=Math.sin;function f(s){s(1)}",
                      "var s=Math.sin;f(s)", "var s=Math.sin;Math.sin=f;s(0)"]:
        assert layout(ambiguous) == ambiguous
    # Short scripts can use indexed caches even without a Math alias.
    cache = "var table={};function store(x){var k=x|0;table[k]=x;return table[k];}"
    assert "_ku_index_table" in layout(cache)
    assert "_ku_index_table" not in layout(cache + "var alias=table;")
    compare(cache + aliases + "var last=store(1023),outside=store(1024),negative=store(-1);",
            {"last":1023, "outside":1024, "negative":-1, "result":3})
    # Preserve the high half-word and Float32 fractions on both compiler paths.
    packed = """var signed=new Int32Array(100);signed.fill(-9);signed[64]=2147483648;
    var unsigned=new Uint32Array(signed);var heights=new Float32Array(2);heights[1]=0.25;
    var ok=signed[64]===-2147483648 && unsigned[64]===2147483648 &&
        unsigned[99]===4294967287 && heights[1]===0.25;"""
    for directive in ("", '"use ku5p 1";'):
        compare(directive + packed, {"ok":True})
    records = """function sortedCopy(a){var v=a.slice(0);v.sort(function(x,y){return y.z-x.z;});return v;}
    var data=[{z:1},{z:3},{z:2},{z:3},{z:0}];var a=sortedCopy(data);
    var ok=a[0]===data[1]&&a[1]===data[3]&&a[2].z===2&&a[3].z===1&&a[4].z===0;"""
    assert "_jmr_order_down_z" in layout(records)
    compare(layout(records), {"ok":True})
    names=','.join('p'+str(i) for i in range(18))
    args=','.join(map(str,range(18)))
    compare(f'function total({names}){{return p0+p15+p16+p17;}}var sum=total({args});',{'sum':48})
    fields=','.join(f'f{i}:{i}' for i in range(40))
    compare('var actor={'+fields+'};actor.isJump=true;actor.f34++;var jump=actor.isJump, x=actor.f34;',{'jump':True,'x':35})
    compare('var state={};function reset(){state.hero={'+fields+'};}reset();state.hero.isJump=true;var active=state.hero.isJump;reset();var n=state.hero.f38;',dict(active=True,n=38))
    text=about_text('Game|'+'walk left and right '*8,4)
    assert 2<len(text.split('|'))<=6
    try:about_text('Game|'+'move '*120,7)
    except ValueError as e:assert 'line 7' in str(e)
    else:raise AssertionError('oversized About text')
    print('PASS arguments, named fields, About text',flush=True)
    source="""
var cells=[];
for(var i=0;i<1000;i++)cells.push({x:i,y:i+1});
var item=cells[999];item.y++;
var count=cells.length,tail=cells[999].y;
"""
    vm=JsHwVm();vm.step_budget=float('inf')
    vm.load_image(ProgramImage.from_chunk(compile_source(source),v2=True,value64=True))
    assert not vm.error,vm.error
    assert vm.globals['tail']==1001 and vm.globals['count']==1000
    print('PASS 1000 live records',flush=True)

if __name__=='__main__':
    run()
