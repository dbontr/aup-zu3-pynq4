#!/usr/bin/python3
"""Expand the AUP-ZU3 SD root filesystem and provision persistent swap."""
import fcntl
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

DISK = '/dev/mmcblk0'
ROOT = '/dev/mmcblk0p2'
SWAP_BYTES = 512 * 1024 * 1024
# growpart can leave a final partial alignment unit unused.
ALIGNMENT_SECTORS = 2048


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(*args, allowed=(0,)):
    result = subprocess.run(args, text=True, stdout=subprocess.PIPE,
                            env={**os.environ, 'LC_ALL': 'C'})
    require(result.returncode in allowed,
            f'{args[0]} failed: status {result.returncode}: {result.stdout.strip()}')
    return result.stdout.strip()


def number(*args):
    return int(run(*args))


def geometry():
    """Read the on-disk partition table, not cached kernel geometry."""
    require(number('blockdev', '--getss', DISK) == 512, 'Expected 512-byte sectors')
    capacity = number('blockdev', '--getsz', DISK)
    require(0 < capacity <= 2**32, 'SD capacity is outside MBR limits')
    table = json.loads(run('sfdisk', '--json', DISK))['partitiontable']
    parts = table['partitions']
    require(table['label'] == 'dos' and table['unit'] == 'sectors' and
            table.get('sectorsize', 512) == 512 and len(parts) == 2,
            'Expected two MBR partitions')
    boot, root = parts
    require(boot['node'] == DISK + 'p1' and root['node'] == ROOT and
            boot['type'].lower() in ('b', '0b', 'c', '0c') and root['type'] == '83',
            'Unexpected SD partition types or order')
    start, size = root['start'], root['size']
    require(boot['start'] > 0 and boot['size'] > 0 and
            boot['start'] + boot['size'] <= start and size > 0 and
            start + size <= capacity, 'Invalid SD partition geometry')
    return capacity, start, size


def check_root():
    source, filesystem = run('findmnt', '-n', '-o', 'SOURCE,FSTYPE', '--target', '/').split()
    require(filesystem == 'ext4' and os.path.realpath(source) == ROOT,
            'Root is not the AUP-ZU3 SD ext4 partition')
    disk, root = os.stat(DISK), os.stat(ROOT)
    require(stat.S_ISBLK(disk.st_mode) and stat.S_ISBLK(root.st_mode) and
            root.st_rdev == os.stat('/').st_dev, 'Root block device does not match mounted root')


def fs_geometry():
    info = run('dumpe2fs', '-h', ROOT)
    count = re.search(r'^Block count:\s+(\d+)$', info, re.M)
    size = re.search(r'^Block size:\s+(\d+)$', info, re.M)
    require(count and size, 'Cannot determine ext4 filesystem geometry')
    blocks, block_size = int(count[1]), int(size[1])
    require(blocks > 0 and block_size in (1024, 2048, 4096), 'Invalid ext4 geometry')
    return blocks, block_size


def expand_root():
    capacity, start, previous = geometry()
    if capacity - start - previous >= ALIGNMENT_SECTORS:
        # Exit 1 means no growth is possible; exit 2 is an actual failure.
        run('growpart', '--fudge', '0', DISK, '2', allowed=(0, 1))
    new_capacity, new_start, sectors = geometry()
    require(new_capacity == capacity and new_start == start and sectors >= previous,
            'SD partition changed unexpectedly')
    require(capacity - start - sectors < ALIGNMENT_SECTORS,
            'Root partition did not expand to available capacity')
    if number('blockdev', '--getsz', ROOT) != sectors:
        run('partx', '--update', '--nr', '2', DISK)
    require(number('blockdev', '--getsz', ROOT) == sectors and
            int(Path('/sys/class/block/mmcblk0p2/start').read_text()) == start,
            'Kernel root partition geometry differs from disk')
    blocks, block_size = fs_geometry()
    target = sectors * 512 // block_size
    require(blocks <= target, 'Ext4 exceeds the root partition')
    if blocks != target:
        run('resize2fs', ROOT)
    blocks, actual_block_size = fs_geometry()
    require(actual_block_size == block_size and blocks == target,
            'Ext4 did not expand to the root partition size')
    print(f'ROOT_EXPANSION=PASS sectors={sectors} blocks={blocks}', flush=True)


def sync_directory(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def replace_text(path, content):
    require(path.is_file() and not path.is_symlink(), f'Invalid configuration file: {path}')
    if path.read_text() == content:
        return
    meta = path.stat()
    fd, name = tempfile.mkstemp(prefix=f'.{path.name}.', dir=path.parent)
    try:
        with os.fdopen(fd, 'w') as stream:
            os.fchmod(stream.fileno(), stat.S_IMODE(meta.st_mode))
            os.fchown(stream.fileno(), meta.st_uid, meta.st_gid)
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(name, path)
        sync_directory(path.parent)
    finally:
        Path(name).unlink(missing_ok=True)


def completion(environment, complete):
    lines = environment.read_text().splitlines()
    lines = [line for line in lines if not re.match(r'^\s*(?:export\s+)?RESIZED\s*=', line)]
    if complete:
        lines.append('RESIZED=1')
    replace_text(environment, '\n'.join(lines) + '\n')


def active_swap(path):
    # util-linux 2.39.3 selects columns with the argument to --show.
    return str(path) in run('swapon', '--show=NAME', '--noheadings', '--raw').splitlines()


def check_swap_file(path):
    meta = path.lstat()
    require(stat.S_ISREG(meta.st_mode) and meta.st_uid == 0 and meta.st_nlink == 1 and
            stat.S_IMODE(meta.st_mode) == 0o600 and meta.st_size == SWAP_BYTES,
            f'Unexpected swap file: {path}')
    require(run('blkid', '-p', '-s', 'TYPE', '-o', 'value', str(path)) == 'swap',
            'Swap file has no swap signature')


def configure_swap(path, fstab):
    swap_line = f'{path} none swap sw 0 0'
    # Validate the existing configuration before changing the swap file.
    lines = fstab.read_text().splitlines()
    for line in lines:
        fields = line.split()
        if fields and fields[0] == str(path):
            require(fields == swap_line.split(), 'Conflicting swap entry in /etc/fstab')
    stage = path.with_name('.pynq-swap.tmp')
    if stage.exists() or stage.is_symlink():
        meta = stage.lstat()
        require(stat.S_ISREG(meta.st_mode) and meta.st_uid == 0 and meta.st_nlink == 1 and
                not active_swap(stage), 'Unsafe interrupted swap staging file')
        stage.unlink()
    if not path.exists() and not path.is_symlink():
        fd = os.open(stage, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
        os.close(fd)
        try:
            run('fallocate', '-l', str(SWAP_BYTES), str(stage))
            run('mkswap', str(stage))
            check_swap_file(stage)
            with stage.open('rb') as stream:
                os.fsync(stream.fileno())
            # The service lock serializes initialization. Publish only a complete file.
            require(not path.exists() and not path.is_symlink(), 'Swap path appeared during initialization')
            os.rename(stage, path)
            sync_directory(path.parent)
        finally:
            stage.unlink(missing_ok=True)
    check_swap_file(path)
    if not active_swap(path):
        try:
            run('swapon', str(path))
        except RuntimeError:
            # systemd may have activated the same swap concurrently.
            if not active_swap(path):
                raise
    require(active_swap(path), 'Swap did not activate')
    lines = [line for line in lines if not line.split() or line.split()[0] != str(path)]
    lines.append(swap_line)
    replace_text(fstab, '\n'.join(lines) + '\n')
    print('SWAP=PASS', flush=True)


def initialize(environment, swap, fstab):
    require(os.geteuid() == 0, 'Root privileges required')
    check_root()
    completion(environment, False)
    expand_root()
    configure_swap(swap, fstab)
    completion(environment, True)
    print('FIRST_BOOT_RESIZE=PASS', flush=True)


if __name__ == '__main__':
    try:
        with open('/run/lock/aup-zu3-resizefs.lock', 'a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            initialize(Path('/etc/environment'), Path('/var/swap'), Path('/etc/fstab'))
    except (OSError, RuntimeError, ValueError, KeyError) as error:
        print(f'FIRST_BOOT_RESIZE=FAIL: {error}', file=sys.stderr)
        sys.exit(1)
