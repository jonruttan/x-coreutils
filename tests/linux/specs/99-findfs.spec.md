# @weight 2

busybox's findfs (util-linux/findfs.c) against busybox-extra's, as root, with
two volumes of known label and UUID on loop devices: an XFS superblock and an
ext2 one, each device reached through a node under /dev/ff-dir.  Both sides
search the same /dev, the host's own devices with them.

## the comparison

### the applet against busybox's, and the two devices

```cu
(do (def ff-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def ff-bb "/usr/local/bin/busybox-extra")
    (def ff-detach (%str-concat (list "for d in $(" ff-bb " losetup -a 2>/dev/null | grep /tmp/ff-img | cut -d: -f1); do " ff-bb " losetup -d $d; done; rm -rf /dev/ff-dir")))
    (def ff-image (fn (_ path pieces)
      (let ((fd (file-open-write path)))
        (do (file-truncate fd 1048576)
            (map (fn (_ p) (do (file-seek fd (first p)) (file-write-run fd (cu-run-bytes (rest p) (length (rest p)))))) pieces)
            (file-close fd)))))
    (def ff-text (fn (_ s) (map (fn (_ k) (byte-at s k)) (List range 0 (byte-len s)))))
    ; the UUIDs abababab-... and cdcdcdcd-...
    (ff-image "/tmp/ff-img1"
      (list (pair 0 (ff-text "XFSB")) (pair 32 (map (fn (_ k) 0xAB) (List range 0 16))) (pair 108 (ff-text "ff one"))))
    (ff-image "/tmp/ff-img2"
      (list (pair 1080 (list 0x53 0xEF)) (pair 1128 (map (fn (_ k) 0xCD) (List range 0 16))) (pair 1144 (ff-text "ff-two"))))
    ; a loop device for image N, and its node; block major 7 (the kernel's
    ; devices.txt), made in /dev where the container has none
    (def ff-up (fn (_ n)
      (%str-concat (list "dev=$(" ff-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && "
                         ff-bb " losetup $dev /tmp/ff-img" n " && mknod /dev/ff-dir/" n " b 7 ${dev#/dev/loop}"))))
    (def ff-x (fn (_ words)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/ff-xo")) (e (file-open-write "/tmp/ff-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run (pair "findfs" words) "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/ff-xo") "stderr:\n" (file-read-all "/tmp/ff-xe")
                             "status " (cu-int->str st) "\n")))))
    (def ff-b (fn (_ words)
      (do (ff-sh (%str-concat (list ff-bb " findfs " (Str8 join " " (map (fn (_ w) (%str-concat (list "'" w "'"))) words))
                                    " < /dev/null > /tmp/ff-bo 2> /tmp/ff-bx; echo $? > /tmp/ff-bs; sed '/^BusyBox v/{N;d;}' /tmp/ff-bx > /tmp/ff-be")))
          (%str-concat (list (file-read-all "/tmp/ff-bo") "stderr:\n" (file-read-all "/tmp/ff-be")
                             "status " (file-read-all "/tmp/ff-bs"))))))
    (def ff-case (fn (_ words)
      (do (def a (ff-x words))
          (def b (ff-b words))
          (display (if (string=? a b) (%str-concat (list (Str8 join " " words) ": same\n"))
                     (%str-concat (list (Str8 join " " words) ": ours:\n" a "busybox:\n" b)))))))
    (if (= (ff-sh (%str-concat (list "(" ff-detach "; mkdir /dev/ff-dir && " (ff-up "1") " && " (ff-up "2") ") > /tmp/ff-log 2>&1"))) 0)
      (display "made")
      (display (file-read-all "/tmp/ff-log"))))
```
---
    made

## the search

### found by its label or UUID, by the device's own name or the node's, whichever is walked first

```cu
(do ; the status and whether the device printed holds VOLUME's image
    (def ff-found (fn (_ word volume)
      (do (def a (ff-x (list word)))
          (def dev (first (Str8 split "\n" a)))
          (display (%str-concat (list word " " (if (= (ff-sh (%str-concat (list "[ -b '" dev "' ] && cmp -s '" dev "' /tmp/ff-img" volume))) 0) "its device" a) "\n"))))))
    (ff-found "LABEL=ff one" "1")
    (ff-found "LABEL=ff-two" "2")
    (ff-found "UUID=abababab-abab-abab-abab-abababababab" "1")
    (ff-found "UUID=CDCDCDCD-cdcd-CDCD-cdcd-CDCDCDCDCDCD" "2")
    ())
```
---
```output
LABEL=ff one its device
LABEL=ff-two its device
UUID=abababab-abab-abab-abab-abababababab its device
UUID=CDCDCDCD-cdcd-CDCD-cdcd-CDCDCDCDCDCD its device
```

### the same as busybox: found, a label in the wrong case, nothing of the name, an empty label, words after the first, no search at all

```cu
(do (map ff-case
      (list (list "LABEL=ff one") (list "LABEL=ff-two") (list "LABEL=FF-TWO") (list "LABEL=ff") (list "LABEL=")
            (list "UUID=abababab-abab-abab-abab-abababababab") (list "UUID=CDCDCDCD-cdcd-CDCD-cdcd-CDCDCDCDCDCD")
            (list "UUID=00000000") (list "LABEL=ff-two" "LABEL=ff one") (list "/dev/ff-dir/1") (list "ff-two") (list "-x")))
    ())
```
---
```output
LABEL=ff one: same
LABEL=ff-two: same
LABEL=FF-TWO: same
LABEL=ff: same
LABEL=: same
UUID=abababab-abab-abab-abab-abababababab: same
UUID=CDCDCDCD-cdcd-CDCD-cdcd-CDCDCDCDCDCD: same
UUID=00000000: same
LABEL=ff-two LABEL=ff one: same
/dev/ff-dir/1: same
ff-two: same
-x: same
```

### an empty UUID is the first volume's that has none

```cu
(do ; the ext2 volume's UUID zeroed: one volume at least is without
    (ff-sh "dd if=/dev/zero of=/dev/ff-dir/2 bs=1 seek=1128 count=16 conv=notrunc > /tmp/ff-log 2>&1; sync")
    (ff-case (list "UUID="))
    (display (Str8 starts? "/dev/" (ff-x (list "UUID=")))))
```
---
```output
UUID=: same
#t
```

## the clean-up

### nothing is left behind

```cu
(do (ff-sh ff-detach)
    (map (fn (_ n) (when (file-exists? (string-append "/tmp/ff-" n)) (file-unlink (string-append "/tmp/ff-" n))))
      (list "img1" "img2" "xo" "xe" "bo" "bx" "be" "bs" "log"))
    (display "gone"))
```
---
    gone
