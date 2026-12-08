; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/fsioctl.x -- the file system ioctls of <linux/fs.h>
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The requests fstrim, fsfreeze and chattr make, by their _IOR, _IOW and
; _IOWR encodings in <linux/fs.h>, and the one door they go through: the ioctl syscall, as
; ioctl is variadic.  Darwin has none of these; there each answers ENOTTY,
; the errno a file system without the call gives on Linux, rather than a
; Linux request number reaching a Darwin file system.

(module coreutils/fsioctl)

(import coreutils/inetd in-call)

; _IOWR('X', 119, int), _IOWR('X', 120, int), _IOWR('X', 121, struct fstrim_range)
(def cu-fifreeze 0xC0045877)
(def cu-fithaw 0xC0045878)
(def cu-fitrim 0xC0185879)

; _IOR('f', 1, long), _IOW('f', 2, long), _IOW('v', 2, long): the size
; field is a long's, the platform's word
(def cu-fs-getflags (if (= %word-size 8) 0x80086601 0x80046601))
(def cu-fs-setflags (if (= %word-size 8) 0x40086602 0x40046602))
(def cu-fs-setversion (if (= %word-size 8) 0x40087602 0x40047602))
; _IOR('X', 31, struct fsxattr), _IOW('X', 32, struct fsxattr): 28 bytes,
; the project ID at 12
(def cu-fs-getxattr 0x801C581F)
(def cu-fs-setxattr 0x401C5820)

; the attributes chattr and lsattr name, in e2fsprogs/e2fs_lib.c's order:
; each letter and its FS_*_FL bit
(def cu-fs-attrs
  (list (pair #\s 0x1) (pair #\u 0x2) (pair #\S 0x8) (pair #\D 0x10000) (pair #\i 0x10)
        (pair #\a 0x20) (pair #\d 0x40) (pair #\A 0x80) (pair #\c 0x4) (pair #\E 0x800)
        (pair #\j 0x4000) (pair #\I 0x1000) (pair #\t 0x8000) (pair #\T 0x20000)
        (pair #\e 0x80000) (pair #\C 0x800000) (pair #\F 0x40000000)
        (pair #\N 0x10000000) (pair #\P 0x20000000) (pair #\V 0x100000)))
(def cu-fs-dirsync 0x10000)

; ENOTTY, 25 on Darwin and Linux alike (x/type/err.x)
(def %fi-enotty 25)

; REQUEST on FD over ARG (a buffer, or nil for none): 0, or the errno it
; failed with
(def cu-fs-ioctl
  (fn (_ fd request arg)
    (if os-darwin? %fi-enotty
      (let ((r (in-call ((syscall-door (lit ioctl)) fd request arg))))
        (if (< r 0) (Err errno-of r) 0)))))
