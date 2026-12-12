# @weight 2

busybox's lsattr (e2fsprogs/lsattr.c) against busybox-extra's, as root.
Both list the one file system: an ext2 image made by busybox's mke2fs, on
a loop device, mounted at /tmp/ls-mnt, its attributes and a version set
by busybox's chattr, so each side reads the same entries in the same
order.  Each case compares what each side writes and its status: `same`,
or the two answers when they differ.

## the comparison

### the applet against busybox's, over one file system

```cu
(do (def ls-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def ls-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def ls-bb "/usr/local/bin/busybox-extra")
    (def ls-drop (%str-concat (list "umount /tmp/ls-mnt 2>/dev/null; for d in $(" ls-bb " losetup -a 2>/dev/null | grep /tmp/ls-img | cut -d: -f1); do " ls-bb " losetup -d $d; done; rm -f /tmp/ls-img")))
    ; an 8 MB ext2 at /tmp/ls-mnt: f with d and A and a version, g with
    ; none, .h with d, and d, a D directory holding x with S, .y, sub with
    ; z, a link and a FIFO.  A loop device the VM made after the container
    ; started has no node in the container's /dev; it is made, block major
    ; 7 (the kernel's devices.txt)
    (def ls-made (ls-sh (%str-concat (list "(" ls-drop "; mkdir -p /tmp/ls-mnt && dd if=/dev/zero of=/tmp/ls-img bs=1M count=8 2>/dev/null && "
                                           "dev=$(" ls-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " ls-bb " losetup $dev /tmp/ls-img && " ls-bb " mke2fs -q $dev >/dev/null && mount $dev /tmp/ls-mnt && "
                                           "cd /tmp/ls-mnt && : > f && : > g && : > .h && mkdir -p d/sub && : > d/x && : > d/.y && : > d/sub/z && ln -s ../f d/l && mkfifo d/p && "
                                           ls-bb " chattr +dA f && " ls-bb " chattr -v 42 f && " ls-bb " chattr +d .h && " ls-bb " chattr +D d && " ls-bb " chattr +S d/x) > /tmp/ls-log 2>&1"))))
    ; our applet, in /tmp/ls-mnt
    (def ls-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/ls-xo")) (e (file-open-write "/tmp/ls-xe")))
              (do ((syscall-door (lit chdir)) "/tmp/ls-mnt")
                  (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/ls-xo") "stderr:\n" (file-read-all "/tmp/ls-xe")
                             "status " (cu-int->str st) "\n")))))
    (def ls-b (fn (_ argv)
      (do (ls-sh (%str-concat (list "cd /tmp/ls-mnt && " ls-bb " " (Str8 join " " (map ls-q argv))
                                    " < /dev/null > /tmp/ls-bo 2> /tmp/ls-bx; echo $? > /tmp/ls-bs; sed '/^BusyBox v/{N;d;}' /tmp/ls-bx > /tmp/ls-be")))
          (%str-concat (list (file-read-all "/tmp/ls-bo") "stderr:\n" (file-read-all "/tmp/ls-be")
                             "status " (file-read-all "/tmp/ls-bs"))))))
    ; a case whose file system did not mount says so, rather than both
    ; sides matching on an empty directory
    (def ls-case (fn (_ argv)
      (if (not (= ls-made 0)) (display "no loop file system\n")
        (let ((a (ls-x argv)) (b (ls-b argv)))
          (display (if (string=? a b) "same\n" (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= ls-made 0) "made" (string-append "no loop file system: " (Str8 replace "\n" " | " (file-read-all "/tmp/ls-log")))))
    ())
```
---
    made

## the listings

### a directory's entries, with the dotted ones, recursed, and the working directory by default

```cu
(do (ls-case (list "lsattr" "/tmp/ls-mnt"))
    (ls-case (list "lsattr" "-a" "/tmp/ls-mnt"))
    (ls-case (list "lsattr" "-R" "/tmp/ls-mnt"))
    (ls-case (list "lsattr" "-Ra" "/tmp/ls-mnt/"))
    (ls-case (list "lsattr"))
    (ls-case (list "lsattr" "-R" "d")))
```
---
```output
same
same
same
same
same
same
```

### directories by name, long names, project IDs and versions

```cu
(do (ls-case (list "lsattr" "-d" "/tmp/ls-mnt" "/tmp/ls-mnt/d" "/tmp/ls-mnt/f"))
    (ls-case (list "lsattr" "-l" "/tmp/ls-mnt/f" "/tmp/ls-mnt/d/x" "/tmp/ls-mnt/g"))
    (ls-case (list "lsattr" "-dlpv" "/tmp/ls-mnt/f" "/tmp/ls-mnt/d"))
    (ls-case (list "lsattr" "-p" "-v" "/tmp/ls-mnt/f"))
    (ls-case (list "lsattr" "-Rlv" "/tmp/ls-mnt/d")))
```
---
```output
same
same
same
same
same
```

## the refusals

### a link, a FIFO, a FILE not there, an option after FILE, a FILE after --, and an option it has not

```cu
(do (ls-case (list "lsattr" "/tmp/ls-mnt/d/l" "/tmp/ls-mnt/d/p"))
    (ls-case (list "lsattr" "/nonexistent" "/tmp/ls-mnt/g"))
    (ls-case (list "lsattr" "/tmp/ls-mnt/f" "-d"))
    (ls-case (list "lsattr" "--" "-d"))
    (ls-case (list "lsattr" "-Z" "/tmp/ls-mnt/f")))
```
---
```output
same
same
same
same
same
```

## the clean-up

```cu
(do (ls-sh ls-drop)
    (ls-sh "rm -rf /tmp/ls-mnt /tmp/ls-log /tmp/ls-xo /tmp/ls-xe /tmp/ls-bo /tmp/ls-bx /tmp/ls-be /tmp/ls-bs")
    (display "gone")
    ())
```
---
    gone
