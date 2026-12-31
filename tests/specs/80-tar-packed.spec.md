# @weight 1

busybox's tar with archives packed by bzip2, xz and lzma, and --to-command
(archival/tar.c, open_transformer.c, data_extract_to_command.c).  Every
expectation is busybox 1.36.1's own output, run as an ordinary user.  A `|`
marks the end of each line written to standard output; `after:` is what a
command run after shows.

## the fixtures

### the archives, and a run of tar in a fresh directory

`a` is an archive of a file and a directory, packed by each program (`.tgz`,
`.tbz`, `.txz`, `.tlz`), `two.txz` it twice over, `twice.gz` the bzip2 one
through gzip.  `cut` is each cut short, `crc.tgz` one with its checksum
changed, `gz.lzma` gzip data under lzma's name.  `o.tar` holds a file of an
owner with no name, whose number stands for it, and `un.tar` the same with
the field empty.  `xz` and `lzma` in the PATH's first directory say how
they were run, and `lzma` fails.  Each run is in `/tmp/x-cu-tarp/w`, made
afresh.

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-tarp && mkdir -p /tmp/x-cu-tarp/bin"))
    (def tp-f (fn (_ n) (string-append "/tmp/x-cu-tarp/" n)))
    (file-write-all (tp-f "fx.b64") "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")
    (file-write-all (tp-f "bin/xz") "#!/bin/sh\necho \"xz $*\"\nwc -c | tr -d \" \"\n")
    (file-write-all (tp-f "bin/lzma") "#!/bin/sh\necho \"lzma $*\"\ncat > /dev/null\nexit 3\n")
    (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-tarp && base64 -d < fx.b64 | tar xzf - && chmod 755 bin/xz bin/lzma"))
    (sys-setenv "SHELL" "/bin/sh")
    (sys-setenv "PATH" (string-append "/tmp/x-cu-tarp/bin:" (sys-getenv "PATH")))
    (def tp-home (Sys getcwd))
    (def tp-sh (fn (_ cmd out)
      (proc-run (list "/bin/sh" "-c" (%str-concat (list "cd /tmp/x-cu-tarp/w && { " cmd "; } > " out " 2>&1"))))))
    (def tp-case (fn (_ pre post argv)
      (do (proc-run (list "/bin/sh" "-c" "cd /tmp/x-cu-tarp && rm -rf w && cp -r fx w"))
          (if (string=? pre "@") () (tp-sh pre "/dev/null"))
          (Sys chdir (tp-f "w"))
          (sys-dup2 1 9) (sys-dup2 2 8)
          (def st
            (let ((oo (file-open-write (tp-f "o"))) (ee (file-open-write (tp-f "e"))))
              (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                  (def rs (cu-run argv ""))
                  (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee) rs)))
          (Sys chdir tp-home)
          (display (%str-concat (list (Str8 replace "\n" "|\n" (file-read-all (tp-f "o")))
                                      "stderr:\n" (file-read-all (tp-f "e")) "status " (cu-int->str st) "\n"
                                      (if (string=? post "@") ""
                                        (do (tp-sh post (tp-f "p")) (string-append "after:\n" (file-read-all (tp-f "p")))))))))))
    (display "made"))
```
---
    made

## the runs

### j, J and --lzma read their archives, by their long names too

```cu
(do (tp-case "@" "@" (list "tar" "tjf" "a.tbz"))
    (tp-case "@" "@" (list "tar" "tJf" "a.txz"))
    (tp-case "@" "@" (list "tar" "t" "--lzma" "-f" "a.tlz"))
    (tp-case "@" "@" (list "tar" "t" "--bzip2" "-f" "a.tbz"))
    (tp-case "@" "@" (list "tar" "t" "--xz" "-f" "a.txz"))
    (tp-case "@" "@" (list "tar" "tzf" "a.tgz")))
```
---
```output
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
```

### x makes the members

```cu
(do (tp-case "@" "cat hello d/a.txt; tail -n 1 d/seq; ls d" (list "tar" "xjf" "a.tbz"))
    (tp-case "@" "cat hello d/a.txt; tail -n 1 d/seq; ls d" (list "tar" "xJf" "a.txz"))
    (tp-case "@" "cat hello d/a.txt; tail -n 1 d/seq; ls d" (list "tar" "x" "--lzma" "-f" "a.tlz")))
```
---
```output
stderr:
status 0
after:
hello
one
two
4000
a.txt
empty
hard
link
seq
stderr:
status 0
after:
hello
one
two
4000
a.txt
empty
hard
link
seq
stderr:
status 0
after:
hello
one
two
4000
a.txt
empty
hard
link
seq
```

### an archive with no letter for it is known by its magic, and lzma by its name

```cu
(do (tp-case "@" "@" (list "tar" "tf" "a.tbz"))
    (tp-case "@" "@" (list "tar" "tf" "a.txz"))
    (tp-case "@" "@" (list "tar" "tf" "a.tgz"))
    (tp-case "@" "@" (list "tar" "tf" "a.tar.lzma"))
    (tp-case "@" "@" (list "tar" "tf" "a.tlz")))
```
---
```output
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
stderr:
tar: invalid tar magic
status 1
```

### one packed twice is unpacked once

```cu
(do (tp-case "@" "@" (list "tar" "tf" "twice.gz")))
```
---
```output
stderr:
tar: invalid tar magic
status 1
```

### a name ending .lzma is lzma, whatever is in it

```cu
(do (tp-case "@" "@" (list "tar" "tf" "gz.lzma"))
    (tp-case "@" "@" (list "tar" "tf" "notar.lzma")))
```
---
```output
stderr:
tar: corrupted data
tar: short read
status 1
stderr:
tar: bad lzma header
tar: short read
status 1
```

### with two letters, J is before --lzma, that before j, and j before z

```cu
(do (tp-case "@" "@" (list "tar" "tzjf" "a.tbz"))
    (tp-case "@" "@" (list "tar" "tjJf" "a.txz"))
    (tp-case "@" "@" (list "tar" "tj" "--lzma" "-f" "a.tlz"))
    (tp-case "@" "@" (list "tar" "tJ" "--lzma" "-f" "a.txz")))
```
---
```output
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
```

### the wrong letter

```cu
(do (tp-case "@" "@" (list "tar" "tjf" "a.tgz"))
    (tp-case "@" "@" (list "tar" "tJf" "a.tgz"))
    (tp-case "@" "@" (list "tar" "t" "--lzma" "-f" "a.txz"))
    (tp-case "@" "@" (list "tar" "tzf" "a.tbz")))
```
---
```output
stderr:
tar: invalid magic
tar: short read
status 1
stderr:
tar: short read
status 1
stderr:
tar: bad lzma header
tar: short read
status 1
stderr:
tar: invalid magic
tar: short read
status 1
```

### data cut short

```cu
(do (tp-case "@" "@" (list "tar" "tjf" "cut.tbz"))
    (tp-case "@" "@" (list "tar" "tJf" "cut.txz"))
    (tp-case "@" "@" (list "tar" "t" "--lzma" "-f" "cut.tlz"))
    (tp-case "@" "@" (list "tar" "tzf" "cut.tgz"))
    (tp-case "@" "ls d" (list "tar" "xJf" "cut.txz"))
    (tp-case "tar xJf a.txz; tar cf p.tar d/seq; head -c 9000 p.tar > c.tar; rm -r d" "ls d" (list "tar" "xf" "c.tar"))
    (tp-case "tar xJf a.txz; tar cf p.tar d/seq; head -c 9000 p.tar > c.tar" "@" (list "tar" "tf" "c.tar")))
```
---
```output
stderr:
tar: bunzip error -3
tar: short read
status 1
hello|
d/|
d/a.txt|
d/empty|
d/seq|
stderr:
tar: corrupted data
tar: short read
status 1
stderr:
tar: unexpected EOF
tar: short read
status 1
stderr:
tar: unexpected end of file
tar: short read
status 1
stderr:
tar: corrupted data
tar: short read
status 1
after:
a.txt
empty
seq
stderr:
tar: short read
status 1
after:
seq
d/seq|
stderr:
status 0
```

### a wrong checksum after the archive's end fails the run

```cu
(do (tp-case "@" "@" (list "tar" "tzf" "crc.tgz"))
    (tp-case "@" "@" (list "tar" "tf" "crc.tgz")))
```
---
```output
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
tar: crc error
status 1
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
tar: crc error
status 1
```

### two streams one after the other

```cu
(do (tp-case "@" "@" (list "tar" "tJf" "two.txz")))
```
---
```output
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
```

### what is no archive

```cu
(do (tp-case "@" "@" (list "tar" "tf" "notar"))
    (tp-case "@" "@" (list "tar" "tf" "one"))
    (tp-case "@" "@" (list "tar" "tf" "xzhead"))
    (tp-case "@" "@" (list "tar" "tf" "nothing"))
    (tp-case "@" "@" (list "tar" "tjf" "nothing"))
    (tp-case "@" "@" (list "tar" "tJf" "nothing")))
```
---
```output
stderr:
tar: invalid tar magic
status 1
stderr:
tar: short read
status 1
stderr:
tar: short read
status 1
stderr:
tar: short read
status 1
stderr:
tar: invalid magic
tar: short read
status 1
stderr:
tar: short read
status 1
```

### c with j writes the archive through bzip2

```cu
(do (tp-case "@" "head -c 4 n.tbz; echo; bzip2 -dc n.tbz > n.tar; tar tf n.tar" (list "tar" "cjf" "n.tbz" "one" "notar")))
```
---
```output
stderr:
status 0
after:
BZh9
one
notar
```

### c with J or --lzma runs the program on PATH

```cu
(do (tp-case "@" "cat n.txz" (list "tar" "cJf" "n.txz" "one" "notar"))
    (tp-case "@" "cat n.tlz" (list "tar" "c" "--lzma" "-f" "n.tlz" "one"))
    (tp-case "@" "cat n.x" (list "tar" "cjJf" "n.x" "one")))
```
---
```output
stderr:
status 0
after:
xz -f
3072
stderr:
status 1
after:
lzma -f
stderr:
status 0
after:
xz -f
2048
```

### a packs by the name's ending

```cu
(do (tp-case "@" "cat n.tar.xz" (list "tar" "caf" "n.tar.xz" "one"))
    (tp-case "@" "head -c 3 n.tar.bz2; echo" (list "tar" "caf" "n.tar.bz2" "one"))
    (tp-case "@" "cat n.lzma" (list "tar" "c" "--auto-compress" "-f" "n.lzma" "one"))
    (tp-case "@" "tar tf n.tar" (list "tar" "caf" "n.tar" "one")))
```
---
```output
stderr:
status 0
after:
xz -f
2048
stderr:
status 0
after:
BZh
stderr:
status 1
after:
lzma -f
stderr:
status 0
after:
one
```

### c with a file that is not there

```cu
(do (tp-case "@" "bzip2 -dc n.tbz > n.tar; tar tf n.tar" (list "tar" "cjf" "n.tbz" "one" "gone")))
```
---
```output
stderr:
tar: gone: No such file or directory
tar: error exit delayed from previous errors
status 1
after:
one
```

### c with nothing named leaves the archive as it was

```cu
(do (tp-case "@" "cksum < a.tbz" (list "tar" "cjf" "a.tbz")))
```
---
```output
stderr:
tar: empty archive
status 1
after:
2814656427 5262
```

### --to-command runs the command for each file

```cu
(do (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--to-command" "cat" "hello" "d/a.txt"))
    (tp-case "@" "ls" (list "tar" "xf" "a.txz" "--to-command" "grep -c \"\"" "hello" "d/seq"))
    (tp-case "@" "@" (list "tar" "tf" "a.tgz" "--to-command" "cat >/dev/null"))
    (tp-case "@" "@" (list "tar" "xvf" "a.tgz" "--to-command" "cat >/dev/null"))
    (tp-case "@" "@" (list "tar" "xOf" "a.tgz" "--to-command" "echo run $TAR_FILENAME")))
```
---
```output
hello|
one|
two|
stderr:
status 0
1|
4000|
stderr:
status 0
after:
a.tar.lzma
a.tbz
a.tgz
a.tlz
a.txz
crc.tgz
cut.tbz
cut.tgz
cut.tlz
cut.txz
gz.lzma
notar
notar.lzma
nothing
o.tar
one
twice.gz
two.txz
un.tar
xzhead
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
hello|
d/|
d/a.txt|
d/empty|
d/seq|
d/link|
d/hard|
stderr:
status 0
run hello|
run d/a.txt|
run d/empty|
run d/seq|
run d/hard|
stderr:
status 0
```

### what the command is told

```cu
(do (tp-case "@" "@" (list "tar" "xf" "o.tar" "--to-command" "echo $TAR_FILETYPE $TAR_MODE $TAR_FILENAME $TAR_REALNAME $TAR_UNAME $TAR_GNAME $TAR_SIZE $TAR_UID $TAR_GID"))
    (tp-case "@" "@" (list "tar" "xf" "un.tar" "--to-command" "echo $TAR_FILETYPE $TAR_MODE $TAR_FILENAME $TAR_REALNAME $TAR_UNAME $TAR_GNAME $TAR_SIZE $TAR_UID $TAR_GID"))
    (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--strip-components" "1" "--to-command" "echo $TAR_MODE $TAR_FILENAME $TAR_UNAME $TAR_GNAME $TAR_SIZE $TAR_UID" "d")))
```
---
```output
f 100644 o o 4242 4243 2 4242 4243|
stderr:
status 0
f 100644 o o (null) (null) 2 4242 4243|
stderr:
status 0
100640 d/a.txt root root 8 0|
100644 d/empty root root 0 0|
100644 d/seq root root 18893 0|
100644 d/hard root root 0 0|
stderr:
status 0
```

### a command that reads nothing, or fails

```cu
(do (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--to-command" "true"))
    (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--to-command" "exit 3"))
    (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--to-command" "kill -TERM $$"))
    (tp-case "@" "@" (list "tar" "xf" "a.tgz" "--to-command" "/no/such 2>/dev/null")))
```
---
```output
stderr:
status 0
stderr:
tar: 'exit 3' returned status 3
status 1
stderr:
tar: 'kill -TERM $$' terminated by signal 15
status 1
stderr:
tar: '/no/such 2>/dev/null' returned status 127
status 1
```

## the clean-up

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-tarp")) (display "gone"))
```
---
    gone
