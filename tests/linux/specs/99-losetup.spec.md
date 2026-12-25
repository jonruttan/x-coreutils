# @weight 2

busybox's losetup (util-linux/losetup.c over libbb/loop.c) against
busybox-extra's, as root.  Each case runs its commands in turn for each
side, starting from a free loop device with nothing bound: an image of
8193 KiB, and the device reached through one node, /tmp/lo-dev, so both
sides name it alike.  A case compares what every command writes and its
status, then what busybox's blockdev reads back from the device: `same`,
or the two answers when they differ.

## the comparison

### the applet against busybox's, each from a free loop device

```cu
(do (def lo-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def lo-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def lo-bb "/usr/local/bin/busybox-extra")
    (def lo-detach (%str-concat (list "for d in $(" lo-bb " losetup -a 2>/dev/null | grep /tmp/lo-img | cut -d: -f1); do " lo-bb " losetup -d $d; done; rm -f /tmp/lo-dev")))
    ; the image, and the next free loop device with nothing bound, its
    ; node at /tmp/lo-dev: 0 once both are there.  A loop device the VM
    ; made after the container started has no node in the container's
    ; /dev; it is made, block major 7 (the kernel's devices.txt)
    (def lo-fresh! (fn (_)
      (lo-sh (%str-concat (list "(" lo-detach "; rm -f /tmp/lo-img && dd if=/dev/zero of=/tmp/lo-img bs=1k count=8193 2>/dev/null && "
                                "dev=$(" lo-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && "
                                "mknod /tmp/lo-dev b 7 ${dev#/dev/loop}) > /tmp/lo-log 2>&1")))))
    (def lo-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/lo-xo")) (e (file-open-write "/tmp/lo-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/lo-xo") "stderr:\n" (file-read-all "/tmp/lo-xe")
                             "status " (cu-int->str st) "\n")))))
    (def lo-b (fn (_ argv)
      (do (lo-sh (%str-concat (list lo-bb " " (Str8 join " " (map lo-q argv))
                                    " < /dev/null > /tmp/lo-bo 2> /tmp/lo-bx; echo $? > /tmp/lo-bs; sed '/^BusyBox v/{N;d;}' /tmp/lo-bx > /tmp/lo-be")))
          (%str-concat (list (file-read-all "/tmp/lo-bo") "stderr:\n" (file-read-all "/tmp/lo-be")
                             "status " (file-read-all "/tmp/lo-bs"))))))
    ; what the device is once a side's commands have run: read-only or
    ; not and its size, by busybox's blockdev, or that nothing is bound
    (def lo-probe (fn (_)
      (do (lo-sh (%str-concat (list "(" lo-bb " blockdev --getro /tmp/lo-dev; " lo-bb " blockdev --getsize64 /tmp/lo-dev) > /tmp/lo-pr 2>&1")))
          (string-append "device:\n" (file-read-all "/tmp/lo-pr")))))
    ; the commands LINES, each losetup's words, run in turn on one side,
    ; then the probe; a side whose device was not made runs nothing, and
    ; the case says so rather than both sides failing alike
    (def lo-side (fn (_ run lines)
      (if (not (= (lo-fresh!) 0)) "no loop device\n"
        (do (def said (%str-concat (map (fn (_ words) (run (pair "losetup" words))) lines)))
            (string-append said (lo-probe))))))
    (def lo-case (fn (_ lines)
      (do (def a (lo-side lo-x lines))
          (def b (lo-side lo-b lines))
          (display (match
                     ((string=? a "no loop device\n") a)
                     ((string=? a b) "same\n")
                     (#t (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= (lo-fresh!) 0) "made" (string-append "no loop device: " (Str8 replace "\n" " | " (file-read-all "/tmp/lo-log")))))
    ())
```
---
    made

## the binding

### the applet's own answers: bound, shown, bound at an offset and read-only

The image is 8193 KiB, 8389632 bytes; 4096 in, the device is 8385536.

```cu
(do (display (lo-side lo-x (list (list "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev"))))
    (display (lo-side lo-x (list (list "-r" "-o" "4096" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))))
```
---
```output
stderr:
status 0
/tmp/lo-dev: 0 /tmp/lo-img
stderr:
status 0
device:
0
8389632
stderr:
status 0
/tmp/lo-dev: 4096 /tmp/lo-img
stderr:
status 0
device:
1
8385536
```

### bound, shown, bound again, resized, unbound, shown, unbound again

```cu
(do (lo-case (list (list "/tmp/lo-dev") (list "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")
                   (list "/tmp/lo-dev" "/tmp/lo-img") (list "-c" "/tmp/lo-dev") (list "-d" "/tmp/lo-dev")
                   (list "/tmp/lo-dev") (list "-d" "/tmp/lo-dev") (list "-c" "/tmp/lo-dev")))
    (lo-case (list (list "-o" "4096" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "-r" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "-P" "-r" "-o" "512" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "-d" "-r" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev"))))
```
---
```output
same
same
same
same
same
```

### a name past LO_NAME_SIZE is cut; an offset at the file's end and at a u64's; a directory for FILE

```cu
(do (lo-sh "ln -sf /tmp/lo-img /tmp/lo-img-a-name-longer-than-the-sixty-three-bytes-lo-file-name-holds")
    (lo-case (list (list "/tmp/lo-dev" "/tmp/lo-img-a-name-longer-than-the-sixty-three-bytes-lo-file-name-holds")
                   (list "/tmp/lo-dev")))
    (lo-case (list (list "-o" "8389632" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "-o" "18446744073709551615" "/tmp/lo-dev" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "/tmp/lo-dev" "/tmp") (list "/tmp/lo-dev")))
    (lo-sh "rm -f /tmp/lo-img-a-name-longer-than-the-sixty-three-bytes-lo-file-name-holds")
    ())
```
---
```output
same
same
same
same
```

## the free device

### -f names it, -f FILE binds it, -a shows it

```cu
(do (lo-case (list (list "-f") (list "-f" "/tmp/lo-img") (list "-a") (list "-f") (list "/tmp/lo-dev")))
    (lo-case (list (list "-r" "-o" "1024" "-f" "/tmp/lo-img") (list "/tmp/lo-dev") (list "-a")))
    (lo-case (list (list "-d" "-f" "/tmp/lo-img") (list "/tmp/lo-dev")))
    (lo-case (list (list "-o" "x" "-f") (list "-f" "/nonexistent") (list "-o" "x" "-f" "/tmp/lo-img") (list "-a"))))
```
---
```output
same
same
same
same
```

## the refusals

### the usage, the exclusions, an offset it will not read, a device that is none

```cu
(do (lo-sh "printf abc > /tmp/lo-reg")
    (lo-case (list (list) (list "-c") (list "-d") (list "-r" "/tmp/lo-dev") (list "-o" "5" "/tmp/lo-dev")
                   (list "/tmp/lo-dev" "/tmp/lo-img" "/tmp/lo-img") (list "-x") (list "-o")))
    (lo-case (list (list "-r" "-d" "/tmp/lo-dev") (list "-f" "-d" "/tmp/lo-dev") (list "-P" "-a") (list "-f" "-a")
                   (list "-a" "-d" "/tmp/lo-dev") (list "-rd" "/tmp/lo-dev" "/tmp/lo-img")))
    (lo-case (list (list "-o" "x" "/tmp/lo-dev" "/tmp/lo-img") (list "-o" "1k" "/tmp/lo-dev" "/tmp/lo-img")
                   (list "-o" "-1" "/tmp/lo-dev" "/tmp/lo-img")
                   (list "-o" "18446744073709551616" "/tmp/lo-dev" "/tmp/lo-img")))
    (lo-case (list (list "/tmp/lo-reg" "/tmp/lo-img") (list "/nonexistent" "/tmp/lo-img")
                   (list "/tmp/lo-dev" "/nonexistent") (list "/tmp/lo-reg") (list "-d" "/tmp/lo-reg")
                   (list "-c" "/tmp/lo-reg") (list "/nonexistent") (list "-d" "/nonexistent")
                   (list "-c" "/nonexistent") (list "/dev/null" "/tmp/lo-img") (list "/dev/null")))
    (lo-sh "rm -f /tmp/lo-reg")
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
(do (lo-sh lo-detach)
    (lo-sh "rm -f /tmp/lo-img /tmp/lo-log /tmp/lo-pr /tmp/lo-xo /tmp/lo-xe /tmp/lo-bo /tmp/lo-bx /tmp/lo-be /tmp/lo-bs")
    (display "gone"))
```
---
    gone
