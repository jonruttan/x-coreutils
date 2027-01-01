# @weight 1

script and scriptreplay as busybox's.  Each case empties /tmp/x-cu-script/w,
runs PRE there with sh, then runs ARGS (split as sh splits them) in a child
with SHELL set and STDIN (as printf's %b reads it) for its standard input.
Every expectation is busybox 1.36.1's own output for the same case: standard
output through cat -v, or its size where it is long, then standard error, the
status, and what POST prints there.  A timing line's seconds are shown as T.

## the fixture

### a case's files, its run in a child, and its report

```cu
(do
  (def sc-sh (fn (_ script) (proc-run (list "/bin/sh" "-c" script))))
  (def sc-f (fn (_ n) (string-append "/tmp/x-cu-script/" n)))
  (def sc-lines (fn (_ s)
    (let go ((i 0) (acc ()))
      (let ((nl (wget-index s #\newline i)))
        (if (null? nl) (reverse acc) (go (+ nl 1) (pair (substring s i nl) acc)))))))
  (def sc-prep "d=/tmp/x-cu-script; rm -rf $d; mkdir -p $d/w; cd $d/w; printf '%b' \"$SC_IN\" > ../in; eval \"$SC_PRE\"; eval \"set -- $SC_ARGS\"; for a; do printf '%s\\n' \"$a\"; done > ../argv")
  (def sc-report "cd /tmp/x-cu-script/w; n=$(wc -c < ../out | tr -d ' '); if [ $n -gt 4096 ]; then echo \"$n bytes\"; else cat -v ../out; [ -z \"$(tail -c 1 ../out)\" ] || echo '<no newline>'; fi; echo stderr:; sed -e '/^BusyBox v/{N;d;}' -e 's/^[0-9]*\\.[0-9]\\{6\\} /T /' ../err | cat -v; echo \"status $(cat ../st)\"; echo after:; eval \"$SC_POST\" 2>&1 | cat -v")
  (def sc-run (fn (_ sh)
    (def argv (sc-lines (file-read-all (sc-f "argv"))))
    (def pid (sys-fork))
    (when (= pid 0)
      (do (sys-setenv "SHELL" sh)
          (Sys chdir (sc-f "w"))
          (sys-dup2 (file-open-read (sc-f "in")) 3)
          (sys-dup2 (file-open-write (sc-f "out")) 1)
          (sys-dup2 (file-open-write (sc-f "err")) 2)
          (sys-exit (guard (e (do (file-write 2 "raised\n") 99)) (cu-run argv "")))))
    (file-write-all (sc-f "st") (string-append (cu-int->str (sys-wait pid)) "\n"))))
  (def sc-side (fn (_ run sh in pre args post)
    (cu-heap-collect)
    (sys-setenv "SC_IN" in) (sys-setenv "SC_PRE" pre) (sys-setenv "SC_ARGS" args) (sys-setenv "SC_POST" post)
    (sc-sh sc-prep)
    (run sh)
    (sc-sh (%str-concat (list "{ " sc-report "; } > /tmp/x-cu-script/rep")))
    (file-read-all (sc-f "rep"))))
  (def sc (fn (_ sh in pre args post) (display (sc-side sc-run sh in pre args post))))
  (display "made"))
```
---
    made

## script

### what the program wrote, shown and kept, each newline CR LF

```cu
(sc "/bin/sh" "" ":"
  "script -q -c 'echo hi; echo ho' f"
  "cat f")
```
---
```output
hi^M
ho^M
stderr:
status 0
after:
hi^M
ho^M
```

### without -q, the lines around it, in the output alone

```cu
(sc "/bin/sh" "" ":"
  "script -c 'echo hi' f"
  "cat f")
```
---
```output
Script started, file is f
hi^M
Script done, file is f
stderr:
status 0
after:
hi^M
```

### no OUTFILE: typescript

```cu
(sc "/bin/sh" "" ":"
  "script -c 'echo hi'"
  "cat typescript")
```
---
```output
Script started, file is typescript
hi^M
Script done, file is typescript
stderr:
status 0
after:
hi^M
```

### OUTFILE made again, and with -a added to

```cu
(sc "/bin/sh" "" "printf 'old\\n' > f; printf 'old\\n' > g"
  "script -qac 'echo hi' f"
  "cat f")
```
---
```output
hi^M
stderr:
status 0
after:
old
hi^M
```

### the status is 0 whatever the program's

```cu
(sc "/bin/sh" "" ":"
  "script -q -c 'exit 3' f"
  "wc -c < f | tr -d ' '")
```
---
```output
stderr:
status 0
after:
0
```

### what is typed reaches the program, and its echo is kept

```cu
(sc "/bin/sh" "abc\\n" ":"
  "script -q -c 'read x; echo got $x' f"
  "cat f")
```
---
```output
abc^M
got abc^M
stderr:
status 0
after:
abc^M
got abc^M
```

### without -c, the shell with -i

```cu
(sc "/bin/echo" "" ":"
  "script -q f"
  "cat f")
```
---
```output
-i^M
stderr:
status 0
after:
-i^M
```

### an empty SHELL: /bin/sh

```cu
(sc "" "" ":"
  "script -q -c 'echo hi' f"
  "cat f")
```
---
```output
hi^M
stderr:
status 0
after:
hi^M
```

### the terminal is the standard input, output and error

```cu
(sc "/bin/sh" "" ":"
  "script -q -c 'test -t 0 && test -t 1 && test -t 2 && echo tty' f"
  "cat f")
```
---
```output
tty^M
stderr:
status 0
after:
tty^M
```

### a program left behind holding the terminal is not waited for

```cu
(sc "/bin/sh" "" ":"
  "script -q -c 'sleep 3 & echo bg' f"
  "cat f")
```
---
```output
bg^M
stderr:
status 0
after:
bg^M
```

### 300000 bytes, all of them

```cu
(sc "/bin/sh" "" ":"
  "script -q -c 'dd if=/dev/zero bs=1000 count=300 2>/dev/null | tr \"\\0\" x' f"
  "wc -c < f | tr -d ' '")
```
---
```output
300000 bytes
stderr:
status 0
after:
300000
```

### -tFILE: a line for each read, the seconds and the count

```cu
(sc "/bin/sh" "" ":"
  "script -q -tt -c 'sleep 0.3; echo hi; sleep 0.3; echo hoo; sleep 0.3' f"
  "cat f; sed 's/^[0-9]*\\.[0-9]\\{6\\} /T /' t")
```
---
```output
hi^M
hoo^M
stderr:
status 0
after:
hi^M
hoo^M
T 4
T 5
```

### -t: the timing to standard error

```cu
(sc "/bin/sh" "" ":"
  "script -q -t -c 'sleep 0.3; echo hi; sleep 0.3' f"
  "cat f")
```
---
```output
hi^M
stderr:
T 4
status 0
after:
hi^M
```

### the long options

```cu
(sc "/bin/sh" "" "printf 'old\\n' > f"
  "script --quiet --append --flush --timing=t --command 'sleep 0.3; echo hi; sleep 0.3' f"
  "cat f; sed 's/^[0-9]*\\.[0-9]\\{6\\} /T /' t")
```
---
```output
hi^M
stderr:
status 0
after:
old
hi^M
T 4
```

## refusals

### two OUTFILEs: the usage

```cu
(sc "/bin/sh" "" ":"
  "script a b"
  "ls")
```
---
```output
stderr:
Usage: script [-afq] [-t[FILE]] [-c PROG] [OUTFILE]

Default OUTFILE is 'typescript'

	-a	Append output
	-c PROG	Run PROG, not shell
	-q	Quiet
	-t[FILE] Send timing to stderr or FILE
status 1
after:
```

### an OUTFILE that cannot be opened

```cu
(sc "/bin/sh" "" ":"
  "script -q -c : no/f"
  "ls")
```
---
```output
stderr:
script: can't open 'no/f': No such file or directory
status 1
after:
```

### a timing file that cannot be opened, OUTFILE not made

```cu
(sc "/bin/sh" "" ":"
  "script -q -tno/t -c : f"
  "ls")
```
---
```output
stderr:
script: can't open 'no/t': No such file or directory
status 1
after:
```

## scriptreplay

### the counts, then the end

```cu
(sc "/bin/sh" "" "printf 'abcdef' > typescript; printf '0.1 3\\n0.05 2\\n' > t"
  "scriptreplay t"
  ":")
```
---
```output
abcde<no newline>
stderr:
status 0
after:
```

### a TYPESCRIPT named, and a DIVISOR

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '4 3\\n2 2\\n' > t"
  "scriptreplay t s 40"
  ":")
```
---
```output
abcde<no newline>
stderr:
status 0
after:
```

### more than the typescript holds: what there is, and short read

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '0 3\\n0 9\\n0 1\\n' > t"
  "scriptreplay t s"
  ":")
```
---
```output
abcdef<no newline>
stderr:
scriptreplay: short read
status 1
after:
```

### the numbers as fscanf reads them: any blanks between, a sign, an exponent

```cu
(sc "/bin/sh" "" "printf 'abcdefgh' > s; printf '.05 2 5e-2\\t1\\n\\n +0 +2\\n1e-2 1' > t"
  "scriptreplay t s"
  ":")
```
---
```output
abcdef<no newline>
stderr:
status 0
after:
```

### the first thing that is no number ends it

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '0 3\\njunk\\n0 2\\n' > t"
  "scriptreplay t s"
  ":")
```
---
```output
abc<no newline>
stderr:
status 0
after:
```

### a count with a fraction: the fraction is the next delay

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '0 2.05\\n1 1\\n' > t"
  "scriptreplay t s"
  ":")
```
---
```output
abc<no newline>
stderr:
status 0
after:
```

### a count of 0, and one below 0

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '0 0\\n0 -2\\n0 1\\n' > t"
  "scriptreplay t s"
  ":")
```
---
```output
abc<no newline>
stderr:
status 0
after:
```

### a delay or a DIVISOR below 0: no wait

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf -- '-9 2\\n9 1\\n' > t; printf '9 2\\n' > u"
  "scriptreplay u s -1"
  ":")
```
---
```output
ab<no newline>
stderr:
status 0
after:
```

### a DIVISOR with something after its number

```cu
(sc "/bin/sh" "" "printf 'abcdef' > s; printf '1 2\\n' > t"
  "scriptreplay t s 20x more"
  ":")
```
---
```output
ab<no newline>
stderr:
status 0
after:
```

### an empty timing file

```cu
(sc "/bin/sh" "" ": > t; : > s"
  "scriptreplay t s"
  ":")
```
---
```output
stderr:
status 0
after:
```

### a directory for a typescript

```cu
(sc "/bin/sh" "" "mkdir s; printf '0 2\\n' > t"
  "scriptreplay t s"
  ":")
```
---
```output
stderr:
scriptreplay: read error: Is a directory
status 1
after:
```

### no operand: the usage

```cu
(sc "/bin/sh" "" ":"
  "scriptreplay"
  ":")
```
---
```output
stderr:
Usage: scriptreplay TIMINGFILE [TYPESCRIPT [DIVISOR]]

Play back typescripts, using timing information
status 1
after:
```

### no such timing file, said before the typescript

```cu
(sc "/bin/sh" "" ":"
  "scriptreplay no1 no2"
  ":")
```
---
```output
stderr:
scriptreplay: can't open 'no1': No such file or directory
status 1
after:
```

### no such typescript

```cu
(sc "/bin/sh" "" ": > t"
  "scriptreplay t"
  ":")
```
---
```output
stderr:
scriptreplay: can't open 'typescript': No such file or directory
status 1
after:
```

### no options: a word with a dash, and --, are names

```cu
(sc "/bin/sh" "" ": > ./-x"
  "scriptreplay -x --"
  ":")
```
---
```output
stderr:
scriptreplay: can't open '--': No such file or directory
status 1
after:
```

## a terminal

### a SHELL that cannot be run: why, in the typescript

busybox writes the same and never returns: its child, made by vfork, leaves
through exit(3) and takes the C library's exit lock with it.

```cu
(sc "/nosuch" "" ":"
  "script -q -c : f"
  "cat f")
```
---
```output
script: /nosuch: No such file or directory^M
stderr:
status 0
after:
script: /nosuch: No such file or directory^M
```

### started on a terminal: its window and settings passed on, its keys too, and put back after

```cu
(do (def r (Pty fork 99 33))
    (when (= (first r) 0)
      (do (sys-setenv "SHELL" "/bin/sh")
          (sys-dup2 0 3)
          (guard (_ ()) (cu-run (list "script" "-q" "-c" "stty size; read x; echo got $x" "/tmp/x-cu-script/f") ""))
          (proc-run (list "/bin/sh" "-c" "stty -a | tr ' ;' '\\n\\n' | grep -x -e echo -e -echo -e icanon -e -icanon | sort"))
          (sys-exit 0)))
    (Sys usleep 1000000)
    (File write (rest r) "abc\n" 4)
    (def out (let go ((acc ()))
      (let ((p (guard (_ (pair "" 0)) (file-read-run (rest r) 4096))))
        (if (= (rest p) 0) (%str-concat (reverse acc)) (go (pair (substring (first p) 0 (rest p)) acc))))))
    (sys-wait (first r))
    (display (Str8 replace "\r" "^M" out)))
```
---
```output
33 99^M
abc^M
got abc^M
echo^M
icanon^M
```

### a delay is waited out, and DIVISOR shortens it

```cu
(do (sc-sh "cd /tmp/x-cu-script/w; printf 'ab' > s; printf '0.4 1\n' > t; printf '8 1\n' > u")
    (def ms (fn (_ argv) (do (def from (sys-time-ms)) (cu-run argv "") (- (sys-time-ms) from))))
    (display (list (>= (ms (list "scriptreplay" (sc-f "w/t") (sc-f "w/s"))) 400)
                   (>= (ms (list "scriptreplay" (sc-f "w/u") (sc-f "w/s") "20")) 400))))
```
---
```output
aa(#t #t)
```
