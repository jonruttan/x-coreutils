# @weight 1

busybox's findfs (util-linux/findfs.c): LABEL=label or UUID=uuid.  What it
finds depends on the devices the host has, so the search is in the Linux
leg; here are the words that start none.

## the fixture

### a run of an applet: what it writes and its status

```cu
(do (def ff-f (fn (_ n) (string-append "/tmp/x-cu-findfs." n)))
    (def ff-run (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (ff-f "out"))) (ee (file-open-write (ff-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                (display (%str-concat (list (file-read-all (ff-f "out")) "stderr:\n" (file-read-all (ff-f "err"))
                                            "status " (cu-int->str st) "\n")))
                ())))))
    (display "made"))
```
---
    made

## the word

### a name under /dev/ is printed, there or not, and the words after it are not read

```cu
(do (ff-run (list "findfs" "/dev/no-such-disk"))
    (ff-run (list "findfs" "/dev/" "LABEL=x")))
```
---
```output
/dev/no-such-disk
stderr:
status 0
/dev/
stderr:
status 0
```

### no word: the usage

```cu
(ff-run (list "findfs"))
```
---
```output
stderr:
Usage: findfs LABEL=label or UUID=uuid

Find a filesystem device based on a label or UUID
status 1
```

### a word of any other kind is the usage too: /dev alone, the names in lower case, no =, a dash

```cu
(do (map (fn (_ w)
       (do (def st (do (sys-dup2 2 8)
                       (let ((ee (file-open-write (ff-f "err"))))
                         (do (sys-dup2 ee 2) (def s (cu-run (list "findfs" w) "")) (sys-dup2 8 2) (file-close ee) s))))
           (display (%str-concat (list "'" w "' " (first (Str8 split "\n" (file-read-all (ff-f "err")))) " | " (cu-int->str st) "\n")))))
  (list "/dev" "label=x" "uuid=x" "LABEL" "UUID" "TYPE=ext2" "-x" ""))
    ())
```
---
```output
'/dev' Usage: findfs LABEL=label or UUID=uuid | 1
'label=x' Usage: findfs LABEL=label or UUID=uuid | 1
'uuid=x' Usage: findfs LABEL=label or UUID=uuid | 1
'LABEL' Usage: findfs LABEL=label or UUID=uuid | 1
'UUID' Usage: findfs LABEL=label or UUID=uuid | 1
'TYPE=ext2' Usage: findfs LABEL=label or UUID=uuid | 1
'-x' Usage: findfs LABEL=label or UUID=uuid | 1
'' Usage: findfs LABEL=label or UUID=uuid | 1
```

## the clean-up

### nothing is left behind

```cu
(do (map (fn (_ n) (when (file-exists? (ff-f n)) (file-unlink (ff-f n)))) (list "out" "err"))
    (display "gone"))
```
---
    gone
