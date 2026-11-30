# @weight 1

busybox's unxz, xzcat and xz (archival/bbunzip.c's unxz_main and
libarchive's unpack_xz_stream), and zcat's xz (open_transformer.c's
setup_unzip_on_fd).  Every expectation is busybox 1.36.1's own output, run
in alpine 3.20, less the banner line its usage text starts with: alpine's
busybox for unxz, xzcat and zcat, and for xz the same release built with
CONFIG_XZ, which alpine leaves off.  A `|` marks the end of each line
written to standard output; `after:` is what a command run after shows.

## the fixtures

### the files, xz 5.8's .xz of them, and a run of an applet in a fresh directory

`hello` and `three` are text and `hello.xz` and `three.xz` xz's of them,
with its CRC64 check; `crc32.xz`, `sha.xz` and `none.xz` are `hello` with a
CRC32, a SHA-256 and no check, and `badcrc.xz` and `badcrc64.xz` are
`crc32.xz` and `hello.xz` with their check's first byte changed.
`big.xz` is 150000 bytes in blocks of 40000, and `short.xz` its first half.
`two.xz` is two streams, `pad.xz` the two with four zero bytes between
them, `trail.xz` a stream with text after it and `fdtrail.xz` one with
0xfd and text after it; `empty.xz` is the stream of nothing and
`plain.xz` is text.  `bcj.xz` and `delta.xz` are `hello` through xz's x86
and delta filters, and `dict.xz` through a dictionary of 128MB.
`hello.gz` is gzip's; `xzshort.gz` is xz's magic cut to its first two bytes,
and `xzwrong.gz` those two with four that are not the rest of it.  Each run
is in `/tmp/x-cu-xz/w`, made afresh from them: PRE runs before the applet,
with standard input the file IN (`-` for none), and POST after it, both
through the shell; MODE `c` shows the output's cksum instead of it.

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-xz && mkdir -p /tmp/x-cu-xz/w")) (def xz-f (fn (_ n) (string-append "/tmp/x-cu-xz/" n))) (file-write-all (xz-f "fx.b64") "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") (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-xz && base64 -d < fx.b64 | tar xzf -")) (def xz-home (Sys getcwd)) (def xz-sh (fn (_ cmd out) (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-xz/w && { " cmd "; } < /dev/null > " out " 2>&1")))))) (def xz-in (fn (_ name) (if (string=? name "-") "" (let ((fd (file-open-read (string-append "/tmp/x-cu-xz/w/" name))) (buf (str-make-raw 65536))) (let ((n (File read fd buf 65536))) (do (file-close fd) (pair buf n))))))) (def xz-shown (fn (_ mode) (if (string=? mode "c") (do (proc-run (list "/bin/sh" "-c" "cksum < /tmp/x-cu-xz/o > /tmp/x-cu-xz/sum")) (file-read-all (xz-f "sum"))) (Str8 replace "\n" "|\n" (file-read-all (xz-f "o")))))) (def xz-case (fn (_ in pre post mode argv) (do (xz-sh "cd /tmp/x-cu-xz && rm -rf w && mkdir w && cp -p fx/* w/" "/dev/null") (if (string=? pre "@") () (xz-sh pre "/dev/null")) (def xz-stdin (xz-in in)) (Sys chdir "/tmp/x-cu-xz/w") (sys-dup2 1 9) (sys-dup2 2 8) (def st (let ((oo (file-open-write (xz-f "o"))) (ee (file-open-write (xz-f "e")))) (do (sys-dup2 oo 1) (sys-dup2 ee 2) (def rs (cu-run argv xz-stdin)) (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee) rs))) (Sys chdir xz-home) (display (%str-concat (list (xz-shown mode) "stderr:\n" (file-read-all (xz-f "e")) "status " (cu-int->str st) "\n" (if (string=? post "@") "" (do (xz-sh post (xz-f "p")) (string-append "after:\n" (file-read-all (xz-f "p"))))))))))) (display "made"))
```
---
    made

## unxz and xzcat

### standard input to standard output; xzcat; -c with two files

```cu
(do (xz-case "hello.xz" "@" "@" "t" (list "unxz")) (xz-case "-" "@" "@" "t" (list "xzcat" "three.xz")) (xz-case "-" "@" "@" "t" (list "unxz" "-c" "hello.xz" "three.xz")))
```
---
```output
hello|
stderr:
status 0
one|
two|
three|
stderr:
status 0
hello|
one|
two|
three|
stderr:
status 0
```

### a file is replaced by FILE, its mode kept; -k keeps it; -c writes to standard output and keeps it

```cu
(do (xz-case "-" "chmod 640 hello.xz; rm hello" "ls -l hello* | awk '{print substr($1, 1, 10), $NF}'; cat hello" "t" (list "unxz" "hello.xz")) (xz-case "-" "rm hello" "ls hello*" "t" (list "unxz" "-k" "hello.xz")) (xz-case "-" "rm hello" "ls hello*" "t" (list "unxz" "-c" "hello.xz")))
```
---
```output
stderr:
status 0
after:
-rw-r----- hello
-rw-r--r-- hello.gz
hello
stderr:
status 0
after:
hello
hello.gz
hello.xz
hello|
stderr:
status 0
after:
hello.gz
hello.xz
```

### an output already there stays, and the input with it, unless -f

```cu
(do (xz-case "-" "@" "ls hello*; cat hello" "t" (list "unxz" "hello.xz")) (xz-case "-" "echo old > hello" "ls hello*; cat hello" "t" (list "unxz" "-f" "hello.xz")))
```
---
```output
stderr:
unxz: can't open 'hello': File exists
status 1
after:
hello
hello.gz
hello.xz
hello
stderr:
status 0
after:
hello
hello.gz
hello
```

### a name without .xz, and one that is not there; the next name is still taken

```cu
(do (xz-case "-" "@" "ls hello*" "t" (list "unxz" "hello")) (xz-case "-" "rm hello" "ls hello*" "t" (list "unxz" "nothere.xz" "hello.xz")))
```
---
```output
stderr:
unxz: hello: unknown suffix - ignored
status 1
after:
hello
hello.gz
hello.xz
stderr:
unxz: nothere.xz: No such file or directory
status 1
after:
hello
hello.gz
```

### streams one after another, zero bytes between them; text after the last; a byte 0xfd after it; the stream of nothing

```cu
(do (xz-case "-" "@" "@" "t" (list "xzcat" "two.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "pad.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "trail.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "fdtrail.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "empty.xz")))
```
---
```output
hello|
one|
two|
three|
stderr:
status 0
hello|
one|
two|
three|
stderr:
status 0
hello|
stderr:
status 0
hello|
stderr:
xzcat: corrupted data
status 1
stderr:
status 0
```

### the check: CRC64, CRC32, SHA-256, none; a CRC32 that does not match, and a CRC64

```cu
(do (xz-case "-" "@" "@" "t" (list "xzcat" "hello.xz" "crc32.xz" "sha.xz" "none.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "badcrc.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "badcrc64.xz")))
```
---
```output
hello|
hello|
hello|
hello|
stderr:
status 0
hello|
stderr:
xzcat: corrupted data
status 1
hello|
stderr:
status 0
```

### four blocks, 150000 bytes out

```cu
(do (xz-case "-" "@" "cksum big; ls big*" "t" (list "unxz" "big.xz")))
```
---
```output
stderr:
status 0
after:
783874320 150000 big
big
```

### bad data: busybox's words and status 1, the output file taken away; filters, and a dictionary past 64MB

```cu
(do (xz-case "-" "@" "ls plain*" "t" (list "unxz" "plain.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "bcj.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "delta.xz")) (xz-case "-" "@" "@" "t" (list "xzcat" "dict.xz")))
```
---
```output
stderr:
status 0
after:
plain
stderr:
xzcat: corrupted data
status 1
stderr:
xzcat: corrupted data
status 1
stderr:
xzcat: corrupted data
status 1
```

### data cut short: what was decoded written, the output file taken away, the next name still taken

```cu
(do (xz-case "-" "@" "ls big* short*" "t" (list "unxz" "short.xz")) (xz-case "-" "@" "@" "c" (list "xzcat" "short.xz")) (xz-case "-" "rm hello" "ls hello* short*" "t" (list "unxz" "short.xz" "hello.xz")))
```
---
```output
stderr:
unxz: corrupted data
status 1
after:
big.xz
short.xz
4165268727 80000
stderr:
xzcat: corrupted data
status 1
stderr:
unxz: corrupted data
status 1
after:
hello
hello.gz
short.xz
```

### -t reads the data and writes nothing

```cu
(do (xz-case "-" "@" "ls hello*" "t" (list "unxz" "-t" "hello.xz")) (xz-case "-" "@" "@" "t" (list "unxz" "-t" "short.xz")))
```
---
```output
stderr:
status 0
after:
hello
hello.gz
hello.xz
stderr:
unxz: corrupted data
status 1
```

### standard input that is not xz data, and none at all

```cu
(do (xz-case "plain.xz" "@" "@" "t" (list "unxz")) (xz-case "-" "@" "@" "t" (list "xzcat")))
```
---
```output
stderr:
status 0
stderr:
status 0
```

## xz

### without -d or -t, the usage text, whatever else is given

```cu
(do (xz-case "-" "@" "@" "t" (list "xz")) (xz-case "-" "@" "ls hello*" "t" (list "xz" "-c" "hello.xz")))
```
---
```output
stderr:
Usage: xz -d [-cfk] [FILE]...

Decompress FILEs (or stdin)

	-d	Decompress
	-c	Write to stdout
	-f	Force
	-k	Keep input files
	-t	Test integrity
status 1
stderr:
Usage: xz -d [-cfk] [FILE]...

Decompress FILEs (or stdin)

	-d	Decompress
	-c	Write to stdout
	-f	Force
	-k	Keep input files
	-t	Test integrity
status 1
after:
hello
hello.gz
hello.xz
```

### -d replaces a file by FILE; -k keeps it; -c writes two to standard output; standard input

```cu
(do (xz-case "-" "rm hello" "ls hello*; cat hello" "t" (list "xz" "-d" "hello.xz")) (xz-case "-" "rm hello" "ls hello*" "t" (list "xz" "-dk" "hello.xz")) (xz-case "-" "@" "ls hello*" "t" (list "xz" "-dc" "hello.xz" "three.xz")) (xz-case "hello.xz" "@" "@" "t" (list "xz" "-d")))
```
---
```output
stderr:
status 0
after:
hello
hello.gz
hello
stderr:
status 0
after:
hello
hello.gz
hello.xz
hello|
one|
two|
three|
stderr:
status 0
after:
hello
hello.gz
hello.xz
hello|
stderr:
status 0
```

### an output already there is refused, and -f replaces it; a name without .xz

```cu
(do (xz-case "-" "@" "ls hello*" "t" (list "xz" "-d" "hello.xz")) (xz-case "-" "@" "ls hello*; cat hello" "t" (list "xz" "-df" "hello.xz")) (xz-case "-" "@" "ls hello*" "t" (list "xz" "-d" "hello")))
```
---
```output
stderr:
xz: can't open 'hello': File exists
status 1
after:
hello
hello.gz
hello.xz
stderr:
status 0
after:
hello
hello.gz
hello
stderr:
xz: hello: unknown suffix - ignored
status 1
after:
hello
hello.gz
hello.xz
```

### -t checks and keeps the file, alone or with -d; text and cut-short data

```cu
(do (xz-case "-" "@" "ls hello*" "t" (list "xz" "-t" "hello.xz")) (xz-case "-" "@" "ls hello*" "t" (list "xz" "-dt" "hello.xz")) (xz-case "-" "@" "ls plain*" "t" (list "xz" "-d" "plain.xz")) (xz-case "-" "@" "@" "t" (list "xz" "-t" "short.xz")))
```
---
```output
stderr:
status 0
after:
hello
hello.gz
hello.xz
stderr:
status 0
after:
hello
hello.gz
hello.xz
stderr:
status 0
after:
plain
stderr:
xz: corrupted data
status 1
```

## zcat

### xz data, as zcat reads gzip's; both in one run

```cu
(do (xz-case "-" "@" "@" "t" (list "zcat" "hello.xz")) (xz-case "-" "@" "@" "t" (list "zcat" "hello.gz" "two.xz")))
```
---
```output
hello|
stderr:
status 0
hello|
hello|
one|
two|
three|
stderr:
status 0
```

### the xz magic cut short, and its first two bytes with others after them

```cu
(do (xz-case "-" "@" "@" "t" (list "zcat" "xzshort.gz")) (xz-case "-" "@" "@" "t" (list "zcat" "xzwrong.gz")))
```
---
```output
stderr:
zcat: short read
status 1
stderr:
zcat: no gzip/bzip2/xz magic
status 1
```
