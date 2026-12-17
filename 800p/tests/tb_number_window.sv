module tb_number_window;
    import jmr_value_pkg::*;
    function automatic logic [31:0] reference(input logic [63:0] bits,input int midpoint);
        logic [52:0] mant;
        logic [31:0] m;
        int exp;
        mant={1'b1,bits[51:0]};
        exp=int'(bits[62:52]);
        if(exp>=midpoint) m=32'(mant << (exp-midpoint));
        else m=32'(mant >> (midpoint-exp));
        return bits[63] ? -m : m;
    endfunction
    initial begin
        for(int e=0;e<2048;e++) for(int i=0;i<512;i++) begin
            logic [63:0] bits;
            logic [31:0] mag,raw;
            logic [51:0] frac;
            raw=$urandom;
            frac=i<2 ? '0 : i<4 ? '1 : {raw,20'($urandom)};
            bits={i[0],11'(e),frac};
            mag=v64_window(bits)[31:0];
            if(reference(bits,1075)!==v64_to_uint32(bits)) $fatal(1,"uint32 %h",bits);
            if(reference(bits,1059)!==(bits[63] ? -mag : mag)) $fatal(1,"fixed %h",bits);
            if(i<2 && e<32) raw=i==0 ? (32'd1<<e) : -(32'd1<<e);
            if(v64_int32_number(raw)!==$realtobits(real'($signed(raw)))) $fatal(1,"signed %h",raw);
            if(v64_integer(raw,0)!==$realtobits(real'(raw))) $fatal(1,"unsigned %h",raw);
        end
        $display("PASS 1048576 integer, binary64 and fixed-point conversion cases");
        $finish;
    end
endmodule
