# @weight 1

busybox's losetup (util-linux/losetup.c over libbb/loop.c).  No loop
device is touched here: the cases are the line getopt32 reads, with its
order-bound exclusions, and what a file that is no loop device answers,
ENOTTY, under the name busybox says it by.  Binding, showing and
unbinding are compared with busybox's own in the Linux leg.

## the fixture

### a run of an applet: what it writes and its status, or its first line of stderr and its status

```cu
(do (def lo-f (fn (_ n) (string-append "/tmp/x-cu-losetup." n)))
    (def lo-run (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (lo-f "out"))) (ee (file-open-write (lo-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                st)))))
    (def lo-show (fn (_ argv)
      (do (def st (lo-run argv))
          (display (%str-concat (list (file-read-all (lo-f "out")) "stderr:\n"
                                        (file-read-all (lo-f "err")) "status " (cu-int->str st) "\n")))
          ())))
    (def lo-brief (fn (_ argv)
      (do (def st (lo-run argv))
          (display (%str-concat (list (first (Str8 split "\n" (file-read-all (lo-f "err"))))
                                        " | status " (cu-int->str st) "\n")))
          ())))
    (file-write-all (lo-f "d") "0123456789")
    (file-write-all (lo-f "e") "0123456789")
    (display "made"))
```
---
    made

## the line

### no words: the usage

```cu
(lo-show (list "losetup"))
```
---
```output
stderr:
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices
	losetup -c LOOPDEV: reread file size
	losetup -d LOOPDEV: disassociate
	losetup -a: show status
	losetup -f: show next free loop device

	-o OFS	Start OFS bytes into FILE
	-P	Scan for partitions
	-r	Read-only
	-f	Show/use next free loop device
status 1
```

### -c or -d with no device, a binding's letters with one word, three words: the usage

```cu
(do (lo-brief (list "losetup" "-c"))
    (lo-brief (list "losetup" "-d"))
    (lo-brief (list "losetup" "-r" (lo-f "d")))
    (lo-brief (list "losetup" "-o" "5" (lo-f "d")))
    (lo-brief (list "losetup" "-c" "-r" (lo-f "d")))
    (lo-brief (list "losetup" (lo-f "d") (lo-f "e") (lo-f "e"))))
```
---
```output
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
```

### -d after a letter it excludes is the usage; before one it is one more letter, and the two words are bound

A LOOPDEV that is no block device leaves errno 0, so FILE is named with
no text after it.

```cu
(do (lo-brief (list "losetup" "-r" "-d" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "0" "-d" (lo-f "d")))
    (lo-brief (list "losetup" "-P" "-a"))
    (lo-brief (list "losetup" "-d" "-r" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-dr" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-rd" (lo-f "d") (lo-f "e"))))
```
---
```output
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
losetup: /tmp/x-cu-losetup.e | status 1
losetup: /tmp/x-cu-losetup.e | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
```

## the binding

### FILE that does not open, LOOPDEV that is not there, LOOPDEV that is no block device

```cu
(do (lo-show (list "losetup" (lo-f "d") "/nonexistent"))
    (lo-show (list "losetup" "/nonexistent" (lo-f "e")))
    (lo-show (list "losetup" (lo-f "d") (lo-f "e")))
    (lo-show (list "losetup" "-r" "-P" (lo-f "d") (lo-f "e"))))
```
---
```output
stderr:
losetup: /nonexistent: No such file or directory
status 1
stderr:
losetup: /tmp/x-cu-losetup.e: No such file or directory
status 1
stderr:
losetup: /tmp/x-cu-losetup.e
status 1
stderr:
losetup: /tmp/x-cu-losetup.e
status 1
```

### -o is read as xatoull reads it, once there are two words to bind

```cu
(do (lo-brief (list "losetup" "-o" "x" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "1k" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "-1" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "18446744073709551616" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "18446744073709551615" (lo-f "d") (lo-f "e")))
    (lo-brief (list "losetup" "-o" "x" (lo-f "d"))))
```
---
```output
losetup: invalid number 'x' | status 1
losetup: invalid number '1k' | status 1
losetup: invalid number '-1' | status 1
losetup: invalid number '18446744073709551616' | status 1
losetup: /tmp/x-cu-losetup.e | status 1
Usage: losetup [-rP] [-o OFS] {-f|LOOPDEV} FILE: associate loop devices | status 1
```

## the device

### a device that does not open

```cu
(do (lo-show (list "losetup" "/nonexistent"))
    (lo-show (list "losetup" "-d" "/nonexistent"))
    (lo-show (list "losetup" "-c" "/nonexistent")))
```
---
```output
stderr:
losetup: /nonexistent: No such file or directory
status 1
stderr:
losetup: /nonexistent: No such file or directory
status 1
stderr:
losetup: can't open '/nonexistent': No such file or directory
status 1
```

### a file that is no loop device: ENOTTY, under the device's name, and under the request's for -c

```cu
(do (lo-show (list "losetup" (lo-f "d")))
    (lo-show (list "losetup" "-d" (lo-f "d")))
    (lo-show (list "losetup" "-c" (lo-f "d"))))
```
---
```output
stderr:
losetup: /tmp/x-cu-losetup.d: Inappropriate ioctl for device
status 1
stderr:
losetup: /tmp/x-cu-losetup.d: Inappropriate ioctl for device
status 1
stderr:
losetup: LOOP_SET_CAPACITY: Inappropriate ioctl for device
status 1
```

## the clean-up

### nothing is left behind

```cu
(do (map (fn (_ n) (when (file-exists? (lo-f n)) (file-unlink (lo-f n)))) (list "d" "e" "out" "err"))
    (display "gone"))
```
---
    gone
