# @weight 1

busybox's blkdiscard (util-linux/blkdiscard.c): one DEVICE, opened
O_RDWR|O_EXCL, -o and -l read by xatoull_sfx with kMG_suffixes, -s, and
-f taken for nothing.  Darwin has none of the block requests, so here
each is ENOTTY; what the kernel discards is compared with busybox's own
in the Linux leg.

## the fixture

### a run of an applet, what it writes and its status

```cu
(do (def bd-f (fn (_ n) (string-append "/tmp/x-cu-blkdiscard." n)))
    (def bd-show (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (bd-f "out"))) (ee (file-open-write (bd-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                (display (%str-concat (list (file-read-all (bd-f "out")) "stderr:\n"
                                              (file-read-all (bd-f "err")) "status " (cu-int->str st) "\n")))
                ())))))
    (file-write-all (bd-f "d") "0123456789")
    (display "made"))
```
---
    made

## the line

### no DEVICE, or two: the usage

```cu
(do (bd-show (list "blkdiscard"))
    (bd-show (list "blkdiscard" (bd-f "d") (bd-f "d"))))
```
---
```output
stderr:
Usage: blkdiscard [-o OFS] [-l LEN] [-s] DEVICE

Discard sectors on DEVICE

	-o OFS	Byte offset into device
	-l LEN	Number of bytes to discard
	-s	Perform a secure discard
status 1
stderr:
Usage: blkdiscard [-o OFS] [-l LEN] [-s] DEVICE

Discard sectors on DEVICE

	-o OFS	Byte offset into device
	-l LEN	Number of bytes to discard
	-s	Perform a secure discard
status 1
```

### an option it has not

```cu
(bd-show (list "blkdiscard" "-Z" (bd-f "d")))
```
---
```output
stderr:
blkdiscard: unrecognized option: Z
Usage: blkdiscard [-o OFS] [-l LEN] [-s] DEVICE

Discard sectors on DEVICE

	-o OFS	Byte offset into device
	-l LEN	Number of bytes to discard
	-s	Perform a secure discard
status 1
```

## the device

### a DEVICE that cannot be opened is said before any number is read

```cu
(bd-show (list "blkdiscard" "-o" "x" "/nonexistent"))
```
---
```output
stderr:
blkdiscard: can't open '/nonexistent': No such file or directory
status 1
```

## the numbers

### a word that is no number, a suffix kMG_suffixes has not, one too big

```cu
(do (bd-show (list "blkdiscard" "-o" "x" (bd-f "d")))
    (bd-show (list "blkdiscard" "-l" "+1" (bd-f "d")))
    (bd-show (list "blkdiscard" "-l" "1kiB" (bd-f "d")))
    (bd-show (list "blkdiscard" "-o" "1m" "-l" "1" (bd-f "d")))
    (bd-show (list "blkdiscard" "-l" "18446744073709551616" (bd-f "d")))
    (bd-show (list "blkdiscard" "-l" "18014398509481984k" (bd-f "d"))))
```
---
```output
stderr:
blkdiscard: invalid number 'x'
status 1
stderr:
blkdiscard: invalid number '+1'
status 1
stderr:
blkdiscard: invalid number '1kiB'
status 1
stderr:
blkdiscard: invalid number '1m'
status 1
stderr:
blkdiscard: invalid number '18446744073709551616'
status 1
stderr:
blkdiscard: number 18014398509481984k is not in 0..18446744073709551615 range
status 1
```

## the call

### with no -l the device's size is asked for: ENOTTY on Darwin

```cu
(bd-show (list "blkdiscard" "-o" "1kB" (bd-f "d")))
```
---
```output
stderr:
blkdiscard: BLKGETSIZE64: Inappropriate ioctl for device
status 1
```

### the discard, and the secure one, each with the kMG suffixes

```cu
(do (bd-show (list "blkdiscard" "-o" "1KD" "-l" "1M" (bd-f "d")))
    (bd-show (list "blkdiscard" "-s" "-f" "-l" "2GB" (bd-f "d"))))
```
---
```output
stderr:
blkdiscard: /tmp/x-cu-blkdiscard.d: BLKDISCARD failed: Inappropriate ioctl for device
status 1
stderr:
blkdiscard: /tmp/x-cu-blkdiscard.d: BLKSECDISCARD failed: Inappropriate ioctl for device
status 1
```

### an option after DEVICE is an option; one after -- is a DEVICE

```cu
(do (bd-show (list "blkdiscard" (bd-f "d") "-s" "-l" "1"))
    (bd-show (list "blkdiscard" "-l" "1" "--" "-s")))
```
---
```output
stderr:
blkdiscard: /tmp/x-cu-blkdiscard.d: BLKSECDISCARD failed: Inappropriate ioctl for device
status 1
stderr:
blkdiscard: can't open '-s': No such file or directory
status 1
```

## the clean-up

```cu
(do (map (fn (_ n) (when (file-exists? (bd-f n)) (file-unlink (bd-f n)))) (list "d" "out" "err"))
    (display "gone"))
```
---
    gone
