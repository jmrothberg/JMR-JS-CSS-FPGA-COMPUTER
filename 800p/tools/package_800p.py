"""Bundle just the application, card, serial update tools, evidence and guide."""
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

from a200t_update import APP, ROOT, approved, check


def main():
    approved(APP)
    disk = ROOT/'build/development.img'
    check(sha256(disk.read_bytes()).hexdigest() ==
          '9ba85ca2ece46e01b3a1c5135d7c2707bb37955bc22b00336f92a2b682ae9ba9',
          'Qualify the new card image and update the release notes first')
    files = [APP, APP.with_suffix('.bit.json'), disk]
    files += [ROOT / f for f in (
        'README.md', 'VALIDATION.md', 'P800.md', 'P800_HEAP_BUILD.md',
        'recovery/README.md', 'recovery/loader.sv', 'recovery/recovery_top.sv',
        'tools/a200t_update.py', 'tools/serial_sd.py')]
    files += [APP.parent / (x+'.rpt') for x in
              ('timing','utilization','drc','route','cdc','cdc_details')]
    files += [ROOT/'build/loader'/f for f in ('timing.rpt','drc.rpt','route.rpt')]
    package = ROOT/'build/A200T_800p.zip'
    temp = package.with_suffix('.tmp')
    sums = []
    with ZipFile(temp, 'w', compression=ZIP_DEFLATED, compresslevel=4) as z:
        for f in files:
            data = f.read_bytes()
            name = f.relative_to(ROOT).as_posix()
            sums.append(f'{sha256(data).hexdigest()}  {name}\n')
            z.writestr(name, data)
        z.writestr('SHA256SUMS', ''.join(sums))
    with ZipFile(temp) as z:
        check(z.testzip() is None, 'Bundle CRC failed')
    temp.replace(package)
    (ROOT/'build/SHA256SUMS').write_text(''.join(
        f"{sha256(path.read_bytes()).hexdigest()}  {path.relative_to(ROOT).as_posix()}\n"
        for path in (APP, APP.with_suffix('.bit.json'), disk, package)))
    print(sha256(package.read_bytes()).hexdigest(), package)


if __name__ == '__main__':
    main()
