"""Select the A200T source and its matching simulator disk."""
from pathlib import Path
import os


def configure(root):
    root = Path(root).resolve()
    target = root / 'build/development.img'
    requested = os.environ.get('JMR_CARD_IMG')
    if requested and Path(requested).resolve() != target:
        raise RuntimeError('The A200T GUI uses build/development.img; unset JMR_CARD_IMG to use it.')
    if not target.is_file():
        raise RuntimeError('The A200T image is missing. Run make disk from the project root.')
    from tools.make_sd_image import open_volume
    from functional_model.toolbox_rom import unpack_rom
    from functional_model.jsb_format import ProgramImage, FLAG_TOOLBOX
    from tools.toolbox_linker import prefix_bytes
    volume = open_volume(target)
    for name in ('TOOLBOX.ROM', 'TOOLBOX.LNK', 'SYSTEM.SYS'):
        actual = volume.read_file(name)
        if actual != (root / 'storage' / name).read_bytes():
            raise RuntimeError('The A200T disk has a different ' + name + '; update source and disk together. Existing disk preserved.')
    payload = unpack_rom(volume.read_file('TOOLBOX.ROM'))
    for name, _ in volume.list_root_info():
        if name.upper().endswith('.JSH'):
            image = ProgramImage(volume.read_file(name))
            if image.flags & FLAG_TOOLBOX and prefix_bytes(image) != payload:
                raise RuntimeError(name + ' does not match the Toolbox on the A200T disk. Existing disk preserved.')
    os.environ['JMR_CARD_IMG'] = str(target)
    os.environ['JMR_FINDER'] = 'program'
    import runtime.backend as backend
    import runtime.sim_backend as sim
    backend.CARD_IMG = target
    return {'source': root, 'disk': target, 'simulator': sim._SYNTH}
