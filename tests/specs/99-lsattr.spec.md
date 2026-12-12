# @weight 1

busybox's lsattr (e2fsprogs/lsattr.c): each FILE's flags, project ID and
version, a directory by its entries.  Darwin has none of the requests, so
here each reading is ENOTTY; the listings themselves, -a and -R over
directories of many entries among them, are compared with busybox's own in
the Linux leg.

## the fixture

### a run of an applet, what it writes and its status; a file, a link, and directories of one entry

```cu
(do (def ls-f (fn (_ n) (string-append "/tmp/x-cu-lsattr." n)))
    (def ls-show (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (ls-f "out"))) (ee (file-open-write (ls-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                (display (%str-concat (list (file-read-all (ls-f "out")) "stderr:\n"
                                              (file-read-all (ls-f "err")) "status " (cu-int->str st) "\n")))
                ())))))
    (proc-run (list "/bin/sh" "-c" "cd /tmp && rm -rf x-cu-lsattr.f x-cu-lsattr.l x-cu-lsattr.d x-cu-lsattr.r && : > x-cu-lsattr.f && ln -s x-cu-lsattr.f x-cu-lsattr.l && mkdir x-cu-lsattr.d && : > x-cu-lsattr.d/f && : > x-cu-lsattr.d/.h && mkdir -p x-cu-lsattr.r/sub && : > x-cu-lsattr.r/sub/g"))
    (display "made")
    ())
```
---
    made

## the line

### an option it has not: getopt's refusal and the usage

```cu
(ls-show (list "lsattr" "-Z" "/tmp/x-cu-lsattr.f"))
```
---
```output
stderr:
lsattr: unrecognized option: Z
Usage: lsattr [-Radlpv] [FILE]...

List ext2 file attributes

	-R	Recurse
	-a	Include names starting with .
	-d	List directory names, not contents
	-l	List long flag names
	-p	List project ID
	-v	List version/generation number
status 1
```

### an option after FILE is an option, and one after -- is a FILE

```cu
(do (ls-show (list "lsattr" "/tmp/x-cu-lsattr.f" "-d"))
    (ls-show (list "lsattr" "--" "-d")))
```
---
```output
stderr:
lsattr: reading /tmp/x-cu-lsattr.f: Inappropriate ioctl for device
status 0
stderr:
lsattr: can't stat '-d': No such file or directory
status 0
```

## the files

### a file, with -p and -v, one not there, and a link not followed: each said, and the status 0

```cu
(do (ls-show (list "lsattr" "/tmp/x-cu-lsattr.f"))
    (ls-show (list "lsattr" "-pv" "/tmp/x-cu-lsattr.f"))
    (ls-show (list "lsattr" "-l" "/nonexistent"))
    (ls-show (list "lsattr" "/tmp/x-cu-lsattr.l")))
```
---
```output
stderr:
lsattr: reading /tmp/x-cu-lsattr.f: Inappropriate ioctl for device
status 0
stderr:
lsattr: reading /tmp/x-cu-lsattr.f: Inappropriate ioctl for device
status 0
stderr:
lsattr: can't stat '/nonexistent': No such file or directory
status 0
stderr:
lsattr: can't open '/tmp/x-cu-lsattr.l': Too many levels of symbolic links
status 0
```

### a directory by its entries, the dotted ones passed over; by its name under -d

```cu
(do (ls-show (list "lsattr" "/tmp/x-cu-lsattr.d"))
    (ls-show (list "lsattr" "-d" "/tmp/x-cu-lsattr.d/")))
```
---
```output
stderr:
lsattr: reading /tmp/x-cu-lsattr.d/f: Inappropriate ioctl for device
status 0
stderr:
lsattr: reading /tmp/x-cu-lsattr.d/: Inappropriate ioctl for device
status 0
```

### -R: a directory below, its name between blank lines

```cu
(do (display "[") (ls-show (list "lsattr" "-R" "/tmp/x-cu-lsattr.r")))
```
---
```output
[
/tmp/x-cu-lsattr.r/sub:

stderr:
lsattr: reading /tmp/x-cu-lsattr.r/sub: Inappropriate ioctl for device
lsattr: reading /tmp/x-cu-lsattr.r/sub/g: Inappropriate ioctl for device
status 0
```

## the clean-up

```cu
(do (proc-run (list "/bin/sh" "-c" "cd /tmp && rm -rf x-cu-lsattr.f x-cu-lsattr.l x-cu-lsattr.d x-cu-lsattr.r x-cu-lsattr.out x-cu-lsattr.err"))
    (display "gone")
    ())
```
---
    gone
