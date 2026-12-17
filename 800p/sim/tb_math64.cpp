#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>
#include "Vjmr_math64.h"
#include "verilated.h"

static uint64_t d2u(double d) {
    uint64_t u;
    std::memcpy(&u, &d, 8);
    return u;
}
static double u2d(uint64_t u) {
    double d;
    std::memcpy(&d, &u, 8);
    return d;
}

static uint64_t run_op(Vjmr_math64& dut, uint8_t op, double a, double b, int* cycles_out = nullptr) {
    dut.op = op;
    dut.a = d2u(a);
    dut.b = d2u(b);
    dut.start = 1;
    dut.clk = 0; dut.eval();
    dut.clk = 1; dut.eval();
    dut.start = 0;
    int cyc = 1;
    while (!dut.done && cyc < 1000) {
        dut.clk = 0; dut.eval();
        dut.clk = 1; dut.eval();
        cyc++;
    }
    if (cycles_out) *cycles_out = cyc;
    if (!dut.done) {
        std::fprintf(stderr, "TIMEOUT op=%u a=%g b=%g\n", op, a, b);
        std::exit(2);
    }
    return dut.result;
}

static int check(const char* name, uint8_t op, double a, double b, double ref,
                 Vjmr_math64& dut, double tol = 1e-12, int* max_cyc = nullptr) {
    int cyc = 0;
    uint64_t got_u = run_op(dut, op, a, b, &cyc);
    if (max_cyc && cyc > *max_cyc) *max_cyc = cyc;
    double got = u2d(got_u);
    if (std::isnan(ref)) {
        if (!std::isnan(got)) {
            std::fprintf(stderr, "FAIL %s(%g,%g): expected NaN, got %g (0x%016llx)\n",
                         name, a, b, got, (unsigned long long)got_u);
            return 1;
        }
        return 0;
    }
    if (std::isinf(ref)) {
        if (!std::isinf(got) || (std::signbit(ref) != std::signbit(got))) {
            std::fprintf(stderr, "FAIL %s(%g,%g): expected %g, got %g\n", name, a, b, ref, got);
            return 1;
        }
        return 0;
    }
    double err = std::fabs(got - ref);
    double scale = std::fmax(1.0, std::fabs(ref));
    if (std::isnan(got) || err > tol * scale) {
        std::fprintf(stderr, "FAIL %s(%.17g, %.17g): ref=%.17g got=%.17g err=%.3e (tol=%.3e)\n",
                     name, a, b, ref, got, err, tol * scale);
        return 1;
    }
    return 0;
}

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Vjmr_math64 dut;
    dut.rst_n = 0;
    dut.start = 0;
    dut.op = 0; dut.a = 0; dut.b = 0;
    for (int i = 0; i < 4; i++) {
        dut.clk = 0; dut.eval();
        dut.clk = 1; dut.eval();
    }
    dut.rst_n = 1;
    dut.clk = 0; dut.eval();
    dut.clk = 1; dut.eval();

    int fails = 0;
    int max_cyc[12] = {0};
    const double nanv = std::nan("");
    const double infv = INFINITY;

    // 0: sqrt
    for (double x : {0.0, -0.0, 1.0, 2.0, 3.0, 4.0, 0.25, 1e-100, 1e-310, 1e100, 123456.789, -1.0, nanv, infv})
        fails += check("sqrt", 0, x, 0, std::sqrt(x), dut, 1e-15, &max_cyc[0]);

    // 1..3: sin, cos, tan
    std::vector<double> angles = {
        0.0, -0.0, 1e-10, 0.1, 0.5, 0.7853981633974483, 1.0, 1.5, 1.5707963267948966,
        2.0, 3.0, 3.141592653589793, 4.0, 5.0, 6.283185307179586,
        -0.5, -1.2, -3.141592653589793, -10.5, 100.0, -1000.0, 1e5,
        nanv, infv, -infv
    };
    for (double x : angles) {
        fails += check("sin", 1, x, 0, std::sin(x), dut, 1e-11, &max_cyc[1]);
        fails += check("cos", 2, x, 0, std::cos(x), dut, 1e-11, &max_cyc[2]);
        if (std::fabs(std::cos(x)) > 1e-6 || std::isnan(x) || std::isinf(x))
            fails += check("tan", 3, x, 0, std::tan(x), dut, 1e-10, &max_cyc[3]);
    }

    // 4..5: asin, acos
    for (double x : {-1.5, -1.0, -0.9999, -0.866, -0.5, -0.1, -0.0, 0.0, 0.1, 0.5, 0.7071, 0.9999, 1.0, 1.5, nanv}) {
        fails += check("asin", 4, x, 0, std::asin(x), dut, 1e-12, &max_cyc[4]);
        fails += check("acos", 5, x, 0, std::acos(x), dut, 1e-12, &max_cyc[5]);
    }

    // 6: atan
    for (double x : {-infv, -1e6, -10.0, -2.0, -1.0, -0.5, -0.268, -0.1, -0.0, 0.0, 0.1, 0.267, 0.268, 0.5, 1.0, 2.0, 10.0, 1e6, infv, nanv})
        fails += check("atan", 6, x, 0, std::atan(x), dut, 1e-13, &max_cyc[6]);

    // 7: atan2(y, x)
    std::vector<double> ys = {-10.0, -1.0, -0.0, 0.0, 1.0, 10.0, infv, -infv, nanv};
    std::vector<double> xs = {-10.0, -1.0, -0.0, 0.0, 1.0, 10.0, infv, -infv, nanv};
    for (double y : ys)
        for (double x : xs)
            fails += check("atan2", 7, y, x, std::atan2(y, x), dut, 1e-13, &max_cyc[7]);

    // 8: exp
    for (double x : {-infv, -1000.0, -700.0, -10.0, -1.0, -0.3, -0.0, 0.0, 0.3, 1.0, 10.0, 100.0, 700.0, 800.0, infv, nanv})
        fails += check("exp", 8, x, 0, std::exp(x), dut, 1e-12, &max_cyc[8]);

    // 9: log
    for (double x : {-1.0, -0.0, 0.0, 1e-310, 1e-100, 0.1, 0.5, 0.7071, 1.0, 1.4142, 1.5, 2.0, 2.718281828459045, 10.0, 1e100, infv, nanv})
        fails += check("log", 9, x, 0, std::log(x), dut, 1e-13, &max_cyc[9]);

    // 10: pow(x, y)
    std::vector<std::pair<double,double>> pow_cases = {
        {2.0, 0.0}, {2.0, 1.0}, {2.0, 10.0}, {2.0, -3.0}, {2.0, 0.5}, {9.0, 0.5},
        {3.5, 2.7}, {0.5, 4.0}, {10.0, 20.0}, {-2.0, 3.0}, {-2.0, 4.0}, {-2.0, 0.5},
        {0.0, 2.0}, {0.0, -2.0}, {-0.0, 3.0}, {-0.0, -3.0}, {1.0, infv}, {-1.0, infv},
        {2.0, infv}, {0.5, infv}, {2.0, -infv}, {0.5, -infv}, {nanv, 0.0}, {2.0, nanv}
    };
    for (auto [x, y] : pow_cases) {
        double ref = std::pow(x, y);
        // ES2020: Math.pow(+-1, +-Infinity) === NaN (differs from C++ std::pow == 1)
        if ((x == 1.0 || x == -1.0) && std::isinf(y)) ref = nanv;
        fails += check("pow", 10, x, y, ref, dut, 1e-11, &max_cyc[10]);
    }

    // 11: hypot(x, y)
    for (auto [x, y] : std::vector<std::pair<double,double>>{
            {0.0, 0.0}, {3.0, 4.0}, {-3.0, 4.0}, {1e200, 1e200}, {1e-200, 1e-200},
            {infv, nanv}, {nanv, 1.0}, {5.0, 12.0}})
        fails += check("hypot", 11, x, y, std::hypot(x, y), dut, 1e-13, &max_cyc[11]);

    if (fails) {
        std::fprintf(stderr, "TOTAL FAILURES: %d\n", fails);
        return 1;
    }
    const char* names[12] = {"sqrt","sin","cos","tan","asin","acos","atan","atan2","exp","log","pow","hypot"};
    std::printf("PASS jmr_math64 (all 12 ops, full binary64 precision)! Max cycles:\n");
    for (int i = 0; i < 12; i++) std::printf("  %-6s: %3d cyc (%.2f us @ 83.33MHz)\n", names[i], max_cyc[i], max_cyc[i] / 83.333);
    return 0;
}
