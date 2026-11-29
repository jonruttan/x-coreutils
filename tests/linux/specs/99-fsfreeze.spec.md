# @weight 2

busybox's fsfreeze (util-linux/fsfreeze.c) against busybox-extra's, as
root.  Freezing and thawing are compared on a fresh file system for each
side: an ext2 image made by busybox's mke2fs, on a loop device, mounted
at /tmp/fz-mnt.  A case runs its lines in turn on each side and compares
what each writes and its status: `same`, or the two answers when they
differ.  Nothing but /tmp/fz-mnt is ever frozen, and it is thawed before
it is unmounted.

## the comparison

### the applet against busybox's, each on its own fresh file system

```cu
(do (def fz-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def fz-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def fz-bb "/usr/local/bin/busybox-extra")
    (def fz-drop "mountpoint -q /tmp/fz-mnt && { /usr/local/bin/busybox-extra fsfreeze --unfreeze /tmp/fz-mnt 2>/dev/null; umount /tmp/fz-mnt; }; for d in $(/usr/local/bin/busybox-extra losetup -a 2>/dev/null | grep /tmp/fz-img | cut -d: -f1); do /usr/local/bin/busybox-extra losetup -d $d; done; rm -f /tmp/fz-img")
    ; a fresh 8 MB ext2 at /tmp/fz-mnt: 0 once it is mounted.  A loop
    ; device the VM made after the container started has no node in the
    ; container's /dev; it is made, block major 7 (the kernel's devices.txt)
    (def fz-fresh! (fn (_)
      (fz-sh (%str-concat (list "(" fz-drop "; mkdir -p /tmp/fz-mnt && dd if=/dev/zero of=/tmp/fz-img bs=1M count=8 2>/dev/null && "
                                "dev=$(" fz-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " fz-bb " losetup $dev /tmp/fz-img && " fz-bb " mke2fs -q $dev >/dev/null && mount $dev /tmp/fz-mnt) > /tmp/fz-log 2>&1")))))
    (def fz-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/fz-xo")) (e (file-open-write "/tmp/fz-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/fz-xo") "stderr:\n" (file-read-all "/tmp/fz-xe")
                             "status " (cu-int->str st) "\n")))))
    (def fz-b (fn (_ argv)
      (do (fz-sh (%str-concat (list fz-bb " " (Str8 join " " (map fz-q argv))
                                    " < /dev/null > /tmp/fz-bo 2> /tmp/fz-bx; echo $? > /tmp/fz-bs; sed '/^BusyBox v/{N;d;}' /tmp/fz-bx > /tmp/fz-be")))
          (%str-concat (list (file-read-all "/tmp/fz-bo") "stderr:\n" (file-read-all "/tmp/fz-be")
                             "status " (file-read-all "/tmp/fz-bs"))))))
    ; each of LINES in turn on each side, each side after a fresh file
    ; system where FRESH
    ; a side whose file system did not mount runs nothing, so a freeze
    ; never reaches the container's own
    (def fz-side (fn (_ fresh run lines)
      (if (if fresh (not (= (fz-fresh!) 0)) #f) "no loop file system\n"
        (%str-concat (map run lines)))))
    (def fz-case (fn (_ fresh lines)
      (do (def a (fz-side fresh fz-x lines))
          (def b (fz-side fresh fz-b lines))
          (display (match
                     ((string=? a "no loop file system\n") a)
                     ((string=? a b) "same\n")
                     (#t (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= (fz-fresh!) 0) "made" (string-append "no loop file system: " (Str8 replace "\n" " | " (file-read-all "/tmp/fz-log")))))
    ())
```
---
    made

## the calls

### a freeze, a second one, a thaw, a second one; by prefixes and after MOUNTPOINT

```cu
(do (fz-case #t (list (list "fsfreeze" "--freeze" "/tmp/fz-mnt") (list "fsfreeze" "--freeze" "/tmp/fz-mnt")
                      (list "fsfreeze" "--unfreeze" "/tmp/fz-mnt") (list "fsfreeze" "--unfreeze" "/tmp/fz-mnt")))
    (fz-case #t (list (list "fsfreeze" "--fr" "/tmp/fz-mnt") (list "fsfreeze" "/tmp/fz-mnt" "--un")))
    (fz-sh fz-drop)
    ())
```
---
```output
same
same
```

## the refusals

### the usage, an option it has not, and a MOUNTPOINT that cannot be opened, none of them a real mount

```cu
(do (fz-case #f (list (list "fsfreeze")))
    (fz-case #f (list (list "fsfreeze" "--freeze")))
    (fz-case #f (list (list "fsfreeze" "/nonexistent")))
    (fz-case #f (list (list "fsfreeze" "--freeze" "--unfreeze" "/nonexistent")))
    (fz-case #f (list (list "fsfreeze" "--freeze" "/nonexistent" "/nonexistent2")))
    (fz-case #f (list (list "fsfreeze" "--bogus" "/nonexistent")))
    (fz-case #f (list (list "fsfreeze" "-f" "/nonexistent")))
    (fz-case #f (list (list "fsfreeze" "--freeze" "/nonexistent"))))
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
```

## the clean-up

```cu
(do (fz-sh fz-drop)
    (fz-sh "rm -rf /tmp/fz-mnt /tmp/fz-log /tmp/fz-xo /tmp/fz-xe /tmp/fz-bo /tmp/fz-bx /tmp/fz-be /tmp/fz-bs")
    (display "gone")
    ())
```
---
    gone
