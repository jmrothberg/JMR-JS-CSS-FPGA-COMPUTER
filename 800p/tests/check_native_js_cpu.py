"""End-to-end KU5P silicon vs Python hardware model verification for the native JS CPU upgrade.

Verifies that every new hardware capability runs identically in both the Python
hardware model (JsHwVm) and the Verilated KU5P RTL (jmr_js_core):
  1. Hardware IEEE-754 binary64 transcendentals (jmr_math64.sv): sin..hypot
  2. 1-cycle hardware Math/Number ops: trunc, sign, imul, clz32, isInteger..isSafeInteger
  3. All 8 native HyperRAM TypedArrays (jmr_hheap.sv): Uint8..Float64, subarray, fill, set, clone, 100K elems
  4. Native hardware try / catch / finally / throw (OP_TRY_PUSH / OP_TRY_POP / OP_THROW)
  5. Seamless HyperRAM heap spillover: >64-prop objects (120 props), Array(2048), >960 live objects, >1664 live arrays
"""

import os
from check_vm import compare


if __name__ == "__main__":
    os.environ.pop("JMR_SIM_HOST", None)

    # 1. Hardware IEEE-754 binary64 transcendentals (jmr_math64.sv)
    compare(
        """
        var s = Math.sin(Math.PI / 6);
        var c = Math.cos(Math.PI / 3);
        var t = Math.tan(Math.PI / 4);
        var as1 = Math.asin(0.5);
        var ac1 = Math.acos(0.5);
        var at1 = Math.atan(1);
        var at2 = Math.atan2(-1, -1);
        var pw = Math.pow(2, 10) + Math.pow(9, 0.5) + Math.pow(-2, 3);
        var ex = Math.exp(1);
        var lg = Math.log(Math.E * Math.E);
        var hy2 = Math.hypot(3, 4);
        var hy3 = Math.hypot(2, 3, 6);
        var okSin = Math.abs(s - 0.5) < 1e-12;
        var okCos = Math.abs(c - 0.5) < 1e-12;
        var okTan = Math.abs(t - 1.0) < 1e-12;
        var okAsin = Math.abs(as1 - Math.PI / 6) < 1e-12;
        var okAcos = Math.abs(ac1 - Math.PI / 3) < 1e-12;
        var okAtan = Math.abs(at1 - Math.PI / 4) < 1e-12;
        var okAtan2 = Math.abs(at2 + 3 * Math.PI / 4) < 1e-12;
        var okPow = Math.abs(pw - (1024 + 3 - 8)) < 1e-12;
        var okExp = Math.abs(ex - Math.E) < 1e-12;
        var okLog = Math.abs(lg - 2.0) < 1e-12;
        var okHyp = Math.abs(hy2 - 5.0) < 1e-12 && Math.abs(hy3 - 7.0) < 1e-12;
        var okNan = Number.isNaN(Math.asin(2)) && Number.isNaN(Math.log(-1)) && Number.isNaN(Math.sin(Infinity));
        """,
        {
            "okSin": True, "okCos": True, "okTan": True,
            "okAsin": True, "okAcos": True, "okAtan": True, "okAtan2": True,
            "okPow": True, "okExp": True, "okLog": True, "okHyp": True, "okNan": True,
        },
    )
    print("PASS 1/5: hardware IEEE-754 binary64 transcendentals (jmr_math64)", flush=True)

    # 2. 1-cycle hardware Math & Number helpers
    compare(
        """
        var tr = Math.trunc(-3.9) === -3 && Math.trunc(3.9) === 3 && Math.trunc(0) === 0;
        var sg = Math.sign(-42) === -1 && Math.sign(42) === 1 && Math.sign(0) === 0;
        var im = Math.imul(-1, 8) === -8 && Math.imul(0xffffffff, 5) === -5;
        var cz = Math.clz32(1) === 31 && Math.clz32(0) === 32 && Math.clz32(1024) === 21;
        var ni = Number.isInteger(5.0) && !Number.isInteger(5.5) && !Number.isInteger(Infinity);
        var nf = Number.isFinite(1.5) && !Number.isFinite(NaN) && !Number.isFinite("1");
        var nn = Number.isNaN(0 / 0) && !Number.isNaN("foo");
        var ns = Number.isSafeInteger(9007199254740991) && !Number.isSafeInteger(9007199254740992);
        """,
        {"tr": True, "sg": True, "im": True, "cz": True, "ni": True, "nf": True, "nn": True, "ns": True},
    )
    print("PASS 2/5: 1-cycle hardware Math & Number ops", flush=True)

    # 3. All 8 native HyperRAM TypedArrays (Uint8..Float64), subarray, fill, set, clone, large 100K buffer
    compare(
        """
        var u8 = new Uint8Array(10);
        var i8 = new Int8Array(4);
        var u16 = new Uint16Array(4);
        var i16 = new Int16Array(4);
        var u32 = new Uint32Array(4);
        var i32 = new Int32Array(4);
        var f32 = new Float32Array(4);
        var f64 = new Float64Array(4);

        u8.fill(257, 1, -1); // wraps to 1 on indices 1..8
        var sub = u8.subarray(1, 5); // odd byte offset zero-copy view!
        sub[0] = 77;
        sub[3] = 99;

        i8[0] = -128; i8[1] = 200; // wraps to -56
        u16[0] = -1; // 65535
        i16[0] = 32768; // -32768
        i32[0] = -1; i32[1] = 2147483648; // -2147483648
        var u32Clone = new Uint32Array(i32); // cross-type hardware clone
        f32[0] = 0.25; f32[1] = -12.5;
        f64[0] = 3.141592653589793;
        f64.set(f32, 1);

        var big = new Float32Array(100000); // 400 KiB in HyperRAM!
        big[0] = 1.5;
        big[99999] = -42.25;

        var okSub = u8[0] === 0 && u8[1] === 77 && u8[4] === 99 && u8[8] === 1 && u8[9] === 0 && sub.byteOffset === 1;
        var okInt = i8[0] === -128 && i8[1] === -56 && u16[0] === 65535 && i16[0] === -32768;
        var ok32 = i32[1] === -2147483648 && u32Clone[0] === 4294967295 && u32Clone[1] === 2147483648;
        var okFlt = f32[0] === 0.25 && f64[0] === 3.141592653589793 && f64[1] === 0.25 && f64[2] === -12.5;
        var okMeta = f64.length === 4 && f64.byteLength === 32 && f64.BYTES_PER_ELEMENT === 8 && typeof u8 === "object";
        var okBig = big.length === 100000 && big[0] === 1.5 && big[50000] === 0 && big[99999] === -42.25;
        """,
        {"okSub": True, "okInt": True, "ok32": True, "okFlt": True, "okMeta": True, "okBig": True},
    )
    print("PASS 3/5: all 8 native HyperRAM TypedArrays + subarray + set + clone + 100K buffer", flush=True)

    # 4. Native hardware try / catch / finally / throw
    compare(
        """
        function boom(v) { throw v * 2; }
        function middle(v) { var local = 99; return local + boom(v); }
        var caught = 0, fin = 0, nested = 0;
        try {
            middle(21);
        } catch (e) {
            caught = e;
        } finally {
            fin += 1;
        }
        try {
            try {
                throw 7;
            } catch (inner) {
                throw inner + 5;
            } finally {
                fin += 10;
            }
        } catch (outer) {
            nested = outer;
        }
        // Verify balanced TRY_POP across 50 returns inside try (> 32 try stack depth!)
        function earlyRet(n) {
            try {
                if (n > 0) return n + 1;
            } catch (e) {
                return -1;
            }
            return 0;
        }
        var sum = 0;
        for (var i = 1; i <= 50; i++) sum += earlyRet(i);
        """,
        {"caught": 42, "fin": 11, "nested": 12, "sum": 1325},
    )
    print("PASS 4/5: native hardware try / catch / finally / throw + stack unwind", flush=True)

    # 5. Seamless HyperRAM heap spillover: >64-prop objects, Array(2048), >960 live objects, >1664 live arrays
    wide_assigns = "".join(f"wide.k{i}={i*3};" for i in range(120))
    compare(
        """
        // 5a: On-chip object with 120 properties (>64 spills seamlessly into HyperRAM!)
        var wide = {};
        """ + wide_assigns + """
        wide["dyn" + 99] = 999;
        var okWide = wide.k0 === 0 && wide.k63 === 189 && wide.k64 === 192 && wide.k119 === 357 && wide["k119"] === 357 && wide.dyn99 === 999 && wide.missing === undefined;

        // 5b: Array(2048) (>1024 on-chip cap allocates directly in HyperRAM!)
        var bigArr = Array(2048);
        bigArr[0] = 11;
        bigArr[2047] = 22;
        bigArr.push(33);
        var popped = bigArr.pop();
        var okBigArr = bigArr.length === 2048 && bigArr[0] === 11 && bigArr[2047] === 22 && popped === 33 && Array.isArray(bigArr);

        // 5c: 1,100 simultaneously live objects (>960 on-chip MAX_OBJ!)
        var objs = Array(1100);
        for (var j = 0; j < 1100; j++) {
            var o = {};
            o.id = j;
            o.v = j * 2 + 1;
            objs[j] = o;
        }
        var okObjs = objs[0].v === 1 && objs[959].v === 1919 && objs[960].v === 1921 && objs[1099].v === 2199;

        // 5d: 1,800 simultaneously live arrays (>1,664 on-chip MAX_ARR!)
        var arrs = Array(1800);
        for (var m = 0; m < 1800; m++) {
            var row = [];
            row.push(m);
            row.push(m + 7);
            arrs[m] = row;
        }
        var okArrs = arrs[0][1] === 7 && arrs[1663][1] === 1670 && arrs[1664][1] === 1671 && arrs[1799][1] === 1806;
        """,
        {"okWide": True, "okBigArr": True, "okObjs": True, "okArrs": True},
    )
    print("PASS 5/5: seamless HyperRAM spillover (120-prop object, Array(2048), 1100 objects, 1800 arrays)", flush=True)
