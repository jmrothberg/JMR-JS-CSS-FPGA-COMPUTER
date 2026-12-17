// Fast source-level companion to check_device_compiler.py. Feed HTML on stdin
// and return only the compiler's raw image. No host lowering or card writes.
const fs = require("node:fs");
const path = require("node:path");
const card = path.resolve(__dirname, "../storage");
const html = fs.readFileSync(0);
const mem = Buffer.alloc(380928);
const stages = {0:"ARTSCAN", 2:"COMPILER", 3:"COMPIL2"};
const files = new Map();
for (const name of ["COMPILER.JSH","COMPIL2.JSH","COMPILE.LNK","TOOLBOX.LNK","TOOLBOX.ROM",
                    "JSONRT.JS","STRRT.JS","BOTHRT.JS","LSRT.JS","STROPS.JS","KUBUF.JS","KUMATH.JS","KUPAINT.JS"]) {
    files.set(name, fs.readFileSync(path.join(card, name)));
}
let status = 128, length = 0, message = 0;
const services = {
    document: {getElementById: () => ({getContext: () => ({fillText(){}, fillRect(){}})})},
    swapBuffers(){},
    srcLen: () => html.length,
    srcByte: i => html[i] ?? -1,
    stgRead: i => mem[i] ?? -1,
    stgWrite: (i,b) => { mem[i] = b; },
    strByte: (s,i) => i>=0 && i<s.length ? s.charCodeAt(i) : -1,
    sysDocument: () => -1, // unnamed source: return the assembled bytes
    cdone: (code, n, size) => { status=code; length=n; message=size; },
    toolbox(op,i,v) {
        if (!op) return 98303;
        if (op===8) return mem.readUInt32LE(i);
        if (op===9) return mem.writeUInt32LE(v>>>0,i);
        if (op===11) return mem.writeUInt16LE(v&65535,i);
        throw Error("Unhandled Toolbox operation " + op);
    },
    fsRead(i,offset,dst,n) {
        const name = mem.toString("latin1",i,mem.indexOf(0,i));
        const data = files.get(name);
        if (!data) return -1;
        return data.copy(mem,dst,offset,offset+n);
    }
};
for (let i=0; i<10 && status===128; i++) {
    status=-1;
    const name=stages[i===0 ? 0 : mem[64]];
    const source=fs.readFileSync(path.join(card,name+".HTML"),"utf8").split("<script>")[1].split("</script>")[0];
    const runStage=new Function(...Object.keys(services),source);
    runStage(...Object.values(services));
}
if (status!==0) {
    console.error(`?CE ${mem.toString("latin1",128,128+message)} at ${length} (status ${status})`);
    process.exit(1);
}
const start=mem.readUInt32LE(76);
process.stdout.write(mem.subarray(start,start+length));
