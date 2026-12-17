#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>
#include "Vjmr_hheap.h"
#include "verilated.h"

static uint64_t d2u(double d) { uint64_t u; std::memcpy(&u, &d, 8); return u; }
static double   u2d(uint64_t u) { double d; std::memcpy(&d, &u, 8); return d; }

static constexpr uint64_t V64_UNDEF = 0x7ff9100000000000ULL;

// Behavioral 64 MiB (32M x 16-bit) HyperRAM with 2-cycle latency
static std::vector<uint16_t> sram(32 * 1024 * 1024, 0);

struct Resp { bool found; uint64_t val; uint64_t aux; };

static Resp exec_cmd(Vjmr_hheap& dut, uint8_t cmd, uint32_t id, uint32_t a0, uint32_t a1, uint64_t val) {
    dut.req_cmd = cmd; dut.req_id = id; dut.req_arg0 = a0; dut.req_arg1 = a1; dut.req_val = val;
    dut.req_start = 1;
    int wait = 0;
    int cyc = 0;
    while (cyc < 500000) {
        dut.clk = 0; dut.eval();
        // Serve SRAM request with 1-cycle latency
        if (dut.sram_req && !dut.sram_ack) {
            if (wait == 0) {
                wait = 1;
            } else {
                uint32_t addr = dut.sram_addr & 0x1FFFFFF;
                if (dut.sram_we) sram[addr] = dut.sram_wdata;
                else dut.sram_rdata = sram[addr];
                dut.sram_ack = 1;
                wait = 0;
            }
        } else {
            dut.sram_ack = 0;
            wait = 0;
        }
        dut.clk = 1; dut.eval();
        dut.req_start = 0;
        if (dut.resp_done) {
            dut.sram_ack = 0;
            return { (bool)dut.resp_found, dut.resp_val, dut.resp_aux };
        }
        cyc++;
    }
    std::fprintf(stderr, "TIMEOUT cmd=%u id=%u a0=%u\n", cmd, id, a0);
    std::exit(2);
}

#define CHECK(cond, ...) do { if (!(cond)) { std::fprintf(stderr, "FAIL: " __VA_ARGS__); std::fprintf(stderr, "\n"); return 1; } } while(0)

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Vjmr_hheap dut;
    dut.rst_n = 0; dut.heap_reset = 0; dut.req_start = 0; dut.sram_ack = 0; dut.sram_rdata = 0;
    for (int i = 0; i < 4; i++) { dut.clk = 0; dut.eval(); dut.clk = 1; dut.eval(); }
    dut.rst_n = 1;
    dut.clk = 0; dut.eval(); dut.clk = 1; dut.eval();

    // 1. Uint8Array: alloc, zero-fill check, set/get odd+even bytes, subarray at odd offset, fill
    auto r = exec_cmd(dut, 0, 0, 17, 0, 0); // H_TA_ALLOC(Uint8, 17)
    CHECK(r.found && (r.val >> 44) == 0x7ff9a, "Uint8 alloc handle 0x%llx", (unsigned long long)r.val);
    uint32_t u8_id = (uint32_t)r.val;
    CHECK(u2d(exec_cmd(dut, 6, u8_id, 0, 0, 0).val) == 17.0, "u8 length");
    CHECK(u2d(exec_cmd(dut, 6, u8_id, 1, 0, 0).val) == 17.0, "u8 byteLength");
    for (int i = 0; i < 17; i++) {
        CHECK(u2d(exec_cmd(dut, 1, u8_id, i, 0, 0).val) == 0.0, "u8 zero init %d", i);
        exec_cmd(dut, 2, u8_id, i, 0, d2u((double)(i * 17 + 3)));
    }
    for (int i = 0; i < 17; i++) {
        double got = u2d(exec_cmd(dut, 1, u8_id, i, 0, 0).val);
        double exp = (double)((i * 17 + 3) & 0xFF);
        CHECK(got == exp, "u8[%d] got=%g exp=%g", i, got, exp);
    }
    // Odd-offset subarray [3..10)
    auto sub = exec_cmd(dut, 4, u8_id, 3, 10, 0);
    uint32_t sub_id = (uint32_t)sub.val;
    CHECK(u2d(exec_cmd(dut, 6, sub_id, 0, 0, 0).val) == 7.0, "sub length");
    CHECK(u2d(exec_cmd(dut, 1, sub_id, 0, 0, 0).val) == 54.0, "sub[0] == u8[3]");
    exec_cmd(dut, 2, sub_id, 1, 0, d2u(222.0)); // writes u8[4]
    CHECK(u2d(exec_cmd(dut, 1, u8_id, 4, 0, 0).val) == 222.0, "subarray alias write");

    // 2. Int8, Int16, Uint32, Int32, Float32, Float64
    uint32_t i8_id  = (uint32_t)exec_cmd(dut, 0, 1, 8, 0, 0).val;
    uint32_t i16_id = (uint32_t)exec_cmd(dut, 0, 3, 8, 0, 0).val;
    uint32_t u32_id = (uint32_t)exec_cmd(dut, 0, 4, 8, 0, 0).val;
    uint32_t i32_id = (uint32_t)exec_cmd(dut, 0, 5, 8, 0, 0).val;
    uint32_t f32_id = (uint32_t)exec_cmd(dut, 0, 6, 8, 0, 0).val;
    uint32_t f64_id = (uint32_t)exec_cmd(dut, 0, 7, 8, 0, 0).val;

    exec_cmd(dut, 2, i8_id,  0, 0, d2u(-42.0));
    exec_cmd(dut, 2, i8_id,  1, 0, d2u(200.0)); // wraps to -56
    CHECK(u2d(exec_cmd(dut, 1, i8_id, 0, 0, 0).val) == -42.0, "i8[0]");
    CHECK(u2d(exec_cmd(dut, 1, i8_id, 1, 0, 0).val) == -56.0, "i8[1]");

    exec_cmd(dut, 2, i16_id, 0, 0, d2u(-12345.0));
    CHECK(u2d(exec_cmd(dut, 1, i16_id, 0, 0, 0).val) == -12345.0, "i16[0]");

    exec_cmd(dut, 2, u32_id, 0, 0, d2u(3000000000.0)); // > 2^31
    exec_cmd(dut, 2, i32_id, 0, 0, d2u(-1000000000.0));
    CHECK(u2d(exec_cmd(dut, 1, u32_id, 0, 0, 0).val) == 3000000000.0, "u32[0]");
    CHECK(u2d(exec_cmd(dut, 1, i32_id, 0, 0, 0).val) == -1000000000.0, "i32[0]");

    // Float32 roundtrip: normal, negative, subnormal, Inf, NaN
    double f32_vals[] = {0.0, -0.0, 3.1415927410125732, -123.5, 1e-40, INFINITY, -INFINITY, std::nan("")};
    for (int i = 0; i < 8; i++) {
        exec_cmd(dut, 2, f32_id, i, 0, d2u(f32_vals[i]));
        double got = u2d(exec_cmd(dut, 1, f32_id, i, 0, 0).val);
        float ref = (float)f32_vals[i];
        if (std::isnan(ref)) CHECK(std::isnan(got), "f32[%d] NaN", i);
        else CHECK(got == (double)ref, "f32[%d] got=%.17g ref=%.17g", i, got, (double)ref);
    }

    // Float64 exact roundtrip + fill + cross-type copy (f32 -> f64)
    exec_cmd(dut, 3, f64_id, 0, 8, d2u(2.718281828459045));
    CHECK(u2d(exec_cmd(dut, 1, f64_id, 7, 0, 0).val) == 2.718281828459045, "f64 fill");
    exec_cmd(dut, 5, f64_id, 2, f32_id, 0); // f64.set(f32, 2)
    CHECK(u2d(exec_cmd(dut, 1, f64_id, 5, 0, 0).val) == -123.5, "f64.set(f32, 2)");

    // 3. HyperRAM Overflow Array: grow from 0 -> 1500 elements via push & sparse set, pop, setLen
    auto ha = exec_cmd(dut, 8, 0, 0, 0, 0); // H_ARR_ALLOC(0)
    CHECK(ha.found, "harr alloc");
    uint32_t hid = (uint32_t)ha.val;
    for (int i = 0; i < 1500; i++) {
        auto pr = exec_cmd(dut, 11, hid, 0, 0, d2u((double)(i * 3 + 1)));
        CHECK(pr.found && pr.val == (uint64_t)(i + 1), "harr push %d", i);
    }
    CHECK(exec_cmd(dut, 13, hid, 0, 0, 0).val == 1500, "harr len 1500");
    CHECK(u2d(exec_cmd(dut, 9, hid, 0, 0, 0).val) == 1.0, "harr[0]");
    CHECK(u2d(exec_cmd(dut, 9, hid, 1024, 0, 0).val) == 3073.0, "harr[1024]");
    CHECK(u2d(exec_cmd(dut, 9, hid, 1499, 0, 0).val) == 4498.0, "harr[1499]");
    auto popped = exec_cmd(dut, 12, hid, 0, 0, 0);
    CHECK(popped.found && u2d(popped.val) == 4498.0, "harr pop");
    CHECK(exec_cmd(dut, 13, hid, 0, 0, 0).val == 1499, "harr len after pop");
    // Sparse write at index 2000 fills gap with V64_UNDEF
    exec_cmd(dut, 10, hid, 2000, 0, d2u(9999.0));
    CHECK(exec_cmd(dut, 13, hid, 0, 0, 0).val == 2001, "harr sparse len");
    CHECK(exec_cmd(dut, 9, hid, 1750, 0, 0).val == V64_UNDEF, "harr sparse gap undef");
    CHECK(u2d(exec_cmd(dut, 9, hid, 2000, 0, 0).val) == 9999.0, "harr[2000]");

    // 4. HyperRAM Overflow Object: grow from 0 -> 150 properties (well past 64!), overwrite, enumerate, proto
    uint64_t fake_proto = 0x7ff9500100000007ULL;
    auto ho = exec_cmd(dut, 16, 0, 0, 0, fake_proto); // H_OBJ_ALLOC(proto)
    CHECK(ho.found, "hobj alloc");
    uint32_t hoid = (uint32_t)ho.val;
    for (int k = 0; k < 150; k++) {
        exec_cmd(dut, 18, hoid, (uint32_t)(100 + k), 0, d2u((double)(k * 10)));
    }
    // Overwrite existing key
    exec_cmd(dut, 18, hoid, 164, 0, d2u(7777.0));
    for (int k = 0; k < 150; k++) {
        auto gr = exec_cmd(dut, 17, hoid, (uint32_t)(100 + k), 0, 0);
        double exp = (k == 64) ? 7777.0 : (double)(k * 10);
        CHECK(gr.found && u2d(gr.val) == exp, "hobj key %d got=%g exp=%g", k, u2d(gr.val), exp);
    }
    // Miss returns proto in aux
    auto miss = exec_cmd(dut, 17, hoid, 9999, 0, 0);
    CHECK(!miss.found && miss.val == V64_UNDEF && miss.aux == fake_proto, "hobj miss proto");
    // Key enumeration
    auto ka = exec_cmd(dut, 19, hoid, 149, 0, 0);
    CHECK(ka.found && ka.val == 249 && ka.aux == 150, "hobj key_at(149)");

    std::printf("PASS jmr_hheap (all 8 TypedArrays + f32/f64 + subarray + fill + set + 2001-elem array + 150-prop object)!\n");
    return 0;
}
