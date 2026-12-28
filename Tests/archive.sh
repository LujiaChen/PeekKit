#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
REPORT="${1:-$ROOT/.build/test-results/Archive-Validation.json}"
mkdir -p "$(dirname "$REPORT")"
TEMP="$(mktemp -d "${TMPDIR:-/tmp}/peekkit-archive.XXXXXX")"
trap 'chmod -R u+rwX "$TEMP" 2>/dev/null || true; rm -rf "$TEMP"' EXIT
python3 - "$TEMP" <<'PY'
import io,tarfile,zipfile,pathlib,sys,subprocess,struct,gzip
r=pathlib.Path(sys.argv[1])
for suffix,mode in [('tar','w'),('tar.gz','w:gz'),('tar.bz2','w:bz2'),('tar.xz','w:xz')]:
 with tarfile.open(r/('valid.'+suffix),mode) as a:
  t=tarfile.TarInfo('nested/你好.txt');t.size=5;a.addfile(t,io.BytesIO(b'hello'))
with zipfile.ZipFile(r/'valid.zip','w',compression=zipfile.ZIP_DEFLATED) as a:a.writestr('nested/你好.txt',b'hello')
with zipfile.ZipFile(r/'empty.zip','w'):pass
with zipfile.ZipFile(r/'absolute.zip','w') as a:a.writestr('/tmp/evil',b'x')
with zipfile.ZipFile(r/'duplicate.zip','w') as a:a.writestr('x',b'x');a.writestr('x',b'y')
for name,path,kind,size in [('traversal','../evil',tarfile.REGTYPE,1),('symlink','link',tarfile.SYMTYPE,0),('hardlink','link',tarfile.LNKTYPE,0),('fifo','pipe',tarfile.FIFOTYPE,0),('deep','/'.join(['d']*65),tarfile.DIRTYPE,0),('huge','huge',tarfile.REGTYPE,33*1024*1024)]:
 with tarfile.open(r/(name+'.tar'),'w') as a:
  t=tarfile.TarInfo(path);t.type=kind;t.size=size;t.linkname='target'
  if name=='huge':a.fileobj.write(t.tobuf())
  else:a.addfile(t,io.BytesIO(b'x') if size else None)
with tarfile.open(r/'many.tar','w') as a:
 for i in range(20001):a.addfile(tarfile.TarInfo(str(i)))
with zipfile.ZipFile(r/'bomb.zip','w',compression=zipfile.ZIP_DEFLATED) as a:a.writestr('bomb',b'0'*(33*1024*1024))
(r/'corrupt.zip').write_bytes(b'PKxxjunk')
b=(r/'valid.zip').read_bytes();(r/'truncated.zip').write_bytes(b[:len(b)//2])
with (r/'oversize.zip').open('wb') as f:f.truncate(64*1024*1024+1)
with tarfile.open(r/'large.tar','w') as a:
 for i in range(5000):a.addfile(tarfile.TarInfo('directory/'+str(i)))
with tarfile.open(r/'empty.tar','w'):pass
(r/'truncated.tar').write_bytes((r/'valid.tar').read_bytes()[:600])
(r/'truncated.tgz').write_bytes((r/'valid.tar.gz').read_bytes()[:-8])
with tarfile.open(r/'metadata.tar','w') as a:
 t=tarfile.TarInfo('pax');t.type=tarfile.XHDTYPE;t.size=32769;a.addfile(t,io.BytesIO(b'x'*32769))
with gzip.open(r/'headerbomb.tgz','wb') as f:
 for _ in range(129):f.write(b'0'*(1024*1024))
b=bytearray((r/'valid.zip').read_bytes());b[8:10]=struct.pack('<H',14);(r/'localmethod.zip').write_bytes(b)
b=bytearray((r/'valid.zip').read_bytes());start=30+struct.unpack_from('<H',b,26)[0]+struct.unpack_from('<H',b,28)[0];b[start]^=255;(r/'crc.zip').write_bytes(b)
with zipfile.ZipFile(r/'large.zip','w',compression=zipfile.ZIP_DEFLATED) as a:a.writestr('large.txt',b'0'*(8*1024*1024))
b=bytearray((r/'valid.tar').read_bytes());b[0]^=1;(r/'checksum.tar').write_bytes(b)
with tarfile.open(r/'conflict.tar','w') as a:
 a.addfile(tarfile.TarInfo('file'));a.addfile(tarfile.TarInfo('file/child'))
(r/'secret.txt').write_text('secret');subprocess.run(['/usr/bin/zip','-q','-P','fixture-password',str(r/'encrypted.zip'),'secret.txt'],cwd=r,check=True)
import bz2
with gzip.open(r/'app.log.gz','wb') as f:f.write(b'log line 1\n')
# Everyday archives: links, git's global header, macOS extended attributes, sibling folders sharing a prefix.
def tar(name,entries,**kw):
 with tarfile.open(r/name,'w:gz' if name.endswith('gz') else 'w',**kw) as a:
  for path,kind,body,link,pax in entries:
   t=tarfile.TarInfo(path);t.type=kind;t.size=len(body);t.linkname=link;t.pax_headers=pax;a.addfile(t,io.BytesIO(body))
R,S,H=tarfile.REGTYPE,tarfile.SYMTYPE,tarfile.LNKTYPE
tar('links.tar',[('a.txt',R,b'hello','',{}),('sym',S,b'','../../etc/passwd',{}),('hard',H,b'','a.txt',{})])
tar('longlink-gnu.tar',[('sym',S,b'','t'*300,{})],format=tarfile.GNU_FORMAT)
tar('longlink-pax.tar',[('sym',S,b'','t'*300,{})],format=tarfile.PAX_FORMAT)
tar('bidilink.tar',[('sym',S,b'','a\u202egnp.exe',{})])
tar('linkconflict.tar',[('d',S,b'','/tmp',{}),('d/child',R,b'x','',{})])
tar('git.tar.gz',[('p/a.txt',R,b'hello','',{})],format=tarfile.PAX_FORMAT,pax_headers={'comment':'a'*40})
def pax(name,kind,records):
 # tarfile cannot write raw header blocks through addfile's own PAX handling, so emit them directly.
 body=b''
 for key,value in records:
  rest=b' '+key+b'='+value+b'\n';n=len(rest)+1
  while len(str(n))+len(rest)!=n:n=len(str(n))+len(rest)
  body+=str(n).encode()+rest
 with tarfile.open(r/name,'w',format=tarfile.USTAR_FORMAT) as a:
  h=tarfile.TarInfo('pax');h.type=kind;h.size=len(body);a.addfile(h,io.BytesIO(body))
  t=tarfile.TarInfo('a.txt');t.size=5;a.addfile(t,io.BytesIO(b'hello'))
pax('xattr.tar',b'x',[(b'SCHILY.xattr.com.apple.quarantine',b'0081;\xff\n12 size=9\n'),(b'LIBARCHIVE.xattr.com.apple.quarantine',b'MDA4MQ')])
pax('paxsize.tar',b'x',[(b'size',b'9')])
pax('paxsparse.tar',b'x',[(b'GNU.sparse.realsize',b'999999999')])
pax('globalpath.tar',b'g',[(b'path',b'../evil')])
b=bytearray((r/'links.tar').read_bytes());i=1024;assert b[i:i+3]==b'sym';b[i+124:i+136]=b'00000000001\0';b[i+148:i+156]=b' '*8;b[i+148:i+156]=b'%06o\0 '%sum(b[i:i+512]);(r/'linkpayload.tar').write_bytes(b)
def ziplink(name,target):
 with zipfile.ZipFile(r/name,'w',compression=zipfile.ZIP_DEFLATED) as a:
  a.writestr('a.txt',b'hello');z=zipfile.ZipInfo('sym');z.create_system=3;z.external_attr=0o120777<<16;a.writestr(z,target)
ziplink('links.zip','../../etc/passwd');ziplink('linkbomb.zip','t'*5000)
(r/'mac').mkdir();(r/'mac/a.txt').write_text('hello');subprocess.run(['/usr/bin/xattr','-w','com.apple.quarantine','0081;0;Test;',str(r/'mac/a.txt')],check=True)
subprocess.run(['/usr/bin/tar','-czf',str(r/'mac.tgz'),'mac'],cwd=r,check=True)
(r/'mac/sym').symlink_to('a.txt');subprocess.run(['/usr/bin/zip','-qry',str(r/'mac.zip'),'mac'],cwd=r,check=True)
with gzip.open(r/'big.log.gz','wb') as f:f.write(b'log line\n'*(4*1024*1024))
with gzip.open(r/'bigzeros.bin.gz','wb') as f:f.write(bytes(33*1024*1024))
with gzip.open(r/'zeros.bin.gz','wb') as f:f.write(bytes(4096))
(r/'inner.gz').write_bytes((r/'valid.tar.gz').read_bytes())
(r/'dump.sql.bz2').write_bytes(bz2.compress(b'SELECT 1;\n'))
PY
python3 "$ROOT/Tests/make-sevenzip.py" "$TEMP"
cp "$ROOT/Tests/fixtures/"*.7z "$TEMP/"
xcrun swiftc -O -swift-version 5 -I "$ROOT/Vendor/LibArchive" -I "$ROOT/Vendor/Lzma" -module-cache-path "$TEMP/cache" -parse-as-library "$ROOT/Sources/ArchiveReader.swift" "$ROOT/Sources/SevenZipReader.swift" "$ROOT/Sources/FolderAnalysis.swift" "$ROOT/Sources/LocalFilePolicy.swift" "$ROOT/Tests/ArchiveTests.swift" -o "$TEMP/tests"
"$TEMP/tests" "$TEMP" "$REPORT"
