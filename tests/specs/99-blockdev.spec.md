# @weight 1

busybox's blockdev (util-linux/blockdev.c): OPTION BLOCKDEV, read by
hand -- one --name, the number --setbsz and --setra take, one device
opened O_RDONLY.  Darwin has none of the block requests, so here each is
ENOTTY; what the kernel answers is compared with busybox's own in the
Linux leg.

## the fixture

### a run of an applet: what it writes and its status, or its first line of stderr and its status

```cu
(do (def bk-f (fn (_ n) (string-append "/tmp/x-cu-blockdev." n)))
    (def bk-run (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (bk-f "out"))) (ee (file-open-write (bk-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                st)))))
    (def bk-show (fn (_ argv)
      (do (def st (bk-run argv))
          (display (%str-concat (list (file-read-all (bk-f "out")) "stderr:\n"
                                        (file-read-all (bk-f "err")) "status " (cu-int->str st) "\n")))
          ())))
    (def bk-brief (fn (_ argv)
      (do (def st (bk-run argv))
          (display (%str-concat (list (first (Str8 split "\n" (file-read-all (bk-f "err"))))
                                        " | status " (cu-int->str st) "\n")))
          ())))
    (file-write-all (bk-f "d") "0123456789")
    (display "made"))
```
---
    made

## the line

### fewer than two words: the usage

```cu
(do (bk-show (list "blockdev"))
    (bk-brief (list "blockdev" "--getro")))
```
---
```output
stderr:
Usage: blockdev OPTION BLOCKDEV

	--setro		Set ro
	--setrw		Set rw
	--getro		Get ro
	--getss		Get sector size
	--getbsz	Get block size
	--setbsz BYTES	Set block size
	--getsz		Get device size in 512-byte sectors
	--getsize64	Get device size in bytes
	--getra		Get readahead in 512-byte sectors
	--setra SECTORS	Set readahead
	--flushbufs	Flush buffers
	--rereadpt	Reread partition table
status 1
Usage: blockdev OPTION BLOCKDEV | status 1
```

### a name bdcmd_names has not, one dash, none, a name's prefix: the usage

```cu
(do (bk-brief (list "blockdev" "--nope" (bk-f "d")))
    (bk-brief (list "blockdev" "-getro" (bk-f "d")))
    (bk-brief (list "blockdev" "getro" (bk-f "d")))
    (bk-brief (list "blockdev" "--getr" (bk-f "d")))
    (bk-brief (list "blockdev" (bk-f "d") "--getro")))
```
---
```output
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
```

### no device, or two: the usage

```cu
(do (bk-brief (list "blockdev" "--getro" (bk-f "d") (bk-f "d")))
    (bk-brief (list "blockdev" "--setbsz" "512"))
    (bk-brief (list "blockdev" "--setra" "8" (bk-f "d") (bk-f "d"))))
```
---
```output
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
Usage: blockdev OPTION BLOCKDEV | status 1
```

## the number

### --setbsz and --setra read theirs as xatoi_positive does, before the device is counted or opened

```cu
(do (bk-show (list "blockdev" "--setbsz" "x" "/nonexistent"))
    (bk-show (list "blockdev" "--setbsz" (bk-f "d")))
    (bk-show (list "blockdev" "--setra" "-1" (bk-f "d")))
    (bk-show (list "blockdev" "--setra" "1k" (bk-f "d")))
    (bk-show (list "blockdev" "--setra" "2147483648" (bk-f "d")))
    (bk-show (list "blockdev" "--setbsz" "4294967296" (bk-f "d"))))
```
---
```output
stderr:
blockdev: invalid number 'x'
status 1
stderr:
blockdev: invalid number '/tmp/x-cu-blockdev.d'
status 1
stderr:
blockdev: invalid number '-1'
status 1
stderr:
blockdev: invalid number '1k'
status 1
stderr:
blockdev: number 2147483648 is not in 0..2147483647 range
status 1
stderr:
blockdev: invalid number '4294967296'
status 1
```

## the call

### a device that cannot be opened

```cu
(bk-show (list "blockdev" "--getsz" "/nonexistent"))
```
---
```output
stderr:
blockdev: can't open '/nonexistent': No such file or directory
status 1
```

### Darwin has none of the requests: ENOTTY under the device's name

```cu
(do (bk-show (list "blockdev" "--getsize64" (bk-f "d")))
    (bk-show (list "blockdev" "--setro" (bk-f "d")))
    (bk-show (list "blockdev" "--setra" "2147483647" (bk-f "d")))
    (bk-show (list "blockdev" "--flushbufs" (bk-f "d"))))
```
---
```output
stderr:
blockdev: /tmp/x-cu-blockdev.d: Inappropriate ioctl for device
status 1
stderr:
blockdev: /tmp/x-cu-blockdev.d: Inappropriate ioctl for device
status 1
stderr:
blockdev: /tmp/x-cu-blockdev.d: Inappropriate ioctl for device
status 1
stderr:
blockdev: /tmp/x-cu-blockdev.d: Inappropriate ioctl for device
status 1
```

## the clean-up

### nothing is left behind

```cu
(do (map (fn (_ n) (when (file-exists? (bk-f n)) (file-unlink (bk-f n)))) (list "d" "out" "err"))
    (display "gone"))
```
---
    gone
