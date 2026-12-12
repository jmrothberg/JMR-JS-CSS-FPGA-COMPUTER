"""Compare JavaScript division on the serialized KU5P core and binary64 model."""
import math
import random
import sys

from check_vm import compare


def main():
    # Pass through arguments so the host cannot fold the divisions to constants.
    minimum = sys.float_info.min
    tiny = math.ulp(0.0)
    largest = sys.float_info.max
    pairs = [
        (800., 1510.), (1., 3.), (-4., 7.), (7., -3.), (-5., -5.),
        (1., 1.5), (1.5, 1.), (1.25, 1.25), (17., 5.), (25., 11.),
        (minimum, 3.), (tiny, 1.5), (tiny, 2.), (3*tiny, 2.), (5*tiny, 2.),
        (-tiny, 3.), (tiny, 3*tiny), (minimum, tiny), (tiny, minimum),
        (largest, 1.5), (largest, 0.75), (1., largest), (minimum, largest),
        (math.nextafter(minimum, 0), math.nextafter(1., 0)),
        (math.nextafter(1., 2.), math.nextafter(1., 0)),
    ]
    rng = random.Random(1984)
    for _ in range(48):
        pairs.append(tuple(math.ldexp(rng.uniform(1, 2), rng.randint(-1022, 1022))
                           for _ in range(2)))
    # The optional-chain punctuator cannot precede a decimal digit.
    compare("var o={fly:true};var speed=o?.fly?.125:.0625;", {"speed":0.125})
    source = 'function ratio(n,d){return n/d;}\n'
    expected = {}
    for i, (num, den) in enumerate(pairs):
        source += f'var result{i}=ratio({num!r},{den!r});\n'
        expected[f'result{i}'] = num / den
    compare(source, expected)
    print('PASS projection, signs, exact ratios, overflow, subnormal and tie rounding')


if __name__ == '__main__':
    main()
