# @weight 2

busybox's blkdiscard (util-linux/blkdiscard.c) against busybox-extra's,
as root.  A discard is compared on a fresh loop device for each side: an
8 MB image of x bytes on a loop device, reached through one node,
/tmp/bd-dev, so both sides name it alike.  Each case compares what the
applet writes, its status and the image's checksum after (the loop
driver punches each discarded range out of the image, which then reads
as zeros): `same`, or the two answers when they differ.

## the comparison

### the applet against busybox's, each on its own fresh loop device

```cu
(do (def bd-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def bd-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def bd-bb "/usr/local/bin/busybox-extra")
    (def bd-detach (%str-concat (list "for d in $(" bd-bb " losetup -a 2>/dev/null | grep /tmp/bd-img | cut -d: -f1); do " bd-bb " losetup -d $d; done; rm -f /tmp/bd-dev")))
    ; a fresh image of x bytes on a loop device, its node at /tmp/bd-dev:
    ; 0 once it is attached.  A loop device the VM made after the
    ; container started has no node in the container's /dev; it is made,
    ; block major 7 (the kernel's devices.txt)
    (def bd-fresh! (fn (_)
      (bd-sh (%str-concat (list "(" bd-detach "; rm -f /tmp/bd-img && dd if=/dev/zero bs=1M count=8 2>/dev/null | tr '\\0' x > /tmp/bd-img && "
                                "dev=$(" bd-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " bd-bb " losetup $dev /tmp/bd-img && "
                                "mknod /tmp/bd-dev b 7 ${dev#/dev/loop}) > /tmp/bd-log 2>&1")))))
    ; the image's checksum once its loop device is gone
    (def bd-image (fn (_)
      (do (bd-sh (%str-concat (list bd-detach "; cksum < /tmp/bd-img > /tmp/bd-ck")))
          (string-append "image " (file-read-all "/tmp/bd-ck")))))
    (def bd-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/bd-xo")) (e (file-open-write "/tmp/bd-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/bd-xo") "stderr:\n" (file-read-all "/tmp/bd-xe")
                             "status " (cu-int->str st) "\n")))))
    (def bd-b (fn (_ argv)
      (do (bd-sh (%str-concat (list bd-bb " " (Str8 join " " (map bd-q argv))
                                    " < /dev/null > /tmp/bd-bo 2> /tmp/bd-bx; echo $? > /tmp/bd-bs; sed '/^BusyBox v/{N;d;}' /tmp/bd-bx > /tmp/bd-be")))
          (%str-concat (list (file-read-all "/tmp/bd-bo") "stderr:\n" (file-read-all "/tmp/bd-be")
                             "status " (file-read-all "/tmp/bd-bs"))))))
    ; ARGV on one side: on a fresh loop device, its image's checksum after,
    ; where FRESH; a side whose device did not attach runs nothing, and the
    ; case says so rather than both sides failing alike
    (def bd-side (fn (_ fresh run argv)
      (match
        ((not fresh) (run argv))
        ((not (= (bd-fresh!) 0)) "no loop device\n")
        (#t (let ((out (run argv))) (string-append out (bd-image)))))))
    (def bd-case (fn (_ fresh argv)
      (do (def a (bd-side fresh bd-x argv))
          (def b (bd-side fresh bd-b argv))
          (display (match
                     ((string=? a "no loop device\n") a)
                     ((string=? a b) "same\n")
                     (#t (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= (bd-fresh!) 0) "made" (string-append "no loop device: " (Str8 replace "\n" " | " (file-read-all "/tmp/bd-log")))))
    (bd-image)
    ())
```
---
    made

## the discard

### a range, the whole device, from an offset to its end, from its end, past it

```cu
(do (bd-case #t (list "blkdiscard" "-o" "1M" "-l" "1M" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-o" "4M" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-o" "8M" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-o" "16M" "-l" "1" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-o" "1kB" "-l" "4KD" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-o" "4k" "-l" "8K" "/tmp/bd-dev")))
```
---
```output
same
same
same
same
same
same
same
```

### the secure one, -f, an option after DEVICE, and a DEVICE after --

```cu
(do (bd-case #t (list "blkdiscard" "-s" "-l" "1M" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "-f" "-l" "1M" "/tmp/bd-dev"))
    (bd-case #t (list "blkdiscard" "/tmp/bd-dev" "-l" "1M"))
    (bd-case #t (list "blkdiscard" "-l" "1M" "--" "/tmp/bd-dev")))
```
---
```output
same
same
same
same
```

## the refusals

### the usage, an option it has not, numbers it will not read, a FILE

```cu
(do (bd-sh "printf abc > /tmp/bd-reg")
    (bd-case #f (list "blkdiscard"))
    (bd-case #f (list "blkdiscard" "/tmp/bd-reg" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "-Z" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "-o" "x" "/nonexistent"))
    (bd-case #f (list "blkdiscard" "-o" "x" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "-l" "1kiB" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "-l" "18014398509481984k" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "/tmp/bd-reg"))
    (bd-case #f (list "blkdiscard" "-s" "-l" "1" "/tmp/bd-reg")))
```
---
```output
same
same
same
same
same
same
same
same
same
```

## the clean-up

```cu
(do (bd-sh bd-detach)
    (bd-sh "rm -f /tmp/bd-img /tmp/bd-reg /tmp/bd-log /tmp/bd-ck /tmp/bd-xo /tmp/bd-xe /tmp/bd-bo /tmp/bd-bx /tmp/bd-be /tmp/bd-bs")
    (display "gone"))
```
---
    gone
