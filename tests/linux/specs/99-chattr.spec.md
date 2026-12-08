# @weight 2

busybox's chattr (e2fsprogs/chattr.c) against busybox-extra's, as root.
Attributes are compared on a fresh file system for each side: an ext2
image made by busybox's mke2fs, on a loop device, mounted at /tmp/ch-mnt,
holding a file f and a directory d with a file, a FIFO and a symbolic link
in it.  A case runs its lines in turn on each side, then has busybox's
lsattr list what the file system holds, and compares what each side
wrote and its status: `same`, or the two answers when they differ.

## the comparison

### the applet against busybox's, each on its own fresh file system

```cu
(do (def ch-q (fn (_ w) (string-append "'" (Str8 replace "'" "'\\''" w) "'")))
    (def ch-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def ch-bb "/usr/local/bin/busybox-extra")
    (def ch-drop (%str-concat (list "umount /tmp/ch-mnt 2>/dev/null; for d in $(" ch-bb " losetup -a 2>/dev/null | grep /tmp/ch-img | cut -d: -f1); do " ch-bb " losetup -d $d; done; rm -f /tmp/ch-img")))
    ; a fresh 8 MB ext2 at /tmp/ch-mnt, its files made: 0 once it is.  A
    ; loop device the VM made after the container started has no node in
    ; the container's /dev; it is made, block major 7 (the kernel's
    ; devices.txt)
    (def ch-fresh! (fn (_)
      (ch-sh (%str-concat (list "(" ch-drop "; mkdir -p /tmp/ch-mnt && dd if=/dev/zero of=/tmp/ch-img bs=1M count=8 2>/dev/null && "
                                "dev=$(" ch-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " ch-bb " losetup $dev /tmp/ch-img && " ch-bb " mke2fs -q $dev >/dev/null && mount $dev /tmp/ch-mnt && "
                                "cd /tmp/ch-mnt && : > f && mkdir d && : > d/f && mkfifo d/p && ln -s f d/l) > /tmp/ch-log 2>&1")))))
    (def ch-x (fn (_ argv)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/ch-xo")) (e (file-open-write "/tmp/ch-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run argv "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/ch-xo") "stderr:\n" (file-read-all "/tmp/ch-xe")
                             "status " (cu-int->str st) "\n")))))
    (def ch-b (fn (_ argv)
      (do (ch-sh (%str-concat (list ch-bb " " (Str8 join " " (map ch-q argv))
                                    " < /dev/null > /tmp/ch-bo 2> /tmp/ch-bx; echo $? > /tmp/ch-bs; sed '/^BusyBox v/{N;d;}' /tmp/ch-bx > /tmp/ch-be")))
          (%str-concat (list (file-read-all "/tmp/ch-bo") "stderr:\n" (file-read-all "/tmp/ch-be")
                             "status " (file-read-all "/tmp/ch-bs"))))))
    ; what busybox's lsattr lists of the file system: every entry, sorted,
    ; as each fresh file system hashes its directories with a seed of its
    ; own; then the project IDs, and the versions of VERSIONED alone, as a
    ; new inode's generation is random
    (def ch-listed (fn (_ versioned)
      (do (ch-sh (%str-concat (list "cd /tmp/ch-mnt && { " ch-bb " lsattr -R -a . 2>&1 | sort; " ch-bb " lsattr -d -p . f d d/f; "
                                    (if (string=? versioned "") "" (%str-concat (list ch-bb " lsattr -d -v " versioned "; ")))
                                    "} > /tmp/ch-ls 2>&1")))
          (string-append "lsattr:\n" (file-read-all "/tmp/ch-ls")))))
    ; each of LINES in turn on each side, each side after a fresh file
    ; system where FRESH, #t or the paths whose versions are listed; a side
    ; whose file system did not mount runs nothing, and the case says so
    ; rather than matching an unmounted directory on both sides
    (def ch-side (fn (_ fresh run lines)
      (if (if fresh (not (= (ch-fresh!) 0)) #f) "no loop file system\n"
        (%str-concat (append (map run lines)
                       (if fresh (list (ch-listed (if (eq? fresh #t) "" fresh))) ()))))))
    (def ch-case (fn (_ fresh lines)
      (do (def a (ch-side fresh ch-x lines))
          (def b (ch-side fresh ch-b lines))
          (display (match
                     ((string=? a "no loop file system\n") a)
                     ((string=? a b) "same\n")
                     (#t (%str-concat (list "ours:\n" a "busybox:\n" b))))))))
    (display (if (= (ch-fresh!) 0) "made" (string-append "no loop file system: " (Str8 replace "\n" " | " (file-read-all "/tmp/ch-log")))))
    ())
```
---
    made

## the attributes

### added, removed and set; D kept off a file; then cleared

```cu
(do (ch-case #t (list (list "chattr" "+ai" "/tmp/ch-mnt/f")))
    (ch-case #t (list (list "chattr" "+adS" "/tmp/ch-mnt/f") (list "chattr" "-a" "+A" "/tmp/ch-mnt/f")))
    (ch-case #t (list (list "chattr" "=dA" "/tmp/ch-mnt/f" "/tmp/ch-mnt/d")))
    (ch-case #t (list (list "chattr" "+D" "/tmp/ch-mnt/f" "/tmp/ch-mnt/d")))
    (ch-case #t (list (list "chattr" "+dA" "/tmp/ch-mnt/f") (list "chattr" "=" "/tmp/ch-mnt/f")))
    ())
```
---
```output
same
same
same
same
same
```

### under -R: a directory's files, its FIFO passed over, its link not followed

```cu
(do (ch-case #t (list (list "chattr" "-R" "+d" "/tmp/ch-mnt/d")))
    (ch-case #t (list (list "chattr" "+d" "-R" "/tmp/ch-mnt/d/") (list "chattr" "-Rd" "/tmp/ch-mnt")))
    (ch-case #t (list (list "chattr" "+d" "/tmp/ch-mnt/d/l" "/tmp/ch-mnt/d/p")))
    ())
```
---
```output
same
same
same
```

### a version, a project ID, and attributes ext2 has not

```cu
(do (ch-case "f d" (list (list "chattr" "-v" "7" "/tmp/ch-mnt/f") (list "chattr" "-Vfv" "4294967295" "+d" "/tmp/ch-mnt/d")))
    (ch-case #t (list (list "chattr" "-p" "3" "/tmp/ch-mnt/f")))
    (ch-case #t (list (list "chattr" "+c" "/tmp/ch-mnt/f") (list "chattr" "+E" "/tmp/ch-mnt/f")
                      (list "chattr" "+C" "/tmp/ch-mnt/f") (list "chattr" "+V" "/tmp/ch-mnt/f")))
    (ch-sh ch-drop)
    ())
```
---
```output
same
same
same
```

## the refusals

### the usage, the checks, numbers it will not read, a FILE not there

```cu
(do (ch-case #f (list (list "chattr")))
    (ch-case #f (list (list "chattr" "-R")))
    (ch-case #f (list (list "chattr" "+s" "/nonexistent")))
    (ch-case #f (list (list "chattr" "--" "/nonexistent")))
    (ch-case #f (list (list "chattr" "=a" "-v")))
    (ch-case #f (list (list "chattr" "=a" "+i" "/nonexistent")))
    (ch-case #f (list (list "chattr" "+a" "-a" "/nonexistent")))
    (ch-case #f (list (list "chattr" "-R" "/nonexistent")))
    (ch-case #f (list (list "chattr" "-v" "x" "/nonexistent")))
    (ch-case #f (list (list "chattr" "-p" "4294967296" "/nonexistent")))
    (ch-case #f (list (list "chattr" "+a" "/nonexistent" "/nonexistent2"))))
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
same
same
```

## the clean-up

```cu
(do (ch-sh ch-drop)
    (ch-sh "rm -rf /tmp/ch-mnt /tmp/ch-log /tmp/ch-ls /tmp/ch-xo /tmp/ch-xe /tmp/ch-bo /tmp/ch-bx /tmp/ch-be /tmp/ch-bs")
    (display "gone")
    ())
```
---
    gone
