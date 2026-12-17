"""Game-facing JavaScript compiled to Value64 and run on the hardware model and RTL."""
from check_modern import check

CASES = [
    ("""function unpack({position:[x,y=2]},[first,...rest]){return x+y+first+rest.length;}
    var sum=unpack({position:[20]}, [17,8,9,7]);
    var functions=[];for(const [k,v] of Object.entries({a:11,b:17}))functions.push(()=>v);
    var captured=functions[0]()+functions[1]();""", {"sum":42,"captured":28}),
    ("""var obj={z:1,9:3,2:4,a:5}; var copy={...obj,z:7}; var keys=Object.keys(copy);
    var order=keys.join(",")==="2,9,z,a"; var total=0;
    for (const [key,value] of Object.entries(copy)) {total+=value;}
    const {z:hit,missing=42}=copy; const [,picked]=[4,8];
    var answers=hit+missing+picked;""", {"order": True, "total": 19, "answers": 57}),
    ("""var a=[,3,1,2];var first=a.find(v=>v===undefined)===undefined;
    a.sort((x,y)=>x-y);var sorted=a.join(",")==="1,2,3,";
    var b=a.fill(8,-2,-1);var mapped=b.flatMap((v,i)=>[i,v]);
    var values=mapped.join(",")==="0,1,1,2,2,8";""", {"first":True,"sorted":True,"values":True}),
    ("""var o={};var s=new Set([NaN,NaN,o]);s.add(0).add(o);
    var member=s.has(NaN)&&s.has(o)&&!s.has({});var size=s.size;
    var a=Array.from({length:3},(v,i)=>i+1);var value=a[2];
    var subset=Array.from(s);var count=subset.length;""", {"member":True,"size":3,"value":3,"count":3}),
]
def check_frame_clock():
    from functional_model.compiler import compile_source
    from functional_model.jsb_format import ProgramImage
    from hardware_model.js_vm import JsHwVm, value_unpack_number
    from runtime.backend import parse_status_kv
    from runtime.sim_backend import SimBackend

    source = """var matched=0, advanced=0, previous=-1;
    function clockFrame(t) {
        var now=performance.now();
        if (t===now) matched++;
        if (now>previous) advanced++;
        previous=now;
        if (advanced<3) requestAnimationFrame(clockFrame);
    }
    requestAnimationFrame(clockFrame);"""
    image = ProgramImage.from_chunk(compile_source(source), v2=True, value64=True)
    model = JsHwVm()
    model.load_image(image)
    for _ in range(3):
        model.frame_tick()
    assert model.globals["matched"] == model.globals["advanced"] == 3
    sim = SimBackend()
    try:
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(10):
            sim._rpc("FRAME 1000000")
            assert not parse_status_kv(sim._rpc("VMSTAT?"))["fault"]
            values = []
            for name in ("matched", "advanced"):
                peek = parse_status_kv(sim._rpc("VVARPEEK " + str(image.var_names.index(name))))
                values.append(value_unpack_number(int(peek["v"], 16)))
            if values[1] == 3:
                break
        assert values == [3, 3], values
    finally:
        sim.shutdown()
    print("PASS performance.now matches three advancing animation frame timestamps", flush=True)


if __name__ == "__main__":
    for source, expected in CASES:
        check(source, expected)
    from check_vm import compare
    math_script = """
        var trig=Math.abs(Math.sin(Math.PI/6)-0.5)<1e-10 && Math.abs(Math.cos(Math.PI)+1)<1e-10;
        var large=Math.abs(Math.sin(1e100)+0.3806377310050287)<1e-10;
        var angle=Math.abs(Math.atan2(1,-1)-3*Math.PI/4)<1e-10;
        var projection=Math.abs(Math.tan(Math.PI/4)-1)<1e-10 &&
            Math.abs(Math.atan(-1)+Math.PI/4)<1e-10;
        var pitch=Math.abs(Math.asin(0.5)-Math.PI/6)<1e-10 &&
            Math.abs(Math.acos(-0.5)-2*Math.PI/3)<1e-10;
        var poles=Math.abs(Math.acos(1-1e-10)-0.0000141421362)<1e-10 &&
            Math.asin(1)===Math.PI/2 && Math.acos(-1)===Math.PI;
        var invalid=isNaN(Math.acos(2)) && isNaN(Math.asin(-2)) && isNaN(Math.tan(Infinity));
        var norm=Math.hypot(2,3,6), power=Math.pow(-2,5);
        var root=Math.abs(Math.pow(9,0.5)-3)<1e-10;
        var clock=performance.now()===Date.now();
    """
    numbers = dict(projection=True,pitch=True,poles=True,invalid=True,trig=True,large=True,angle=True,norm=7,power=-32,root=True,clock=True)
    for directive in ("", '"use ku5p 1";'):
        compare(directive + math_script, numbers)
        print("PASS frame clock and native game math", flush=True)
    check_frame_clock()
