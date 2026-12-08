# @weight 1

busybox's chattr (e2fsprogs/chattr.c): the words before FILE read by
hand, then each FILE given its version, project ID and flags.  Darwin has
none of the requests, so here each is ENOTTY; the attributes themselves
are compared with busybox's own in the Linux leg.

## the fixture

### a run of an applet, what it writes and its status, whole or its first lines

```cu
(do (def ch-f (fn (_ n) (string-append "/tmp/x-cu-chattr." n)))
    (def ch-run (fn (_ argv)
      (do (sys-dup2 1 9) (sys-dup2 2 8)
          (let ((oo (file-open-write (ch-f "out"))) (ee (file-open-write (ch-f "err"))))
            (do (sys-dup2 oo 1) (sys-dup2 ee 2)
                (def st (cu-run argv ""))
                (sys-dup2 9 1) (sys-dup2 8 2) (file-close oo) (file-close ee)
                (list (file-read-all (ch-f "out")) (file-read-all (ch-f "err")) st))))))
    (def ch-show (fn (_ argv)
      (let ((r (ch-run argv)))
        (do (display (%str-concat (list (first r) "stderr:\n" (first (rest r))
                                        "status " (cu-int->str (first (rest (rest r)))) "\n")))
            ()))))
    ; S up to its first newline
    (def ch-line (fn (_ s)
      (let go ((i 0))
        (if (if (< i (byte-len s)) (not (= (byte-at s i) 10)) #f) (go (+ i 1)) (substring s 0 i)))))
    (def ch-brief (fn (_ argv)
      (let ((r (ch-run argv)))
        (do (display (%str-concat (list "out [" (ch-line (first r)) "]\nerr [" (ch-line (first (rest r))) "]"
                                        "\nstatus " (cu-int->str (first (rest (rest r)))) "\n")))
            ()))))
    (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-chattr.f /tmp/x-cu-chattr.l /tmp/x-cu-chattr.d && : > /tmp/x-cu-chattr.f && ln -s /tmp/x-cu-chattr.f /tmp/x-cu-chattr.l && mkdir /tmp/x-cu-chattr.d && : > /tmp/x-cu-chattr.d/f"))
    (display "made")
    ())
```
---
    made

## the line

### no FILE: the usage

```cu
(ch-show (list "chattr"))
```
---
```output
stderr:
Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...

Change ext2 file attributes

	-R	Recurse
	-v NUM	Set version/generation number
	-p NUM	Set project number
Modifiers:
	-,+,=	Remove/add/set attributes
Attributes:
	A	No atime
	a	Append only
	C	No copy-on-write
	c	Compressed
	D	Synchronous dir updates
	d	Don't backup with dump
	E	Encrypted
	e	File uses extents
	F	Case-insensitive dir
	I	Indexed dir
	i	Immutable
	j	Write data to journal first
	N	File is stored in inode
	P	Hierarchical project ID dir
	S	Synchronous file updates
	s	Zero storage when deleted
	T	Top of dir hierarchy
	t	Don't tail-merge with other files
	u	Allow undelete
	V	Verity
status 1
```

### options and no FILE, a letter that is no attribute, s among them, and -v with no number: the usage

```cu
(do (ch-brief (list "chattr" "-R"))
    (ch-brief (list "chattr" "+Z" "/tmp/x-cu-chattr.f"))
    (ch-brief (list "chattr" "+s" "/tmp/x-cu-chattr.f"))
    (ch-brief (list "chattr" "--" "/tmp/x-cu-chattr.f"))
    (ch-brief (list "chattr" "=a" "-v")))
```
---
```output
out []
err [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
status 1
out []
err [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
status 1
out []
err [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
status 1
out []
err [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
status 1
out []
err [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
status 1
```

### --help: the usage, to standard output

```cu
(ch-brief (list "chattr" "--help"))
```
---
```output
out [Usage: chattr [-R] [-v VERSION] [-p PROJID] [-+=AacDdijsStTu] FILE...]
err []
status 0
```

### = with + or -, a flag both set and unset, nothing to do, and numbers xatou will not read

```cu
(do (ch-show (list "chattr" "=a" "+i" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "+a" "-a" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "-R" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "-v" "x" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "-v" "+1" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "-p" "4294967296" "/tmp/x-cu-chattr.f")))
```
---
```output
stderr:
chattr: = is incompatible with - and +
status 1
stderr:
chattr: can't set and unset a flag
status 1
stderr:
chattr: must use -v, -p, =, - or +
status 1
stderr:
chattr: invalid number 'x'
status 1
stderr:
chattr: invalid number '+1'
status 1
stderr:
chattr: invalid number '4294967296'
status 1
```

## the files

### a FILE that is not there, and one that is: each said, and the status 0

```cu
(do (ch-show (list "chattr" "+a" "/nonexistent"))
    (ch-show (list "chattr" "+a" "/tmp/x-cu-chattr.f"))
    (ch-show (list "chattr" "=a" "/tmp/x-cu-chattr.f")))
```
---
```output
stderr:
chattr: can't stat '/nonexistent': No such file or directory
status 0
stderr:
chattr: getting flags on /tmp/x-cu-chattr.f: Inappropriate ioctl for device
status 0
stderr:
chattr: setting flags on /tmp/x-cu-chattr.f: Inappropriate ioctl for device
status 0
```

### a version and a project ID, the largest number xatou reads, by clustered options

```cu
(ch-show (list "chattr" "-Vfv" "4294967295" "-p" "0" "/tmp/x-cu-chattr.f"))
```
---
```output
stderr:
chattr: setting version on /tmp/x-cu-chattr.f: Inappropriate ioctl for device
chattr: getting project ID on /tmp/x-cu-chattr.f: Inappropriate ioctl for device
chattr: getting flags on /tmp/x-cu-chattr.f: Inappropriate ioctl for device
status 0
```

### a symbolic link is not followed, and -R goes into a directory

```cu
(do (ch-show (list "chattr" "+a" "/tmp/x-cu-chattr.l"))
    (ch-show (list "chattr" "-R" "+a" "/tmp/x-cu-chattr.d/")))
```
---
```output
stderr:
chattr: can't open '/tmp/x-cu-chattr.l': Too many levels of symbolic links
status 0
stderr:
chattr: getting flags on /tmp/x-cu-chattr.d/: Inappropriate ioctl for device
chattr: getting flags on /tmp/x-cu-chattr.d/f: Inappropriate ioctl for device
status 0
```

## the clean-up

```cu
(do (proc-run (list "/bin/sh" "-c" "rm -rf /tmp/x-cu-chattr.f /tmp/x-cu-chattr.l /tmp/x-cu-chattr.d /tmp/x-cu-chattr.out /tmp/x-cu-chattr.err"))
    (display "gone")
    ())
```
---
    gone
