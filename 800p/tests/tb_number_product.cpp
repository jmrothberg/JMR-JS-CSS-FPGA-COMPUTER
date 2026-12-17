// Independent binary64 reference on an IEEE-754 host. Use raw bit patterns
// to include signed underflow, every exponent and exact halfway cases.
#include "Vjmr_number_product.h"
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <random>
#include <vector>
using U = uint64_t;
static_assert(sizeof(double) == sizeof(U) && std::numeric_limits<double>::is_iec559);
static Vjmr_number_product dut;
static std::mt19937_64 random_bits(0x800a200);
static unsigned checks;
static void tick() {
    dut.clk = 0; dut.eval();
    dut.clk = 1; dut.eval();
}
static void check(U a, U b) {
    double x, y;
    std::memcpy(&x, &a, 8);
    std::memcpy(&y, &b, 8);
    double z = x * y;
    U expected;
    std::memcpy(&expected, &z, 8);
    dut.a = a; dut.b = b;
    dut.advance = 1; dut.start = 1; tick();
    dut.start = 0; dut.a = 0; dut.b = 0;
    for (unsigned i=0; i<4; ++i) {
        if ((random_bits() & 3) == 0) {
            dut.advance = 0; tick();
        }
        if (!dut.busy) std::abort();
        dut.advance = 1; tick();
    }
    if (dut.busy || dut.result != expected) {
        std::fprintf(stderr, "%016llx * %016llx gave %016llx, expected %016llx\n",
                     (unsigned long long)a, (unsigned long long)b,
                     (unsigned long long)dut.result, (unsigned long long)expected);
        std::abort();
    }
    ++checks;
}
int main() {
    dut.rst_n = 0; tick(); dut.rst_n = 1;
    std::vector<U> edges = {
        1, 2, 3, 5, 0x000fffffffffffff, 0x0010000000000000, 0x0010000000000001,
        0x3ca0000000000000, 0x3fe0000000000000, 0x3fe0000000000001, 0x3fefffffffffffff,
        0x3ff0000000000000, 0x3ff0000000000001, 0x3ff8000000000000, 0x3fffffffffffffff,
        0x4000000000000000, 0x7fdfffffffffffff, 0x7fe0000000000000, 0x7fefffffffffffff
    };
    for (U a: edges) for (U b: edges) {
        check(a,b); check(a|(U(1)<<63),b);
    }
    for (U e=1; e<2047; ++e) {
        check(e<<52, U(1)<<(e%52));
        check((e<<52) | ((U(1)<<52)-1), (2047-e)<<52);
    }
    for (unsigned i=0; i<200000; ++i) {
        U a = random_bits(), b = random_bits();
        if (i%4 == 0) a &= 0x800fffffffffffffULL;
        auto finite = [](U u) { return (u<<1) && ((u>>52)&2047) != 2047; };
        if (finite(a) && finite(b)) check(a,b);
    }
    std::printf("PASS %u binary64 products including stalls, ties, subnormals and overflow\n",checks);
}
