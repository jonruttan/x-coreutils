# @weight 2

busybox's rpm -i (archival/rpm.c) against busybox-extra's, as root, in the
container's own root, where a binary package installs.  `hello.*.rpm` is
one package through gzip, bzip2, xz, lzma and zstd, with a program, a link
to it, a configuration file and a documentation file; `hello.src.rpm` is
its source package.  `kit.rpm` holds files owned by names the system
knows and does not, a hard link, a setuid file, a closed directory, and
links rpm -i makes and the ones it leaves.  A case clears the packages'
paths and makes /tmp/rp-w afresh from the fixtures, runs PRE through the
shell, then the applet in /tmp/rp-w; then each side's output, status, and a
listing of every path the packages touch, compared: `same`, or the two
answers when they differ.  A file's name while it is written, NAME;PID,
reads ;PID on both sides.

## the comparison

### the applet against busybox's, from the same clean state

```cu
(do (def rp-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def rp-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def rp-bb "/usr/local/bin/busybox-extra")
    (file-write-all "/tmp/rp-fx.b64" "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")
    (rp-sh "rm -rf /tmp/rp-fx && mkdir /tmp/rp-fx && cd /tmp/rp-fx && base64 -d < /tmp/rp-fx.b64 | tar xzf - && mv fx2/kit.rpm fx/")
    (def rp-paths "/hello.spec /etc/hello.conf /etc/hello.conf.rpmorig /etc/kit.conf /etc/kit.conf.rpmorig /usr/bin/hello /usr/bin/hi /usr/share/doc/hello /usr/share/kit /tmp/rp-w")
    (def rp-clear! (fn (_ pre)
      (rp-sh (%str-concat (list "rm -rf " rp-paths " /usr/bin/hello\;* /usr/bin/hi\;* && touch /tmp/rp-mark && mkdir /tmp/rp-w && cp -p /tmp/rp-fx/fx/* /tmp/rp-w/ && cd /tmp/rp-w && { " pre "; } > /dev/null 2>&1")))))
    ; every path the packages touch: its name, type and mode, owner,
    ; size, links and time, a link's target and a file's cksum.  A time
    ; set during the case, at or past the mark rp-clear! leaves, reads as
    ; new: the two runs set it in different seconds.
    (def rp-listed (fn (_)
      (do (rp-sh (%str-concat (list "m=$(stat -c %Y /tmp/rp-mark); for p in $(find " rp-paths " /usr/bin 2>/dev/null | grep -e hello -e /hi -e kit -e rp-w | sort); do "
                                    "t=$(stat -c %Y \"$p\"); [ \"$t\" -lt \"$m\" ] || t=new; echo \"$(stat -c '%n %A %U %G %s %h' \"$p\") $t\"; if [ -L \"$p\" ]; then readlink \"$p\"; elif [ -f \"$p\" ]; then cksum < \"$p\"; fi; done "
                                    "| sed 's/;[0-9a-f]*/;PID/g' > /tmp/rp-ls 2>&1")))
          (string-append "listed:\n" (file-read-all "/tmp/rp-ls")))))
    (def rp-shown (fn (_)
      (do (rp-sh "sed 's/;[0-9a-f]*/;PID/g; /^BusyBox v/{N;d;}' /tmp/rp-e > /tmp/rp-e2")
          (%str-concat (list (file-read-all "/tmp/rp-o") "stderr:\n" (file-read-all "/tmp/rp-e2"))))))
    (def rp-x (fn (_ pre argv)
      (do (rp-clear! pre)
          (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/rp-o")) (e (file-open-write "/tmp/rp-e")))
              (do (Sys chdir "/tmp/rp-w") (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (guard (e 99) (cu-run argv ""))))))
          (def st (sys-wait pid))
          (%str-concat (list (rp-shown) "status " (cu-int->str st) "\n" (rp-listed))))))
    (def rp-b (fn (_ pre argv)
      (do (rp-clear! pre)
          (rp-sh (%str-concat (list "cd /tmp/rp-w && " rp-bb " " (Str8 join " " (map rp-q argv))
                                    " < /dev/null > /tmp/rp-o 2> /tmp/rp-e; echo $? > /tmp/rp-s")))
          (%str-concat (list (rp-shown) "status " (file-read-all "/tmp/rp-s") (rp-listed))))))
    (def rp-case (fn (_ pre argv)
      (do (def a (rp-x pre argv))
          (def b (rp-b pre argv))
          (display (if (string=? a b) "same\n" (%str-concat (list "ours:\n" a "busybox:\n" b)))))))
    (display (if (file-exists? "/tmp/rp-fx/fx/kit.rpm") "made" "no fixtures"))
    ())
```
---
    made

## a binary package, installed at /

### kit: owners by name, a hard link, a setuid file, the links rpm makes and leaves

```cu
(do (rp-case ":" (list "rpm" "-i" "kit.rpm")) ())
```
---
```output
same
```

### hello, its payload through gzip

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.gz.rpm")) ())
```
---
```output
same
```

### through bzip2

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.bz2.rpm")) ())
```
---
```output
same
```

### through xz

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.xz.rpm")) ())
```
---
```output
same
```

### through lzma: no magic setup_unzip_on_fd knows

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.lzma.rpm")) ())
```
---
```output
same
```

### through zstd

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.zst.rpm")) ())
```
---
```output
same
```

### -ii: i twice is still the install

```cu
(do (rp-case ":" (list "rpm" "-ii" "kit.rpm")) ())
```
---
```output
same
```

## what is there before

### a configuration file changed: it is kept as .rpmorig

```cu
(do (rp-case "mkdir -p /etc && printf 'mine\\n' > /etc/hello.conf && touch -d @1600000000 /etc/hello.conf" (list "rpm" "-i" "hello.gz.rpm")) ())
```
---
```output
same
```

### an .rpmorig there already is replaced

```cu
(do (rp-case "mkdir -p /etc && printf 'mine\\n' > /etc/hello.conf && printf 'older\\n' > /etc/hello.conf.rpmorig" (list "rpm" "-i" "hello.gz.rpm")) ())
```
---
```output
same
```

### a configuration file that is a directory is not backed up

```cu
(do (rp-case "mkdir -p /etc/hello.conf/sub" (list "rpm" "-i" "hello.gz.rpm")) ())
```
---
```output
same
```

### installed twice: the link there already

```cu
(do (rp-case "/usr/local/bin/busybox-extra rpm -i hello.gz.rpm" (list "rpm" "-i" "hello.gz.rpm")) ())
```
---
```output
same
```

### kit installed twice

```cu
(do (rp-case "/usr/local/bin/busybox-extra rpm -i kit.rpm" (list "rpm" "-i" "kit.rpm")) ())
```
---
```output
same
```

### a file's place taken by a directory

```cu
(do (rp-case "mkdir -p /usr/share/kit/data2/sub" (list "rpm" "-i" "kit.rpm")) ())
```
---
```output
same
```

## a source package, installed here

### the spec, in the directory the run is in

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.src.rpm")) ())
```
---
```output
same
```

## more than one package

### a source package, then a binary one

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.src.rpm" "kit.rpm")) ())
```
---
```output
same
```

### a binary package, then a source one by a name the move to / loses

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.gz.rpm" "hello.src.rpm")) ())
```
---
```output
same
```

### a binary package, then a source one by its whole path

```cu
(do (rp-case ":" (list "rpm" "-i" "hello.gz.rpm" "/tmp/rp-w/hello.src.rpm")) ())
```
---
```output
same
```

## what is not a package

### text

```cu
(do (rp-case ":" (list "rpm" "-i" "text.rpm")) ())
```
---
```output
same
```

### not there

```cu
(do (rp-case ":" (list "rpm" "-i" "nothere.rpm")) ())
```
---
```output
same
```

## the clean-up

```cu
(do (rp-sh (%str-concat (list "rm -rf " rp-paths " /tmp/rp-fx /tmp/rp-fx.b64 /tmp/rp-o /tmp/rp-e /tmp/rp-e2 /tmp/rp-s /tmp/rp-ls")))
    (display "gone")
    ())
```
---
    gone
