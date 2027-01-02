# @weight 1

xargs -p, which asks at the terminal before each command.  Each run is a
child whose controlling terminal is a pty with the answers already typed at
it; its standard output and standard error go to one file.  The expectations
are busybox 1.36.1's for the same runs under its own script, less the
terminal's echo of the answers.

## the fixture

### a run with answers typed, and one with no terminal

```cu
(do (import x/sys/pty)
    (def xa-out "/tmp/x-cu-xargs-ask")
    (def xa-child (fn (_ args stdin)
      (def o (file-open-write xa-out))
      (sys-dup2 o 1) (sys-dup2 o 2)
      (sys-exit (guard (e 98) (cu-run (pair "xargs" args) stdin)))))
    (def xa-said (fn (_ pid)
      (def st (sys-wait pid))
      (%str-concat (list (file-read-all xa-out) "status " (cu-int->str st) "\n"))))
    ; the child writes to its terminal once it has it, and only then are KEYS
    ; typed: Darwin drops what is typed at a terminal no one has open.  What
    ; the terminal echoes is read to its end, or the child could not exit
    (def xa (fn (_ keys args stdin)
      (def p (Pty fork 80 24))
      (when (= (first p) 0) (do (file-write 1 "ready") (xa-child args stdin)))
      (file-read-fd (rest p) 5)
      (file-write (rest p) keys)
      (let go () (unless (= (byte-len (file-read-fd (rest p) 256)) 0) (go)))
      (def r (xa-said (first p)))
      (file-close (rest p))
      (display r)))
    (def xa-alone (fn (_ args stdin)
      (def pid (sys-fork))
      (when (= pid 0) (do (cu-ptr-call (cu-libc-sym "setsid")) (xa-child args stdin)))
      (xa-said pid)))
    (display "made"))
```
---
    made

## the answers

### y and Y run the command, n passes it over

```cu
(xa "y\nn\nY\n" (list "-p" "-n1" "echo") "a b c\n")
```
---
```output
echo a ?...a
echo b ?...echo c ?...c
status 0
```

### the first letter past the blanks decides

```cu
(xa " yes\n" (list "-p" "echo") "a b c\n")
```
---
```output
echo a b c ?...a b c
status 0
```

### an empty line is no

```cu
(xa "\n" (list "-p" "echo") "a b c\n")
```
---
```output
echo a b c ?...status 0
```

### with -I, each line's command is asked about

```cu
(xa "y\ny\n" (list "-p" "-I@" "echo" "[@]") "l1\nl2\n")
```
---
```output
echo [l1] ?...[l1]
echo [l2] ?...[l2]
status 0
```

### -t adds nothing to -p

```cu
(xa "y\n" (list "-pt" "echo") "a b c\n")
```
---
```output
echo a b c ?...a b c
status 0
```

### no input: asked once, or with -r not at all

```cu
(do (xa "y\n" (list "-p" "echo") "") (xa "y\n" (list "-p" "-r" "echo") ""))
```
---
```output
echo ?...
status 0
status 0
```

## no terminal

### the refusal, and nothing run

The reason is the system's own: Linux and Darwin word it differently.

```cu
(let ((r (xa-alone (list "-p" "-n1" "echo") "a b\n")))
  (display (Str8 replace "Device not configured" "No such device or address" r)))
```
---
```output
echo axargs: can't open '/dev/tty': No such device or address
status 1
```

## cleanup

### the file goes

```cu
(do (proc-run (list "rm" "-f" "/tmp/x-cu-xargs-ask")) (display ""))
```
---
```output
```
