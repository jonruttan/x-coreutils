# @weight 1

busybox's lzop (archival/lzop.c's lzop_main through bbunzip.c's
bbunpack).  Every expectation is busybox 1.36.1's own output, run in alpine
3.20.  A `|` marks the end of each line written to standard output; `after:`
is what a command run after shows.

## the fixtures

### the files, lzop's .lzo of them, and a run of the applet in a fresh directory

The fixtures are 85-unlzop's: `hello`, `three` and `big` are text, `big`
two of lzop's 256KB blocks, `rand` random bytes that do not compress, and
`empty` nothing; `hello.lzo` and `three.lzo` are lzop 1.04's.  Each run is
in `/tmp/x-cu-lzo/w`, made afresh from them: PRE runs before the applet,
with standard input the file IN (`-` for none), and POST after it, both
through the shell.  Packed output to standard output is shown in hex; a
packed file by its size and its `cksum`.

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-lzo && mkdir -p /tmp/x-cu-lzo/w")) (def lzo-f (fn (_ n) (string-append "/tmp/x-cu-lzo/" n))) (file-write-all (lzo-f "fx.b64") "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") (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-lzo && base64 -d < fx.b64 | tar xzf -")) (def lzo-home (Sys getcwd)) (def lzo-sh (fn (_ cmd out) (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-lzo/w && { " cmd "; } > " out " 2>&1")))))) (def lzo-in (fn (_ name) (if (string=? name "-") "" (let ((fd (file-open-read (string-append "/tmp/x-cu-lzo/w/" name))) (buf (str-make-raw 65536))) (let ((n (File read fd buf 65536))) (do (file-close fd) (pair buf n))))))) (def lzo-shown (fn (_ mode) (if (string=? mode "x") (do (proc-run (list "/bin/sh" "-c" "od -An -v -tx1 /tmp/x-cu-lzo/o | tr -d ' \\n' | fold -w 64 > /tmp/x-cu-lzo/hex; echo >> /tmp/x-cu-lzo/hex")) (file-read-all (lzo-f "hex"))) (Str8 replace "\n" "|\n" (file-read-all (lzo-f "o")))))) (def lzo-case (fn (_ fresh in pre post mode argv) (do (if fresh (lzo-sh "cd /tmp/x-cu-lzo && rm -rf w && mkdir w && cp -p fx/* w/" "/dev/null") ()) (if (string=? pre "@") () (lzo-sh pre "/dev/null")) (def lzo-stdin (lzo-in in)) (Sys chdir "/tmp/x-cu-lzo/w") (sys-dup2 1 9) (sys-dup2 2 8) (def st (let ((oo (file-open-write (lzo-f "o"))) (ee (file-open-write (lzo-f "e")))) (do (sys-dup2 oo 1) (sys-dup2 ee 2) (def rs (cu-run argv lzo-stdin)) (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee) rs))) (Sys chdir lzo-home) (display (%str-concat (list (lzo-shown mode) "stderr:\n" (file-read-all (lzo-f "e")) "status " (cu-int->str st) "\n" (if (string=? post "@") "" (do (lzo-sh post (lzo-f "p")) (string-append "after:\n" (file-read-all (lzo-f "p"))))))))))) (display "made"))
```
---
    made

## lzop

### standard input to standard output, at -3, -1 and -6 with -F, with -C; an empty file; -c with two files keeps them

```cu
(do (lzo-case #t "hello" "@" "@" "x" (list "lzop")) (lzo-case #t "hello" "@" "@" "x" (list "lzop" "-1")) (lzo-case #t "hello" "@" "@" "x" (list "lzop" "-6F")) (lzo-case #t "three" "@" "@" "x" (list "lzop" "-C")) (lzo-case #t "empty" "@" "@" "x" (list "lzop")) (lzo-case #t "-" "@" "ls hello* three*" "x" (list "lzop" "-c" "hello" "three")))
```
---
```output
894c5a4f000d0a1a0a1010203009400105030000010000000000000000000000
0000109400c40000000600000006084b021f68656c6c6f0a00000000
stderr:
status 0
894c5a4f000d0a1a0a1010203009400201030000010000000000000000000000
0000105f00c10000000600000006084b021f68656c6c6f0a00000000
stderr:
status 0
894c5a4f000d0a1a0a1010203009400105030000000000000000000000000000
0000108600c3000000060000000668656c6c6f0a00000000
stderr:
status 0
894c5a4f000d0a1a0a1010203009400105030000030000000000000000000000
000010b000c60000000e0000000e25e004d36f6e650a74776f0a74687265650a
00000000
stderr:
status 0
894c5a4f000d0a1a0a1010203009400105030000010000000000000000000000
0000109400c400000000
stderr:
status 0
894c5a4f000d0a1a0a1010203009400105030000010000000000000000000000
0000109400c40000000600000006084b021f68656c6c6f0a00000000894c5a4f
000d0a1a0a101020300940010503000001000000000000000000000000001094
00c40000000e0000000e25e004d36f6e650a74776f0a74687265650a00000000
stderr:
status 0
after:
hello
hello.dat
hello.lzo
three
three.lzo
```

### a file is packed to FILE.lzo, its mode kept, and the input stays unless -U; -k keeps it whichever comes first; a .lzo file gets another .lzo

```cu
(do (lzo-case #t "-" "chmod 640 hello; rm hello.lzo" "ls -l hello* | awk '{print substr($1, 1, 10), $NF}'; cksum < hello.lzo" "t" (list "lzop" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-U" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-U" "-k" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-k" "-U" "hello")) (lzo-case #t "-" "rm hello" "ls hello*; cksum < hello.lzo.lzo" "t" (list "lzop" "hello.lzo")))
```
---
```output
stderr:
status 0
after:
-rw-r----- hello
-rw-r--r-- hello.dat
-rw-r----- hello.lzo
1820541140 60
stderr:
status 0
after:
hello.dat
hello.lzo
stderr:
status 0
after:
hello
hello.dat
hello.lzo
stderr:
status 0
after:
hello
hello.dat
hello.lzo
stderr:
status 0
after:
hello.dat
hello.lzo
hello.lzo.lzo
1700557529 119
```

### an output already there stays, unless -f; one that is not there, and the next name is still taken

```cu
(do (lzo-case #t "-" "@" "ls hello*; cksum < hello.lzo" "t" (list "lzop" "hello")) (lzo-case #t "-" "@" "ls hello*; cksum < hello.lzo" "t" (list "lzop" "-f" "hello")) (lzo-case #t "-" "rm three.lzo" "ls three*" "t" (list "lzop" "nothere" "three")))
```
---
```output
stderr:
lzop: can't open 'hello.lzo': File exists
status 1
after:
hello
hello.dat
hello.lzo
4208871315 65
stderr:
status 0
after:
hello
hello.dat
hello.lzo
1820541140 60
stderr:
lzop: nothere: No such file or directory
status 1
after:
three
three.lzo
```

### two blocks at -3, -1, -C and -1 -F; random bytes stored, with -C and without; -2 is -3

```cu
(do (lzo-case #t "-" "rm big.lzo" "wc -c < big.lzo | tr -d ' '; cksum < big.lzo" "t" (list "lzop" "big")) (lzo-case #t "-" "rm big.lzo" "wc -c < big.lzo | tr -d ' '; cksum < big.lzo" "t" (list "lzop" "-1" "big")) (lzo-case #t "-" "rm big.lzo" "wc -c < big.lzo | tr -d ' '; cksum < big.lzo" "t" (list "lzop" "-C" "big")) (lzo-case #t "-" "rm big.lzo" "wc -c < big.lzo | tr -d ' '; cksum < big.lzo" "t" (list "lzop" "-1" "-F" "big")) (lzo-case #t "-" "rm rand.lzo" "wc -c < rand.lzo | tr -d ' '; cksum < rand.lzo" "t" (list "lzop" "rand")) (lzo-case #t "-" "rm rand.lzo" "wc -c < rand.lzo | tr -d ' '; cksum < rand.lzo" "t" (list "lzop" "-C" "rand")) (lzo-case #t "-" "rm big.lzo" "wc -c < big.lzo | tr -d ' '; cksum < big.lzo" "t" (list "lzop" "-2" "big")))
```
---
```output
stderr:
status 0
after:
1368
1810285313 1368
stderr:
status 0
after:
1368
944771346 1368
stderr:
status 0
after:
1376
623738591 1376
stderr:
status 0
after:
1360
3929686647 1360
stderr:
status 0
after:
3054
909196317 3054
stderr:
status 0
after:
3054
487566965 3054
stderr:
status 0
after:
1368
1810285313 1368
```

### -v says each file replaced, its percent wrapped as busybox computes it; -t writes nothing; -q is taken; -7 to -9 are refused after the output is made, whatever comes with them

```cu
(do (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-v" "hello")) (lzo-case #t "-" "rm big.lzo" "ls big*" "t" (list "lzop" "-v" "big")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-t" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-q" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*; wc -c < hello.lzo | tr -d ' '" "t" (list "lzop" "-9" "hello")) (lzo-case #t "-" "rm hello.lzo" "ls hello*" "t" (list "lzop" "-1" "-7" "hello" "three")) (lzo-case #t "hello" "@" "@" "t" (list "lzop" "-8")))
```
---
```output
stderr:
hello: 4294966796% - replaced with hello.lzo
status 0
after:
hello
hello.dat
hello.lzo
stderr:
big: 4263967396% - replaced with big.lzo
status 0
after:
big
big.lzo
bigc.lzo
stderr:
status 0
after:
hello
hello.dat
stderr:
status 0
after:
hello
hello.dat
hello.lzo
stderr:
lzop: high compression not compiled in
status 1
after:
hello
hello.dat
hello.lzo
0
stderr:
lzop: high compression not compiled in
status 1
after:
hello
hello.dat
hello.lzo
stderr:
lzop: high compression not compiled in
status 1
```

### -d unpacks, as unlzop does: to a file, to standard output, with -U, from standard input; its level is taken and ignored

```cu
(do (lzo-case #t "-" "rm hello" "ls hello*; cat hello" "t" (list "lzop" "-d" "hello.lzo")) (lzo-case #t "-" "@" "@" "t" (list "lzop" "-dc" "hello.lzo" "three.lzo")) (lzo-case #t "-" "rm hello" "ls hello*" "t" (list "lzop" "-d" "-U" "hello.lzo")) (lzo-case #t "three.lzo" "@" "@" "t" (list "lzop" "-d")) (lzo-case #t "-" "@" "@" "t" (list "lzop" "-d" "-9" "-c" "hello.lzo")))
```
---
```output
stderr:
status 0
after:
hello
hello.dat
hello.lzo
hello
hello|
one|
two|
three|
stderr:
status 0
stderr:
status 0
after:
hello
hello.dat
one|
two|
three|
stderr:
status 0
hello|
stderr:
status 0
```
