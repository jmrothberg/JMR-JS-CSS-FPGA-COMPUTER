"""Check KU5P heap boundaries in the software VM and Verilated CPU."""
from check_vm import compare, compile_source, ProgramImage, JsHwVm, SimBackend, parse_status_kv


def expect_limit(source, error_text, fault):
    image = ProgramImage.from_chunk(compile_source(source), v2=True, value64=True)
    model = JsHwVm()
    model.load_image(image)
    assert model.error and error_text.lower() in str(model.error).lower(), model.error
    sim = SimBackend()
    try:
        sim._program_image = image.data
        assert sim._stream_program_image().startswith("OK")
        for _ in range(100):
            sim._rpc("TICKN 10000")
            state = parse_status_kv(sim._rpc("VMSTAT?"))
            if state["fault"]:
                break
        assert state["fault"] == fault, state
    finally:
        sim.shutdown()



if __name__ == "__main__":
    compare("""
        var a=[], b=[], alias=a;
        a[254]=19; b[255]=23; a[255]=29;
        a[1023]=31; b[1023]=37;
        var total=a[254]+b[255]+a[255]+a[1023]+b[1023];
        a.length=255; a[1023]=41;
        var extent=alias.length, last=alias[1023], other=b[1023];
        var cleared=alias[255]===undefined;
    """, dict(total=139, extent=1024, last=41, other=37, cleared=True))
    props = "".join(f"a.p{i}={i};b.p{i}={100+i};" for i in range(64))
    compare("var a={}, b={};" + props +
            "var size=Object.keys(a).length, last=a.p63, other=b.p63, mid=a.p32;",
            dict(size=64, last=63, other=163, mid=32))
    compare("var a={};" + "".join(f"a.p{i}={i};" for i in range(64)) +
            "var b=Object.assign({},a);var end=b.p63, n=Object.keys(b).length;",
            dict(end=63, n=64))
    compare("""
        var a=[], b=[], keep={};
        a[1023]={val:17}; b[1023]={val:23};
        for(var i=0;i<960;i++){var scratch={temp:i};}
        var result=a[1023].val+b[1023].val;
    """, dict(result=40))
    compare("""
        var a=[];for(var i=0;i<1024;i++){a.push(i);}
        var b=a.slice(1019), end=b[4], n=b.length;
        var tail=a.pop(), size=a.length;
    """, dict(end=1023,n=5,tail=1023,size=1023))
    expect_limit("var a=[];a[1023]=17;a[1024]=99;", "array index", 0xF3)
    # Objects now seamlessly spill >64 properties into HyperRAM (up to 1024 extra props).
    compare("var a={};var hold=[a];" + "".join(f"hold[0].p{i}={i};" for i in range(80)) +
            "var first=hold[0].p0, spill=hold[0].p64, last=hold[0].p79;",
            dict(first=0, spill=64, last=79))
    # Keep the final property as the only root for a nested object through GC.
    fields = "".join(f"root.p{i}={i};" for i in range(63))
    compare("var root={};" + fields +
            "root.p63={alive:73};var aliases=[root];"
            "for(var i=0;i<1100;i++){var scratch={temp:i};}"
            "var preserved=aliases[0].p63.alive;", dict(preserved=73))
