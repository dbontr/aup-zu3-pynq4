import importlib.util
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from unittest.mock import patch
spec=importlib.util.spec_from_file_location('verify',Path(__file__).with_name('verify-first-boot.py'))
v=importlib.util.module_from_spec(spec);spec.loader.exec_module(v)
class Tests(unittest.TestCase):
    def setUp(self):
        self.table={'label':'dos','unit':'sectors','sectorsize':512,'partitions':[{'node':v.BOOT,'start':8192,'size':204800},{'node':v.ROOT,'start':212992,'size':1024000}]}
        self.env='FOO=bar\nRESIZED=1\n';self.fstab='LABEL=PYNQ /boot vfat defaults,nofail 0 2\n/var/swap none swap sw 0 0\n';self.fs='Block count: 128000\nBlock size: 4096'
    def geom(self,cap=1236992,start=212992,size=1024000,fs=None):
        with redirect_stdout(StringIO()):v.partition_geometry(self.table,cap,start,size,fs or self.fs)
    def config(self,env=None,fstab=None,swaps='/var/swap'):
        with redirect_stdout(StringIO()):v.configuration(self.env if env is None else env,self.fstab if fstab is None else fstab,swaps)
    def test_positive(self): self.geom(); self.config()
    def test_partial_alignment(self): self.geom(cap=1236992+2047)
    def test_no_expansion(self):
        with self.assertRaises(RuntimeError): self.geom(cap=1236992+2048)
    def test_kernel_geometry_mismatch(self):
        with self.assertRaises(RuntimeError): self.geom(size=1023992)
    def test_incomplete_ext4(self):
        with self.assertRaises(RuntimeError): self.geom(fs='Block count: 127999\nBlock size: 4096')
    def test_overlap(self):
        self.table['partitions'][0]['size']+=1
        with self.assertRaises(RuntimeError): self.geom()
    def test_missing_marker(self):
        with self.assertRaises(RuntimeError): self.config(env='FOO=bar')
    def test_duplicate_marker(self):
        with self.assertRaises(RuntimeError): self.config(env=self.env+'RESIZED=1\n')
    def test_duplicate_swap(self):
        with self.assertRaises(RuntimeError): self.config(fstab=self.fstab+'/var/swap none swap sw 0 0\n')
    def test_swap_query_uses_explicit_show_columns(self):
        with patch.object(v, 'run', return_value='/var/swap') as run:
            self.config(swaps=v.active_swap_names())
            run.assert_called_once_with('swapon', '--show=NAME', '--noheadings', '--raw')
    def test_inactive_swap(self):
        with self.assertRaises(RuntimeError): self.config(swaps='/dev/zram0')
    def test_missing_boot(self):
        with self.assertRaises(RuntimeError): self.config(fstab='/var/swap none swap sw 0 0\n')
    def test_duplicate_boot(self):
        with self.assertRaises(RuntimeError): self.config(fstab=self.fstab+'LABEL=PYNQ /boot vfat defaults 0 2\n')
if __name__=='__main__':unittest.main()
