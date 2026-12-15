# @weight 2

busybox's blockdev (util-linux/blockdev.c) against busybox-extra's, as
root.  Each case runs its commands in turn on a fresh loop device for
each side: an image of 8193 KiB on a loop device, reached through one
node, /tmp/bk-dev, so both sides name it alike.  A case compares what
every command writes and its status: `same`, or the two answers when
they differ.

## the comparison

### the applet against busybox's, each on its own fresh loop device

```cu
(do (def bk-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def bk-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def bk-bb "/usr/local/bin/busybox-extra")
    (def bk-detach (%str-concat (list "for d in $(" bk-bb " losetup -a 2>/dev/null | grep /tmp/bk-img | cut -d: -f1); do " bk-bb " losetup -d $d; done; rm -f /tmp/bk-dev")))
    ; a fresh image on a loop device, its node at /tmp/bk-dev: 0 once it
    ; is attached.  A loop device the VM made after the container started
    ; has no node in the container's /dev; it is made, block major 7 (the
    ; kernel's devices.txt)
    (def bk-fresh! (fn (_)
      (bk-sh (%str-concat (list "(" bk-detach "; rm -f /tmp/bk-img && dd if=/dev/zero of=/tmp/bk-img bs=1k count=8193 2>/dev/null && "
                                "dev=$(" bk-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " bk-bb " losetup $dev /tmp/bk-img && "
                                "mknod /tmp/bk-dev b 7 ${dev#/dev/loop}) > /tmp/bk-log 2>&1")))))
    (def bk-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/bk-xo")) (e (file-open-write "/tmp/bk-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/bk-xo") "stderr:\n" (file-read-all "/tmp/bk-xe")
                             "status " (cu-int->str st) "\n")))))
    (def bk-b (fn (_ argv)
      (do (bk-sh (%str-concat (list bk-bb " " (Str8 join " " (map bk-q argv))
                                    " < /dev/null > /tmp/bk-bo 2> /tmp/bk-bx; echo $? > /tmp/bk-bs; sed '/^BusyBox v/{N;d;}' /tmp/bk-bx > /tmp/bk-be")))
          (%str-concat (list (file-read-all "/tmp/bk-bo") "stderr:\n" (file-read-all "/tmp/bk-be")
                             "status " (file-read-all "/tmp/bk-bs"))))))
    ; the commands LINES, each blockdev's words, run in turn on one side:
    ; on a fresh loop device where FRESH; a side whose device did not
    ; attach runs nothing, and the case says so rather than both sides
    ; failing alike
    (def bk-side (fn (_ fresh run lines)
      (if (if fresh (not (= (bk-fresh!) 0)) #f) "no loop device\n"
        (%str-concat (map (fn (_ words) (run (pair "blockdev" words))) lines)))))
    (def bk-case (fn (_ fresh lines)
      (do (def a (bk-side fresh bk-x lines))
          (def b (bk-side fresh bk-b lines))
          (display (match
                     ((string=? a "no loop device\n") a)
                     ((string=? a b) "same\n")
                     (#t (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= (bk-fresh!) 0) "made" (string-append "no loop device: " (Str8 replace "\n" " | " (file-read-all "/tmp/bk-log")))))
    ())
```
---
    made

## the answers

### the sizes; read-only set and cleared; readahead set three ways

```cu
(do (bk-case #t (list (list "--getss" "/tmp/bk-dev") (list "--getbsz" "/tmp/bk-dev") (list "--getsz" "/tmp/bk-dev")
                      (list "--getsize" "/tmp/bk-dev") (list "--getsize64" "/tmp/bk-dev")))
    (bk-case #t (list (list "--getro" "/tmp/bk-dev") (list "--setro" "/tmp/bk-dev") (list "--getro" "/tmp/bk-dev")
                      (list "--setrw" "/tmp/bk-dev") (list "--getro" "/tmp/bk-dev")))
    (bk-case #t (list (list "--setra" "64" "/tmp/bk-dev") (list "--getra" "/tmp/bk-dev")
                      (list "--setra" "256" "/tmp/bk-dev") (list "--getra" "/tmp/bk-dev")
                      (list "--setra" "0" "/tmp/bk-dev") (list "--getra" "/tmp/bk-dev"))))
```
---
```output
same
same
same
```

### the block size set, one the kernel refuses, the buffers flushed, the partition table reread

```cu
(do (bk-case #t (list (list "--setbsz" "1024" "/tmp/bk-dev") (list "--getbsz" "/tmp/bk-dev")
                      (list "--setbsz" "3000" "/tmp/bk-dev") (list "--setbsz" "0" "/tmp/bk-dev")))
    (bk-case #t (list (list "--flushbufs" "/tmp/bk-dev") (list "--rereadpt" "/tmp/bk-dev"))))
```
---
```output
same
same
```

## the refusals

### the usage, numbers it will not read, a device it cannot open, a FILE

```cu
(do (bk-sh "printf abc > /tmp/bk-reg")
    (bk-case #f (list (list) (list "--getro") (list "--nope" "/tmp/bk-reg") (list "-getro" "/tmp/bk-reg")
                      (list "--getr" "/tmp/bk-reg") (list "/tmp/bk-reg" "--getro")))
    (bk-case #f (list (list "--getro" "/tmp/bk-reg" "/tmp/bk-reg") (list "--setbsz" "512")
                      (list "--setra" "8" "/tmp/bk-reg" "/tmp/bk-reg")))
    (bk-case #f (list (list "--setbsz" "x" "/nonexistent") (list "--setbsz" "/tmp/bk-reg")
                      (list "--setra" "-1" "/tmp/bk-reg") (list "--setra" "1k" "/tmp/bk-reg")
                      (list "--setra" "2147483648" "/tmp/bk-reg") (list "--setbsz" "4294967296" "/tmp/bk-reg")))
    (bk-case #f (list (list "--getsz" "/nonexistent") (list "--getsize64" "/tmp/bk-reg")
                      (list "--setro" "/tmp/bk-reg") (list "--setra" "8" "/tmp/bk-reg")
                      (list "--flushbufs" "/tmp")))
    (bk-sh "rm -f /tmp/bk-reg")
    ())
```
---
```output
same
same
same
same
```

## the clean-up

### nothing is left behind

```cu
(do (bk-sh bk-detach)
    (bk-sh "rm -f /tmp/bk-img /tmp/bk-log /tmp/bk-xo /tmp/bk-xe /tmp/bk-bo /tmp/bk-bx /tmp/bk-be /tmp/bk-bs")
    (display "gone"))
```
---
    gone
