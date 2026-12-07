# @weight 1

busybox's fsfreeze (util-linux/fsfreeze.c): --freeze or --unfreeze, one
of them, and one MOUNTPOINT.  Darwin has no FIFREEZE or FITHAW, so here
each call is ENOTTY; a freeze and a thaw are compared with busybox's own
in the Linux leg.

## the fixture

### a run of an applet, what it writes and its status

```cu
(do (def fz-f (fn (_ n) (string-append "/tmp/x-cu-fz." n)))
    (def fz-show (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (fz-f "out"))) (ee (file-open-write (fz-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                (display (%str-concat (list (file-read-all (fz-f "out")) "stderr:\n"
                                              (file-read-all (fz-f "err")) "status " (cu-int->str st) "\n")))
                ())))))
    (display "made")
    ())
```
---
    made

## the line

### no MOUNTPOINT, two, neither option, or both: the usage

```cu
(do (fz-show (list "fsfreeze" "--freeze"))
    (fz-show (list "fsfreeze" "--freeze" "/" "/tmp"))
    (fz-show (list "fsfreeze" "/tmp"))
    (fz-show (list "fsfreeze" "--freeze" "--unfreeze" "/tmp")))
```
---
```output
stderr:
Usage: fsfreeze --[un]freeze MOUNTPOINT

Flush and halt writes to MOUNTPOINT
status 1
stderr:
Usage: fsfreeze --[un]freeze MOUNTPOINT

Flush and halt writes to MOUNTPOINT
status 1
stderr:
Usage: fsfreeze --[un]freeze MOUNTPOINT

Flush and halt writes to MOUNTPOINT
status 1
stderr:
Usage: fsfreeze --[un]freeze MOUNTPOINT

Flush and halt writes to MOUNTPOINT
status 1
```

## the call

### a MOUNTPOINT that cannot be opened

```cu
(fz-show (list "fsfreeze" "--freeze" "/nonexistent"))
```
---
```output
stderr:
fsfreeze: can't open '/nonexistent': No such file or directory
status 1
```

### Darwin has neither call: ENOTTY, by a prefix, and after MOUNTPOINT

```cu
(do (fz-show (list "fsfreeze" "--fr" "/tmp"))
    (fz-show (list "fsfreeze" "/tmp" "--unfreeze")))
```
---
```output
stderr:
fsfreeze: (opts & 1) ? FIFREEZE : FITHAW: Inappropriate ioctl for device
status 1
stderr:
fsfreeze: (opts & 1) ? FIFREEZE : FITHAW: Inappropriate ioctl for device
status 1
```

## the clean-up

```cu
(do (map (fn (_ n) (when (file-exists? (fz-f n)) (file-unlink (fz-f n)))) (list "out" "err"))
    (display "gone")
    ())
```
---
    gone
