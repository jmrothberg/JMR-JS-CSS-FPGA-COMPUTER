// Private runtime for explicitly versioned KU5P source. Internal page arrays
// and records are ordinary VM objects, traced from their live owners.
var _ku_tdz = {};
var _ku_pending = false;
var _ku_error;
var _ku_byteTop = 0;
var _ku_receiver;


function _ku_fail(name) {
    _ku_error = {
        name: name
    };
    _ku_pending = true;
    return undefined;
}

function _ku_index(key) {
    var n = typeof key === "number" ? key : Number(key);
    if (n < 0 || n >= 4294967295 || Math.floor(n) !== n) return -1;
    if (typeof key === "string" && String(n) !== key) return -1;
    return n;
}

function _ku_page(a, i, write) {
    var span = a.span,
        node = a.root,
        pos;
    if (!write && i >= span) return undefined;
    while (i >= span) {
        node = [node];
        span = span * 32;
    }
    if (write) {
        a.root = node;
        a.span = span;
    }
    while (span > 32) {
        span = span / 32;
        pos = Math.floor(i / span) % 32;
        if (node[pos] === undefined) {
            if (!write) return undefined;
            node[pos] = span === 32 ? {
                data: [],
                mask: 0
            } : [];
        }
        node = node[pos];
    }
    return node;
}
// Compare complete keys in each collision chain. The hash selects a bucket.
function _ku_entry(o, k, create) {
    var h = 0,
        i = 0,
        e;
    for (i = 0; i < k.length; i++) h = (h * 31 + _ku_code(k, i)) & 31;
    e = o.buckets[h];
    while (e !== undefined) {
        if (_ku_same(e.key, k)) return e;
        e = e.next;
    }
    if (create) {
        e = {
            key: k,
            next: o.buckets[h],
            value: undefined
        };
        o.buckets[h] = e;
        _ku_recordInsertion(o, e);
    }
    return e;
}

function _ku_get(o, k) {
    var i, p;
    if (o === undefined || o === null) return _ku_fail("TypeError");
    if (_ku_isText(o)) {
        if (k === "length") return o.length;
        i = _ku_index(k);
        return i >= 0 && i < o.length ? _ku_char(o, i) : undefined;
    }
    if (typeof o !== "object") return o[k];
    if (o.kind === 4) {
        if (k === "length" || k === "byteLength" || k === "BYTES_PER_ELEMENT") return o[k];
        return _ku_packedRead(o, k);
    }
    if (o.kind === 2) {
        p = _ku_entry(o, _ku_text(k), false);
        return p === undefined ? undefined : p.value;
    }
    if (o.kind !== 1) return o[k];
    if (k === "length") return o.length;
    i = _ku_index(k);
    if (i < 0) return o.props === undefined ? undefined : _ku_get(o.props,k);
    if (i >= o.length) return undefined;
    p = _ku_page(o, i, false);
    if (p === undefined || !(p.mask & (1 << (i % 32)))) return undefined;
    if (p.external & (1 << (i % 32))) {
        var word = p.base + 2 * (i % 32);
        return toolbox(13, word, 0, 0) + 65536 * toolbox(13, word+1, 0, 0);
    }
    return p.data[i % 32];
}

function _ku_isText(x) {
    return typeof x === "string" || (x !== null && typeof x === "object" && x.kind === 3);
}

function _ku_concat(a, b) {
    if (!_ku_isText(a)) a = _ku_text(a);
    if (!_ku_isText(b)) b = _ku_text(b);
    if (!a.length) return b;
    if (!b.length) return a;
    return {
        kind: 3,
        left: a,
        right: b,
        length: a.length + b.length
    };
}

function _ku_code(s, i) {
    while (typeof s !== "string") {
        if (i < s.left.length) s = s.left;
        else {
            i = i - s.left.length;
            s = s.right;
        }
    }
    return strByte(s, i);
}

function _ku_char(s, i) {
    while (typeof s !== "string") {
        if (i < s.left.length) s = s.left;
        else {
            i = i - s.left.length;
            s = s.right;
        }
    }
    return s.charAt(i);
}

function _ku_cmp(a, b) {
    var i, n = Math.min(a.length, b.length),
        x, y;
    for (i = 0; i < n; i++) {
        x = _ku_code(a, i);
        y = _ku_code(b, i);
        if (x !== y) return x - y;
    }
    return a.length - b.length;
}

function _ku_same(a, b) {
    if (a === b) return true;
    if (_ku_isText(a) && _ku_isText(b)) return a.length === b.length && _ku_cmp(a, b) === 0;
    return false;
}

function _ku_floatStore(p,x) {
    var sign=x<0 || (x===0 && 1/x<0) ? 32768:0;
    var a=Math.abs(x),e=127,m=0,t=0;
    if(a!==a){e=255;m=4194304;}
    else if(a===0)e=0;
    else if(a>=3.402823669209385e38)e=255;
    else {
        while(a>=256){a=a/256;e=e+8;}
        while(a>=2){a=a/2;e++;}
        while(a<0.00390625 && e>8){a=a*256;e=e-8;}
        while(a<1 && e>1){a=a*2;e--;}
        if(a<1)e=0;
        else a=a-1;
        t=a*8388608;m=Math.floor(t);
        if(t-m>0.5 || (t-m===0.5 && (m&1)))m++;
        if(m===8388608){m=0;e++;}
    }
    toolbox(14,p,m&65535,3);
    toolbox(14,p+1,sign+e*128+(m>>>16),3);
}

function _ku_floatLoad(p) {
    var hi=toolbox(13,p+1,0,0),e=(hi>>>7)&255;
    var m=(hi&127)*65536+toolbox(13,p,0,0);
    var a=m/8388608;
    if(e===255)return m?0/0:(hi&32768?-1:1)/0;
    if(e)a=a+1;
    else if(!m)return hi&32768?-0:0;
    else e=1;
    while(e>=135){a=a*256;e=e-8;}
    while(e>127){a=a*2;e--;}
    while(e<=119){a=a/256;e=e+8;}
    while(e<127){a=a/2;e++;}
    return hi&32768?-a:a;
}

function _ku_packedRead(o, key) {
    var i = typeof key==="number" && key===(key>>>0) ? key : _ku_index(key);
    if (i < 0 || i >= o.length) return undefined;
    if (o.width === 4) {
        var at=o.base+i*2;
        if (o.signed===null) return _ku_floatLoad(at);
        var high=toolbox(13,at+1,0,0);
        if (o.signed && high>=32768) high-=65536;
        return high*65536+toolbox(13,at,0,0);
    }
    if (o.width === 1) return (toolbox(13,o.base+(i>>>1),0,0) >>> ((i&1)*8)) & 255;
    var value = toolbox(13,o.base+i,0,0);
    return o.signed && value >= 32768 ? value-65536 : value;
}

function _ku_packedWrite(o, key, value) {
    var i = typeof key==="number" && key===(key>>>0) ? key : _ku_index(key);
    if (i >= 0 && i < o.length) {
        if (o.width === 4) {
            var at=o.base+i*2, v=Number(value);
            if (o.signed===null) _ku_floatStore(at,v);
            else {
                toolbox(14,at,v&65535,3);
                toolbox(14,at+1,v>>>16,3);
            }
        }
        else if (o.width === 1) toolbox(14,o.base+(i>>>1),(Number(value)&255)<<((i&1)*8),1<<(i&1));
        else toolbox(14,o.base+i,Number(value)&65535,3);
    }
    return value;
}

function _ku_packed(size, width, signed) {
    var copy = size !== null && typeof size === "object";
    var n = Math.trunc(Number(copy ? _ku_get(size, "length") : size)), start = _ku_byteTop;
    if (n !== n) n = 0;
    if (copy && n < 0) n = 0;
    var words = Math.ceil(n*width/2);
    if (n < 0 || words > 16777216-start) return _ku_fail("RangeError");
    if (words && toolbox(15,start,0,words) !== words) return _ku_fail("RangeError");
    _ku_byteTop = start+words;
    var buffer = {kind:4, base:start, length:n, width:width, signed:signed,
                  byteLength:n*width, BYTES_PER_ELEMENT:width};
    if (copy) for (var i=0; i<n; i++) _ku_packedWrite(buffer, i, _ku_get(size, i));
    return buffer;
}

function _ku_join(a, sep) {
    if (a.joining) return "";
    a.joining = true;
    var i, v, out = "";
    for (i = 0; i < a.length; i++) {
        if (i) out = _ku_concat(out, sep);
        v = _ku_get(a, i);
        if (v !== null && v !== undefined) out = _ku_concat(out, _ku_primitive(v));
    }
    a.joining = false;
    return out;
}

function _ku_primitive(x) {
    if (x === null || typeof x !== "object" || _ku_isText(x)) return x;
    if (x.kind === 1 || x.kind === 4) return _ku_join(x, ",");
    return "[object Object]";
}

function _ku_text(value) {
    value=_ku_primitive(value);
    if(_ku_isText(value))return value;
    if(typeof value!=="number" || !Number.isSafeInteger(value))return String(value);
    if(value===0)return "0";
    var neg=value<0,n=neg?-value:value,text="",digits="0123456789",d;
    while(n>0){
        d=n%10;
        text=_ku_concat(digits.charAt(d),text);
        n=(n-d)/10;
    }
    return neg?_ku_concat("-",text):text;
}
function _ku_packedFill(a,value,i,stop) {
    if(!(i<stop))return a;
    if(a.width===4){while(i<stop){_ku_packedWrite(a,i,value);i++;}return a;}
    var v=Number(value)&65535;
    if(a.width===1){
        v=(v&255)*257;
        if(i&1){_ku_packedWrite(a,i,v);i++;}
        if(i<stop && (stop&1)){stop--;_ku_packedWrite(a,stop,v);}
        i=i>>>1;stop=stop>>>1;
    }
    if(i<stop && toolbox(15,a.base+i,v,stop-i)!==stop-i)runtimeFault(5);
    return a;
}

function _ku_recordInsertion(object, entry) {
    if (object.last !== undefined) object.last.after = entry;
    else object.first = entry;
    object.last = entry;
}

function _ku_buffer(size,width,signed) {
    var copy=size!==null && typeof size==="object";
    var a=_ku_packed(copy?size.length:size,width,signed);
    if(!a) {runtimeFault(5);return undefined;}
    if(copy)for(var i=0;i<a.length;i++)_ku_packedWrite(a,i,_ku_fetch(size,i));
    return a;
}

function _ku_fetch(a,k) {
    if(a && a.kind===4 && a.BYTES_PER_ELEMENT) {
        if(k==="length" || k==="byteLength" || k==="BYTES_PER_ELEMENT")return a[k];
        return _ku_packedRead(a,k);
    }
    return a[k];
}

function _ku_put(a,k,v) {
    if(a && a.kind===4 && a.BYTES_PER_ELEMENT)return _ku_packedWrite(a,k,v);
    a[k]=v;
    return v;
}

function _ku_bufferFill(a,value,start,end) {
    var n=a.length,i=Math.trunc(start||0),stop=end===undefined?n:Math.trunc(end);
    if(i<0)i=Math.max(0,n+i);
    if(stop<0)stop=n+stop;
    if(a.kind===4 && a.BYTES_PER_ELEMENT)return _ku_packedFill(a,value,i,Math.min(n,stop));
    for(;i<stop && i<n;i++)a[i]=value;
    return a;
}

// Build one final string in the same scratch window as _ku_flat.
// Digits are kept least significant first to carry across the decimal point.

