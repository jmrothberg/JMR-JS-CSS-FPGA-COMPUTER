"""Regression tests for the compiler's 16-slot lexical frames."""
import os

from check_vm import compare
from functional_model.bytecode import Op
from functional_model.compiler import compile_source


def check():
    fields = ",".join(f"x{i}=a+{i}" for i in range(38))
    total = "+".join(f"x{i}" for i in range(38))
    source = f"""
    function add(a) {{
        var {fields};
        return {total};
    }}
    var sum=0;
    for(var i=0;i<4;i++)sum+=add(i);
    """
    code = compile_source(source).code
    # The public declaration remains first class. Intermediate frames must
    # never allocate an arrow function just to enter the next lexical scope.
    assert sum(op[0] == Op.MAKE_FN for op in code) == 1
    compare(source, {"sum": sum(sum(range(i, i + 38)) for i in range(4))})

    source = f"""
    var obj={{n:7,add:function(a){{
        var {fields};
        return this.n+{total};
    }}}};
    var result=obj.add(2);
    """
    compare(source, {"result": 7 + sum(range(2, 40))})

    source = f"""
    function bind(a) {{
        var {fields};
        return function() {{return {total};}};
    }}
    var first=bind(1),second=bind(3);
    var left=first(),right=second();
    """
    compare(source, {"left":sum(range(1,39)), "right":sum(range(3,41))})
    print("PASS multiple overflow frames, lexical this and escaping closures")


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)
    check()
