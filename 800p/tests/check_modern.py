"""Run versioned source through the Python hardware model and the real RTL VM."""

import os
from check_vm import compare


def check(body, result):
    compare('"use ku5p 1";\n' + body, result)
    print("PASS", ", ".join(result), flush=True)


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    check(
        """
        function raise(x=40){throw x;}
        function relay(){return 11+raise();}
        function unwind(){try{return relay();}catch(e){return e+1;}finally{cleanup=1;}}
        var cleanup=0; var caught=unwind()+1;
        function override(){try{throw 9;}finally{return 7;}}var finalValue=override();
    """,
        {"caught": 42, "cleanup": 1, "finalValue": 7},
    )
    check(
        """
        var outer=2,inner=0,tdz=0,locked=0;
        {let outer=7; inner=outer;const k=8;try{k=1;}catch(e){locked=e.name==="TypeError";}}
        {try{inner=late;}catch(e){tdz=e.name==="ReferenceError";}let late=3;}
        var loose=("42"==42 && null==undefined && false=="0");var strict=("42"!==42);
    """,
        {
            "outer": 2,
            "inner": 7,
            "locked": True,
            "tdz": True,
            "loose": True,
            "strict": True,
        },
    )
    check(
        """
        var a=[];a[32770]=40;a.push(2);
        var last=a.at(-1),large=a[32770]+last,extent=a.length;
        var o={Aa:3,BB:5};for(var i=0;i<40;i++){o[i]=i;}
        var collisions=o.Aa+o.BB+o[37];
        a.length=32770;a.length=32772;var hole=a[32770]===undefined;
    """,
        {"last": 2, "large": 42, "extent": 32772, "collisions": 45, "hole": True},
    )
    check(
        """
        var b=new Uint8Array(300);b[298]=511;b[299]=42;
        var byteValue=b[298]+b[299],zero=b[12];
        var s="ab";for(var i=0;i<10;i++){s=s+"xyz";}
        var n=s.length;var lastChar=s.at(-1)==="z";var text=typeof s==="string";
    """,
        {"byteValue": 297, "zero": 0, "n": 32, "lastChar": True, "text": True},
    )
    check(
        """
        var a=[];a[2]=undefined;a[3]=7;
        var count=0;
        function visit(v){count++;return v===7;}
        var found=a.some(visit);var idx=a.findIndex(v=>v===7);
        var mapped=a.map(v=>v===7?42:1);var result=mapped[3];
        var arr=Array.isArray(mapped);
    """,
        {"found": True, "idx": 3, "count": 2, "result": 42, "arr": True},
    )
    check("""
        var readers=[], writers=[];
        for(let i=0;i<3;i++){readers.push(()=>i);writers.push(()=>++i);}
        var first=readers[0](),last=readers[2](),changed=writers[0](),shared=readers[0]();
    """, {"first":0,"last":2,"changed":1,"shared":1})
    check("""
        function collect(){
            var saved=[];
            for(let i=0;i<3;i++){
                if(i===1)continue;
                for(let j=0;j<2;j++){
                    const value=i*10+j;
                    saved.push(()=>value+i+j);
                    if(j===1)break;
                }
            }
            return saved;
        }
        var callbacks=collect();
        var first=callbacks[0](),second=callbacks[1](),third=callbacks[2](),last=callbacks[3]();
    """, {"first":0,"second":2,"third":22,"last":24})
    check("""
        var init,body,step,shadow;
        for(let i=0, f=()=>i;i<1;step=()=>i){
            init=f;body=()=>i;shadow=()=>{let i=9;return i;};i++;
        }
        var a=init(),b=body(),c=step(),d=shadow();
    """, {"a":0,"b":1,"c":1,"d":9})
    from pathlib import Path
    from functional_model.compiler import compile_source
    from functional_model.jsb_format import ProgramImage

    numeric = "var x=1;for(var i=0;i<5000;i++){x=(x*3+i)&65535;}"

    def image(source):
        return ProgramImage.from_chunk(
            compile_source(source), v2=True, value64=True
        ).data

    assert image(numeric) == image('"use ku5p 1";' + numeric)
    print("PASS identical numeric-loop bytecode in both language versions")
    for fixture in sorted(Path(__file__).with_name("test262").glob("*.js")):
        check(
            "function Test262Error(msg){}\n"
            + fixture.read_text()
            + "\nvar completed=1;",
            {"completed": 1},
        )
        print("PASS test262", fixture.name, flush=True)
    check("""
        var a=Array(513);a[512]=4294967295;a.label="ok";var high=a[512];
        a[512]={value:42};var replaced=a[512].value;
        var props=a.label==="ok",extent=a.length;
        var key="item"+21;var o={};o[key]=17;
        var nameHit=o["item21"],coerced=[42]==42;
        var read=0;try{missingName;}catch(e){read=e.name==="ReferenceError";}
    """,{"high":4294967295,"replaced":42,"props":True,"extent":513,"nameHit":17,"coerced":True,"read":True})
    check("""
        var buf=new Uint8Array(900003);
        buf[900001]=165;buf[900002]=90;
        var far=buf[900001]*256+buf[900002],cleared=buf[900000],bytes=buf.length;
    """,{"far":42330,"cleared":0,"bytes":900003})
