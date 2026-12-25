; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/fsioctl.x -- the file system ioctls of <linux/fs.h>
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The requests fstrim, fsfreeze, chattr, lsattr, blkdiscard and blockdev make, by
; their _IO, _IOR, _IOW and _IOWR encodings in <linux/fs.h>, and the one
; door they go through: the ioctl syscall, as ioctl is variadic.  Darwin
; has none of these; there each answers ENOTTY, the errno a file system
; without the call gives on Linux, rather than a Linux request number
; reaching a Darwin file system.

(module coreutils/fsioctl)

(import coreutils/inetd in-call)

; _IOWR('X', 119, int), _IOWR('X', 120, int), _IOWR('X', 121, struct fstrim_range)
(def cu-fifreeze 0xC0045877)
(def cu-fithaw 0xC0045878)
(def cu-fitrim 0xC0185879)

; _IO(0x12, 119), _IO(0x12, 125), _IOR(0x12, 114, size_t): the last's size
; field is a size_t's, the platform's word
(def cu-blk-discard 0x1277)
(def cu-blk-secdiscard 0x127D)
(def cu-blk-getsize64 (if (= %word-size 8) 0x80081272 0x80041272))

; blockdev's: _IO(0x12, 93) through _IO(0x12, 99) in turn,
; _IO(0x12, 104), _IOR(0x12, 112, size_t), _IOW(0x12, 113, size_t)
(def cu-blk-roset 0x125D)
(def cu-blk-roget 0x125E)
(def cu-blk-rrpart 0x125F)
(def cu-blk-getsize 0x1260)
(def cu-blk-flsbuf 0x1261)
(def cu-blk-raset 0x1262)
(def cu-blk-raget 0x1263)
(def cu-blk-sszget 0x1268)
(def cu-blk-bszget (if (= %word-size 8) 0x80081270 0x80041270))
(def cu-blk-bszset (if (= %word-size 8) 0x40081271 0x40041271))

; _IOR('f', 1, long), _IOW('f', 2, long), _IOR('v', 1, long),
; _IOW('v', 2, long): the size field is a long's, the platform's word
(def cu-fs-getflags (if (= %word-size 8) 0x80086601 0x80046601))
(def cu-fs-setflags (if (= %word-size 8) 0x40086602 0x40046602))
(def cu-fs-getversion (if (= %word-size 8) 0x80087601 0x80047601))
(def cu-fs-setversion (if (= %word-size 8) 0x40087602 0x40047602))
; _IOR('X', 31, struct fsxattr), _IOW('X', 32, struct fsxattr): 28 bytes,
; the project ID at 12
(def cu-fs-getxattr 0x801C581F)
(def cu-fs-setxattr 0x401C5820)

; the attributes chattr and lsattr name, in e2fsprogs/e2fs_lib.c's order:
; each letter, its FS_*_FL bit and the long name lsattr -l prints
(def cu-fs-attrs
  (list (list #\s 0x1 "Secure_Deletion") (list #\u 0x2 "Undelete")
        (list #\S 0x8 "Synchronous_Updates") (list #\D 0x10000 "Synchronous_Directory_Updates")
        (list #\i 0x10 "Immutable") (list #\a 0x20 "Append_Only") (list #\d 0x40 "No_Dump")
        (list #\A 0x80 "No_Atime") (list #\c 0x4 "Compression_Requested")
        (list #\E 0x800 "Encrypted") (list #\j 0x4000 "Journaled_Data")
        (list #\I 0x1000 "Indexed_directory") (list #\t 0x8000 "No_Tailmerging")
        (list #\T 0x20000 "Top_of_Directory_Hierarchies") (list #\e 0x80000 "Extents")
        (list #\C 0x800000 "No_COW") (list #\F 0x40000000 "Casefold")
        (list #\N 0x10000000 "Inline_Data") (list #\P 0x20000000 "Project_Hierarchy")
        (list #\V 0x100000 "Verity")))
(def cu-fs-attr-letter (fn (_ a) (first a)))
(def cu-fs-attr-bit (fn (_ a) (first (rest a))))
(def cu-fs-attr-name (fn (_ a) (first (rest (rest a)))))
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

; REQUEST on FD over ARG, for a request whose answer is its return: the
; count it returns, or -1
(def cu-fs-ioctl-answer
  (fn (_ fd request arg)
    (if os-darwin? -1
      (let ((r (in-call ((syscall-door (lit ioctl)) fd request arg))))
        (if (< r 0) -1 r)))))
