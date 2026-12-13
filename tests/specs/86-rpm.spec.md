# @weight 1

busybox's rpm and rpm2cpio (archival/rpm.c).  Every expectation is busybox
1.36.1's own output, built from its defconfig and run in alpine with TZ=UTC,
less the banner line its usage text starts with.  A `|` marks the end of each
line written to standard output; mode `c` shows the output's cksum instead,
and `after:` what a command run in the directory after shows.  rpm -i of a
binary package installs at /, so it is the Linux leg's
(tests/linux/specs/99-rpm.spec.md); here it installs a source package.

## the fixtures

### rpm 4.19's packages of one small spec, and a run of an applet in a fresh directory

`hello.gz.rpm`, `hello.bz2.rpm`, `hello.xz.rpm`, `hello.lzma.rpm` and
`hello.zst.rpm` are one package, noarch, its payload through gzip, bzip2, xz,
lzma and zstd; `hello.src.rpm` is its source rpm.  It holds a program, a link
to it, a configuration file and a documentation file, is relocatable under
/usr, and was built at 1700000000.  `cut.rpm` is the first 200 bytes of
`hello.gz.rpm` and `cut-store.rpm` its first 1000; `text.rpm` is text.  Each
run is in `/tmp/x-cu-rpm/w`, made afresh from them, with standard input the
file IN (`-` for none) on descriptor 0, as busybox seeks it.

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-rpm && mkdir -p /tmp/x-cu-rpm/w")) (Sys setenv "TZ" "UTC") (def rp-f (fn (_ n) (string-append "/tmp/x-cu-rpm/" n))) (file-write-all (rp-f "fx.b64") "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") (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-rpm && base64 -d < fx.b64 | tar xzf -")) (def rp-home (Sys getcwd)) (def rp-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-rpm/w && { " cmd "; } < /dev/null > /dev/null 2>&1")))))) (def rp-shown (fn (_ mode) (if (string=? mode "c") (do (proc-run (list "/bin/sh" "-c" "cksum < /tmp/x-cu-rpm/o > /tmp/x-cu-rpm/sum")) (file-read-all (rp-f "sum"))) (Str8 replace "\n" "|\n" (file-read-all (rp-f "o")))))) (def rp-case (fn (_ in mode argv) (do (rp-sh "cd /tmp/x-cu-rpm && rm -rf w && mkdir w && cp -p fx/* w/") (Sys chdir "/tmp/x-cu-rpm/w") (sys-dup2 0 7) (sys-dup2 1 9) (sys-dup2 2 8) (def st (let ((ii (file-open-read (if (string=? in "-") "/dev/null" in))) (oo (file-open-write (rp-f "o"))) (ee (file-open-write (rp-f "e")))) (do (sys-dup2 ii 0) (sys-dup2 oo 1) (sys-dup2 ee 2) (def rs (cu-run argv "")) (sys-dup2 7 0) (sys-dup2 9 1) (sys-dup2 8 2) (file-close ii) (file-close oo) (file-close ee) rs))) (Sys chdir rp-home) (display (%str-concat (list (rp-shown mode) "stderr:\n" (file-read-all (rp-f "e")) "status " (cu-int->str st) "\n")))))) (def rp-after (fn (_ cmd) (do (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-rpm/w && { " cmd "; } < /dev/null > /tmp/x-cu-rpm/p 2>&1")))) (display (string-append "after:\n" (file-read-all (rp-f "p"))))))) (display "made"))
```
---
    made

## rpm -qp and what it names

### the name, version and release

```cu
(rp-case "-" "t" (list "rpm" "-qp" "hello.gz.rpm"))
```
---
```output
hello-1.2-3|
stderr:
status 0
```

### two packages, the second a source rpm

```cu
(rp-case "-" "t" (list "rpm" "-qp" "hello.gz.rpm" "hello.src.rpm"))
```
---
```output
hello-1.2-3|
hello-1.2-3|
stderr:
status 0
```

### -qpi: the header's information, the build date in UTC

```cu
(rp-case "-" "t" (list "rpm" "-qpi" "hello.gz.rpm"))
```
---
```output
Name        : hello|
Version     : 1.2|
Release     : 3|
Group       : Applications/Text|
Size        : 52|
License     : MIT|
Source RPM  : hello-1.2-3.src.rpm|
Build Date  : Tue 14 Nov 2023 22:13:20 UTC|
Build Host  : oracle.invalid|
Relocations : /usr|
Vendor      : x-coreutils|
URL         : https://example.invalid/hello|
Summary     : A small package for the rpm applet's cases|
Description :|
A package with a program, a config file, a doc file|
and a link, built for x-coreutils' rpm cases.|
stderr:
status 0
```

### -qpi of a source rpm: no source rpm of its own

```cu
(rp-case "-" "t" (list "rpm" "-qpi" "hello.src.rpm"))
```
---
```output
Name        : hello|
Version     : 1.2|
Release     : 3|
Group       : Applications/Text|
Size        : 840|
License     : MIT|
Source RPM  : (none)|
Build Date  : Tue 14 Nov 2023 22:13:20 UTC|
Build Host  : oracle.invalid|
Relocations : (not relocatable)|
Vendor      : x-coreutils|
URL         : https://example.invalid/hello|
Summary     : A small package for the rpm applet's cases|
Description :|
A package with a program, a config file, a doc file|
and a link, built for x-coreutils' rpm cases.|
stderr:
status 0
```

### -qpl: every file

```cu
(rp-case "-" "t" (list "rpm" "-qpl" "hello.xz.rpm"))
```
---
```output
/etc/hello.conf|
/usr/bin/hello|
/usr/bin/hi|
/usr/share/doc/hello/README|
stderr:
status 0
```

### -qpd: the documentation

```cu
(rp-case "-" "t" (list "rpm" "-qpd" "hello.gz.rpm"))
```
---
```output
/usr/share/doc/hello/README|
stderr:
status 0
```

### -qpc: the configuration files

```cu
(rp-case "-" "t" (list "rpm" "-qpc" "hello.gz.rpm"))
```
---
```output
/etc/hello.conf|
stderr:
status 0
```

### -qpdc: both

```cu
(rp-case "-" "t" (list "rpm" "-qpdc" "hello.gz.rpm"))
```
---
```output
/etc/hello.conf|
/usr/share/doc/hello/README|
stderr:
status 0
```

### -qpil: the information, then the files

```cu
(rp-case "-" "t" (list "rpm" "-qpil" "hello.gz.rpm"))
```
---
```output
Name        : hello|
Version     : 1.2|
Release     : 3|
Group       : Applications/Text|
Size        : 52|
License     : MIT|
Source RPM  : hello-1.2-3.src.rpm|
Build Date  : Tue 14 Nov 2023 22:13:20 UTC|
Build Host  : oracle.invalid|
Relocations : /usr|
Vendor      : x-coreutils|
URL         : https://example.invalid/hello|
Summary     : A small package for the rpm applet's cases|
Description :|
A package with a program, a config file, a doc file|
and a link, built for x-coreutils' rpm cases.|
/etc/hello.conf|
/usr/bin/hello|
/usr/bin/hi|
/usr/share/doc/hello/README|
stderr:
status 0
```

### -qip: the letters' order after q does not matter

```cu
(rp-case "-" "t" (list "rpm" "-qip" "hello.gz.rpm"))
```
---
```output
Name        : hello|
Version     : 1.2|
Release     : 3|
Group       : Applications/Text|
Size        : 52|
License     : MIT|
Source RPM  : hello-1.2-3.src.rpm|
Build Date  : Tue 14 Nov 2023 22:13:20 UTC|
Build Host  : oracle.invalid|
Relocations : /usr|
Vendor      : x-coreutils|
URL         : https://example.invalid/hello|
Summary     : A small package for the rpm applet's cases|
Description :|
A package with a program, a config file, a doc file|
and a link, built for x-coreutils' rpm cases.|
stderr:
status 0
```

### -q -p -l as words of their own

```cu
(rp-case "-" "t" (list "rpm" "-q" "-p" "-l" "hello.gz.rpm"))
```
---
```output
/etc/hello.conf|
/usr/bin/hello|
/usr/bin/hi|
/usr/share/doc/hello/README|
stderr:
status 0
```

## rpm refusals

### -qi without p is no query

```cu
(rp-case "-" "t" (list "rpm" "-qi" "hello.gz.rpm"))
```
---
```output
stderr:
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### -piq: q after another letter

```cu
(rp-case "-" "t" (list "rpm" "-piq" "hello.gz.rpm"))
```
---
```output
stderr:
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### -iq: q after i

```cu
(rp-case "-" "t" (list "rpm" "-iq" "hello.gz.rpm"))
```
---
```output
stderr:
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### -qp without a package

```cu
(rp-case "-" "t" (list "rpm" "-qp"))
```
---
```output
stderr:
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### no options

```cu
(rp-case "-" "t" (list "rpm" "hello.gz.rpm"))
```
---
```output
stderr:
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### a letter rpm does not take

```cu
(rp-case "-" "t" (list "rpm" "-qpz" "hello.gz.rpm"))
```
---
```output
stderr:
rpm: unrecognized option: z
Usage: rpm -i PACKAGE.rpm; rpm -qp[ildc] PACKAGE.rpm

Manipulate RPM packages

Commands:
	-i	Install package
	-qp	Query package
	-qpi	Show information
	-qpl	List contents
	-qpd	List documents
	-qpc	List config files
status 1
```

### not an rpm: its header's magic

```cu
(rp-case "-" "t" (list "rpm" "-qp" "text.rpm"))
```
---
```output
stderr:
rpm: invalid RPM header magic in 'text.rpm'
status 1
```

### cut inside its index

```cu
(rp-case "-" "t" (list "rpm" "-qp" "cut.rpm"))
```
---
```output
stderr:
rpm: short read
status 1
```

### cut inside the main header's store

```cu
(rp-case "-" "t" (list "rpm" "-qp" "cut-store.rpm"))
```
---
```output
stderr:
rpm: short read
status 1
```

### a package that is not there, after one that is

```cu
(rp-case "-" "t" (list "rpm" "-qp" "hello.gz.rpm" "nothere.rpm"))
```
---
```output
hello-1.2-3|
stderr:
rpm: can't open 'nothere.rpm': No such file or directory
status 1
```

## rpm2cpio

### a gzip payload, the cpio archive's cksum

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.gz.rpm"))
```
---
```output
2581787484 704
stderr:
status 0
```

### a bzip2 payload

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.bz2.rpm"))
```
---
```output
2581787484 704
stderr:
status 0
```

### an xz payload

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.xz.rpm"))
```
---
```output
2581787484 704
stderr:
status 0
```

### an lzma payload, chosen by the header's payload compressor

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.lzma.rpm"))
```
---
```output
2581787484 704
stderr:
status 0
```

### a source rpm

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.src.rpm"))
```
---
```output
530603922 1088
stderr:
status 0
```

### standard input, a file

```cu
(rp-case "hello.gz.rpm" "c" (list "rpm2cpio"))
```
---
```output
2581787484 704
stderr:
status 0
```

### only the first word is read

```cu
(rp-case "-" "c" (list "rpm2cpio" "hello.xz.rpm" "nothere.rpm"))
```
---
```output
2581787484 704
stderr:
status 0
```

## rpm2cpio refusals

### a zstd payload: no magic busybox knows

```cu
(rp-case "-" "t" (list "rpm2cpio" "hello.zst.rpm"))
```
---
```output
stderr:
rpm2cpio: no gzip/bzip2/xz magic
status 1
```

### not an rpm

```cu
(rp-case "-" "t" (list "rpm2cpio" "text.rpm"))
```
---
```output
stderr:
rpm2cpio: invalid RPM header magic in 'text.rpm'
status 1
```

### not an rpm, on standard input: busybox names standard output

```cu
(rp-case "text.rpm" "t" (list "rpm2cpio"))
```
---
```output
stderr:
rpm2cpio: invalid RPM header magic in 'standard output'
status 1
```

### cut inside its index

```cu
(rp-case "-" "t" (list "rpm2cpio" "cut.rpm"))
```
---
```output
stderr:
rpm2cpio: short read
status 1
```

### cut inside the main header's store

```cu
(rp-case "-" "t" (list "rpm2cpio" "cut-store.rpm"))
```
---
```output
stderr:
rpm2cpio: short read
status 1
```

### standard input empty

```cu
(rp-case "-" "t" (list "rpm2cpio"))
```
---
```output
stderr:
rpm2cpio: short read
status 1
```

### a word with a dash is a name, as no option is read

```cu
(rp-case "-" "t" (list "rpm2cpio" "-x"))
```
---
```output
stderr:
rpm2cpio: can't open '-x': No such file or directory
status 1
```

## rpm -i of a source package, which installs in the directory the run is in

### the spec, its mode, time and bytes, and nothing left beside it

```cu
(do (rp-case "-" "t" (list "rpm" "-i" "hello.src.rpm")) (rp-after "ls -ld hello.spec | cut -c1-10; date -r hello.spec +%s; cksum < hello.spec; ls | LC_ALL=C sort"))
```
---
```output
stderr:
status 0
after:
-rw-r--r--
1797133653
2155167867 840
cut-store.rpm
cut.rpm
hello.bz2.rpm
hello.gz.rpm
hello.lzma.rpm
hello.spec
hello.src.rpm
hello.xz.rpm
hello.zst.rpm
text.rpm
```

### installed twice: the spec replaced

```cu
(do (rp-case "-" "t" (list "rpm" "-i" "hello.src.rpm" "hello.src.rpm")) (rp-after "cksum < hello.spec; ls | LC_ALL=C sort"))
```
---
```output
stderr:
status 0
after:
2155167867 840
cut-store.rpm
cut.rpm
hello.bz2.rpm
hello.gz.rpm
hello.lzma.rpm
hello.spec
hello.src.rpm
hello.xz.rpm
hello.zst.rpm
text.rpm
```

### -qi of a package that is not there: it is opened before the usage

```cu
(rp-case "-" "t" (list "rpm" "-qi" "nothere.rpm"))
```
---
```output
stderr:
rpm: can't open 'nothere.rpm': No such file or directory
status 1
```

### -i of text

```cu
(rp-case "-" "t" (list "rpm" "-i" "text.rpm"))
```
---
```output
stderr:
rpm: invalid RPM header magic in 'text.rpm'
status 1
```

### -i of a package that is not there

```cu
(rp-case "-" "t" (list "rpm" "-i" "nothere.rpm"))
```
---
```output
stderr:
rpm: can't open 'nothere.rpm': No such file or directory
status 1
```
