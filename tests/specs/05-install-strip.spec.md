# @weight 1

install -s, over a strip of its own on PATH: it names each file it is given
but busybox's -p, which Apple's strip does not know, or refuses with status
3.  The expectations are busybox 1.36.1's.

## the fixture

### a strip that answers and one that refuses

```cu
(do (def is-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (is-sh "d=/tmp/x-cu-is; rm -rf $d; mkdir -p $d/ok $d/bad $d/into; echo body > $d/src; printf '#!/bin/sh\\nfor a; do [ \"$a\" = -p ] || echo \"strip $a\"; done\\n' > $d/ok/strip; printf '#!/bin/sh\\necho no good >&2\\nexit 3\\n' > $d/bad/strip; chmod +x $d/ok/strip $d/bad/strip")
    (def is-path (sys-getenv "PATH"))
    (def is (fn (_ dir args)
      (def pid (sys-fork))
      (when (= pid 0)
        (do (sys-setenv "PATH" (%str-concat (list "/tmp/x-cu-is/" dir ":" is-path)))
            (Sys chdir "/tmp/x-cu-is")
            (def o (file-open-write "out"))
            (sys-dup2 o 1) (sys-dup2 o 2)
            (sys-exit (guard (e 98) (cu-run (pair "install" args) "")))))
      (def st (sys-wait pid))
      (display (%str-concat (list (file-read-all "/tmp/x-cu-is/out") "status " (cu-int->str st) "\n")))))
    (display "made"))
```
---
    made

## the copies stripped

### one, then its mode set; two into a directory

```cu
(do (is "ok" (list "-s" "-m" "600" "src" "d1"))
    (is-sh "ls -l /tmp/x-cu-is/d1 | cut -c1-10")
    (is "ok" (list "-s" "-t" "into" "src" "ok/strip")))
```
---
```output
strip d1
status 0
-rw-------
strip into/src
strip into/strip
status 0
```

### a strip that fails: said, the copy kept, status 1

```cu
(do (is "bad" (list "-s" "src" "d2")) (is-sh "cat /tmp/x-cu-is/d2") (display ""))
```
---
```output
no good
install: strip: No such file or directory
status 1
body
```

### -s with -d is the usage

```cu
(do (is "ok" (list "-s" "-d" "q")) (display (if (file-exists? "/tmp/x-cu-is/q") "made" "not made")))
```
---
```output
Usage: install [-cdDsp] [-o USER] [-g GRP] [-m MODE] [-t DIR] [SOURCE]... DEST

Copy files and set attributes

	-c	Just copy (default)
	-d	Create directories
	-D	Create leading target directories
	-s	Strip symbol table
	-p	Preserve date
	-o USER	Set ownership
	-g GRP	Set group ownership
	-m MODE	Set permissions
	-t DIR	Install to DIR
status 1
not made
```

## cleanup

### the directory goes

```cu
(do (is-sh "rm -rf /tmp/x-cu-is") (display ""))
```
---
```output
```
