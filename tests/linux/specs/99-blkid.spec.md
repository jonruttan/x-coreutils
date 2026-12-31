# @weight 2

busybox's blkid (util-linux/blkid.c over util-linux/volume_id) against
busybox-extra's, as root: the images of the macOS spec, one of each kind
volume_id knows; volumes made by busybox-extra's own mkfs applets; a RAID
member on a loop device, whose size the probe needs; and the bare `blkid`,
which walks /dev.  A case prints a word for each image, `same` with the
type both sides named, or the two answers when they differ.

## the comparison

### the applet against busybox's

```cu
(do (def bi-f (fn (_ n) (string-append "/tmp/bi-" n)))
    (def bi-sh (fn (_ cmd) (proc-run (list "/bin/sh" "-c" cmd))))
    (def bi-bb "/usr/local/bin/busybox-extra")
    (def bi-x (fn (_ words)
      (do (def pid (sys-fork))
          (when (= pid 0)
            (let ((o (file-open-write "/tmp/bi-xo")) (e (file-open-write "/tmp/bi-xe")))
              (do (sys-dup2 o 1) (sys-dup2 e 2) (sys-exit (cu-run (pair "blkid" words) "")))))
          (def st (sys-wait pid))
          (%str-concat (list (file-read-all "/tmp/bi-xo") "stderr:\n" (file-read-all "/tmp/bi-xe")
                             "status " (cu-int->str st) "\n")))))
    (def bi-b (fn (_ words)
      (do (bi-sh (%str-concat (list bi-bb " blkid " (Str8 join " " (map (fn (_ w) (%str-concat (list "'" w "'"))) words))
                                    " < /dev/null > /tmp/bi-bo 2> /tmp/bi-be; echo $? > /tmp/bi-bs")))
          (%str-concat (list (file-read-all "/tmp/bi-bo") "stderr:\n" (file-read-all "/tmp/bi-be")
                             "status " (file-read-all "/tmp/bi-bs"))))))
    ; the type a line names, or that there is none
    (def bi-type (fn (_ text)
      (let ((parts (Str8 split "TYPE=\"" text)))
        (match
          ((not (null? (rest parts))) (first (Str8 split "\"" (first (rest parts)))))
          ((Str8 starts? "stderr:" text) "no line")
          (#t "no type")))))
    (def bi-case (fn (_ name words)
      (do (def a (bi-x words))
          (def b (bi-b words))
          (display (if (string=? a b) (%str-concat (list name ": same, " (bi-type a) "\n"))
                     (%str-concat (list name ": ours:\n" a "busybox:\n" b)))))))
    (def bi-all (list ()))
    (def bi-show (fn (_ names)
      (do (set-first! bi-all (append (first bi-all) names))
          (map (fn (_ n) (bi-case n (list (bi-f n)))) names)
          ())))
    (display "made"))
```
---
    made

### what an image is written from

```cu
(do (def bi-u (List range 1 17))
    (def bi-le (fn (self n k) (if (= k 0) () (pair (& n 255) (self (>> n 8) (- k 1))))))
    (def bi-be (fn (_ n k) (reverse (bi-le n k))))
    (def bi-text (fn (_ s) (map (fn (_ k) (byte-at s k)) (List range 0 (byte-len s)))))
    ; characters as UTF-16, low byte first and high byte first
    (def bi-wide (fn (_ cs) (List fold (fn (_ acc c) (append acc (bi-le c 2))) () cs)))
    (def bi-wide-be (fn (_ cs) (List fold (fn (_ acc c) (append acc (bi-be c 2))) () cs)))
    ; an image of SIZE bytes, zero but for PIECES, each (OFFSET . BYTES)
    (def bi-image (fn (_ name size pieces)
      (let ((fd (file-open-write (bi-f name))))
        (do (file-truncate fd size)
            (map (fn (_ p)
                   (do (file-seek fd (first p))
                       (let ((bs (if (pair? (rest p)) (rest p) (bi-text (rest p)))))
                         (file-write-run fd (cu-run-bytes bs (length bs))))))
              pieces)
            (file-close fd)
            name))))
    (def bi-at (fn (_ off what) (pair off what)))
    (display "made"))
```
---
    made

## the volumes

### the probes that read a small buffer

```cu
(do (def bi-early (list
      (bi-image "luks" 71680 (list (bi-at 0 (list 0x4C 0x55 0x4B 0x53 0xBA 0xBE)) (bi-at 168 "0c1d2e3f-1111-2222-3333-444455556666")))
      (bi-image "fat12" 71680
        (list (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 4)) (bi-at 14 (bi-le 1 2)) (bi-at 16 (list 2)) (bi-at 17 (bi-le 16 2))
              (bi-at 19 (bi-le 140 2)) (bi-at 22 (bi-le 1 2)) (bi-at 39 (list 0x78 0x56 0x34 0x12)) (bi-at 43 "BOOT LABEL ") (bi-at 54 "FAT12   ")
              ; a long name, a deleted label, a label with a cluster, then the label
              (bi-at 1536 "Along name ") (bi-at 1547 (list 0x0F))
              (bi-at 1568 (list 0xE5)) (bi-at 1569 "ELETED    ") (bi-at 1579 (list 8))
              (bi-at 1600 "CLUSTERED  ") (bi-at 1611 (list 8)) (bi-at 1626 (list 5))
              (bi-at 1632 "ROOT LABEL ") (bi-at 1643 (list 8))))
      ; no name anywhere, and no kind named in the boot sector
      (bi-image "fatguess" 71680
        (list (bi-at 0 (list 0xEB 0x3C 0x90)) (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 4)) (bi-at 14 (bi-le 1 2)) (bi-at 16 (list 2))
              (bi-at 17 (bi-le 16 2)) (bi-at 19 (bi-le 140 2)) (bi-at 21 (list 0xF8)) (bi-at 22 (bi-le 1 2)) (bi-at 26 (bi-le 2 2))
              (bi-at 39 (list 1 0 0 0xAB)) (bi-at 43 "NO NAME    ")))
      ; the label is in the root directory's second cluster
      (bi-image "fat32" 1048576
        (append
          (list (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 1)) (bi-at 14 (bi-le 32 2)) (bi-at 16 (list 2)) (bi-at 32 (bi-le 70000 4))
                (bi-at 36 (bi-le 550 4)) (bi-at 44 (bi-le 2 4)) (bi-at 67 (list 0xEF 0xBE 0xAD 0xDE)) (bi-at 71 "NO NAME    ") (bi-at 82 "FAT32   ")
                (bi-at 16392 (bi-le 3 4)) (bi-at 580096 "BIGFAT     ") (bi-at 580107 (list 8)))
          (map (fn (_ k) (bi-at (+ 579584 (* k 32)) "AFILE   TXT ")) (List range 0 16))))
      (bi-image "exfat" 71680
        (list (bi-at 3 "EXFAT   ") (bi-at 0x58 (bi-le 8 4)) (bi-at 0x60 (bi-le 2 4)) (bi-at 0x64 (list 0x78 0x56 0x34 0x12)) (bi-at 0x6C (list 9))
              (bi-at 4096 (list 0x83 5)) (bi-at 4098 (bi-wide (bi-text "Stick"))) (bi-at 4128 (list 0x81)) (bi-at 4160 (list 0xA0)) (bi-at 4166 bi-u)))
      (bi-image "exfat-serial" 71680
        (list (bi-at 3 "EXFAT   ") (bi-at 0x58 (bi-le 8 4)) (bi-at 0x60 (bi-le 2 4)) (bi-at 0x64 (list 0x78 0x56 0x34 0x12)) (bi-at 0x6C (list 9))))
      (bi-image "littlefs" 71680 (list (bi-at 40 "littlefs")))
      (bi-image "squashfs" 71680 (list (bi-at 0 "hsqs")))
      (bi-image "erofs" 71680 (list (bi-at 1024 (list 0xE2 0xE1 0xF5 0xE0)) (bi-at 1072 bi-u) (bi-at 1088 "ero")))
      (bi-image "xfs" 71680 (list (bi-at 0 "XFSB") (bi-at 32 bi-u) (bi-at 108 "x files \t")))
      (bi-image "bcache" 71680
        (list (bi-at 4120 (list 0xC6 0x85 0x73 0xF6 0x4E 0x1A 0x45 0xCA 0x82 0x65 0xF5 0x7F 0x48 0xBA 0x6D 0x81)) (bi-at 4136 bi-u) (bi-at 4168 "cached")))))
    (bi-show bi-early))
```
---
```output
luks: same, crypto_LUKS
fat12: same, vfat
fatguess: same, vfat
fat32: same, vfat
exfat: same, exfat
exfat-serial: same, exfat
littlefs: same, littlefs
squashfs: same, squashfs
erofs: same, erofs
xfs: same, xfs
bcache: same, bcache
```

### the probes of the filled buffer

```cu
(do (def bi-filled (list
      (bi-image "swap" 71680 (list (bi-at 4086 "SWAPSPACE2") (bi-at 1036 bi-u) (bi-at 1052 "my swap  ")))
      (bi-image "swap-old" 71680 (list (bi-at 16374 "SWAP-SPACE") (bi-at 1036 bi-u)))
      (bi-image "ext2" 71680 (list (bi-at 1080 (list 0x53 0xEF)) (bi-at 1128 bi-u) (bi-at 1144 "sixteen letters!and more")))
      (bi-image "ext3" 71680 (list (bi-at 1080 (list 0x53 0xEF)) (bi-at 1116 (list 4))))
      (bi-image "ext4" 71680 (list (bi-at 1080 (list 0x53 0xEF)) (bi-at 1116 (list 4)) (bi-at 1120 (list 0x40)) (bi-at 1128 bi-u)))
      (bi-image "btrfs" 67112960 (list (bi-at 0x10040 "_BHRfS_M") (bi-at 0x10020 (list 9)) (bi-at 0x4000040 "_BHRfS_M") (bi-at 0x4000020 bi-u) (bi-at 0x400012B "pool")))
      (bi-image "reiser" 71680 (list (bi-at 0x10034 "ReIsEr2Fs") (bi-at 0x10054 bi-u) (bi-at 0x10064 "three six")))
      (bi-image "reiser4" 71680 (list (bi-at 0x10000 "ReIsEr4") (bi-at 0x10014 bi-u) (bi-at 0x10024 "four")))
      (bi-image "reiser-old" 71680 (list (bi-at 0x2034 "ReIsErFs") (bi-at 0x2064 "unread")))
      (bi-image "jfs" 71680 (list (bi-at 0x8000 "JFS1") (bi-at 0x8088 bi-u) (bi-at 0x8098 "jay")))
      (bi-image "udf" 540672
        (list (bi-at 0x8001 "BEA01") (bi-at 0x8801 "NSR02") (bi-at 0x9001 "TEA01") (bi-at 0x80000 (list 2)) (bi-at 0x80010 (bi-le 0x8000 4)) (bi-at 0x80014 (bi-le 257 4))
              (bi-at 0x80800 (list 5)) (bi-at 0x8080C (bi-le 257 4)) (bi-at 0x81000 (list 1)) (bi-at 0x8100C (bi-le 258 4)) (bi-at 0x81018 (list 8)) (bi-at 0x81019 "Disc One")))
      (bi-image "udf16" 540672
        (list (bi-at 0x8001 "BEA01") (bi-at 0x8801 "NSR03") (bi-at 0x80000 (list 2)) (bi-at 0x80010 (bi-le 0x8000 4)) (bi-at 0x80014 (bi-le 257 4))
              (bi-at 0x80800 (list 1)) (bi-at 0x8080C (bi-le 257 4)) (bi-at 0x80818 (list 16)) (bi-at 0x80819 (bi-wide-be (list 0x43 0xE9 0x20AC)))))
      (bi-image "iso" 71680 (list (bi-at 0x8000 (list 1)) (bi-at 0x8001 "CD001") (bi-at 0x8028 "MY DISC                         ") (bi-at 0x8800 (list 255)) (bi-at 0x8801 "CD001")))
      (bi-image "joliet" 71680
        (list (bi-at 0x8000 (list 1)) (bi-at 0x8001 "CD001") (bi-at 0x8028 "CAFE                            ") (bi-at 0x8800 (list 2)) (bi-at 0x8801 "CD001")
              (bi-at 0x8828 (bi-wide-be (append (list 0x43 0x61 0x66 0xE9) (List map (fn (_ k) 32) (List range 0 12))))) (bi-at 0x8858 "%/E")))
      (bi-image "joliet-long" 71680
        (list (bi-at 0x8000 (list 1)) (bi-at 0x8001 "CD001") (bi-at 0x8028 "SIXTEEN LETTERS! AND THEN SOME  ") (bi-at 0x8800 (list 2)) (bi-at 0x8801 "CD001")
              (bi-at 0x8828 (bi-wide-be (bi-text "SIXTEEN LETTERS!"))) (bi-at 0x8858 "%/@")))
      (bi-image "sierra" 71680 (list (bi-at 0x8009 "CDROM")))
      (bi-image "hfs" 71680 (list (bi-at 0x400 "BD") (bi-at 0x424 (list 5)) (bi-at 0x425 "MacHD and more") (bi-at 0x474 (List range 1 9))))
      (bi-image "hfs-wrapper" 71680 (list (bi-at 0x400 "BD") (bi-at 0x414 (bi-be 4096 4)) (bi-at 0x47C "H+") (bi-at 0x47E (bi-be 1 2)) (bi-at 0x1400 "H+")))
      (bi-image "hfsplus" 71680
        (list (bi-at 0x400 "H+") (bi-at 0x428 (bi-be 4096 4)) (bi-at 0x468 (List range 1 9)) (bi-at 0x520 (append (bi-be 4 4) (append (bi-be 1 4) (append (bi-be 7 4) (bi-be 3 4)))))
              (bi-at 0x4014 (bi-be 1 4)) (bi-at 0x4018 (bi-be 1 4)) (bi-at 0x4020 (bi-be 4096 2))
              (bi-at 0x7008 (list 255)) (bi-at 0x700A (bi-be 1 2)) (bi-at 0x7010 (bi-be 1 4)) (bi-at 0x7014 (bi-be 5 2)) (bi-at 0x7016 (bi-wide-be (list 0x4D 0x61 0x63 0x20 0x2713)))))
      (bi-image "f2fs" 71680 (list (bi-at 0x400 (list 0x10 0x20 0xF5 0xF2 1 0 10 0)) (bi-at 0x46C bi-u) (bi-at 0x47C (bi-wide (bi-text "a flash label that runs past thirty-two characters")))))
      (bi-image "f2fs-1.0" 71680 (list (bi-at 0x400 (list 0x10 0x20 0xF5 0xF2 1 0 0 0)) (bi-at 0x46C bi-u)))
      (bi-image "nilfs2" 71680 (list (bi-at 0x400 (list 2)) (bi-at 0x406 "44") (bi-at 0x498 bi-u) (bi-at 0x4A8 "snap")))
      (bi-image "nilfs1" 71680 (list (bi-at 0x400 (list 1)) (bi-at 0x406 "44") (bi-at 0x4A8 "typeless")))
      (bi-image "nilfs-bare" 71680 (list (bi-at 0x400 (list 1)) (bi-at 0x406 "44")))
      (bi-image "ntfs" 71680
        (list (bi-at 3 "NTFS    ") (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 8)) (bi-at 48 (bi-le 4 8)) (bi-at 64 (list 0xF6)) (bi-at 72 (List range 1 9))
              (bi-at 0x4C00 "FILE") (bi-at 0x4C14 (bi-le 56 2)) (bi-at 0x4C38 (append (bi-le 0x30 4) (bi-le 32 4)))
              (bi-at 0x4C58 (append (bi-le 0x60 4) (bi-le 40 4))) (bi-at 0x4C68 (append (bi-le 14 4) (bi-le 24 2))) (bi-at 0x4C70 (bi-wide (bi-text "Windows")))
              (bi-at 0x4C80 (bi-le 0xFFFF 2)) (bi-at 0x4C82 (bi-le 0xFFFF 2)) (bi-at 0x4C84 (bi-le 8 4))))
      (bi-image "cramfs" 71680 (list (bi-at 0 (list 0x45 0x3D 0xCD 0x28)) (bi-at 48 "Compressed")))
      (bi-image "romfs" 71680 (list (bi-at 0 "-rom1fs-") (bi-at 16 "rom 4f3a")))
      (bi-image "sysv" 71680 (list (bi-at 1016 (list 0x20 0x7E 0x18 0xFD)) (bi-at 952 "fsnamepack")))
      (bi-image "xenix" 71680 (list (bi-at 2064 (list 0x00 0x2B 0x55 0x44)) (bi-at 1680 "xen")))
      (bi-image "minix" 71680 (list (bi-at 0x410 (list 0x8F 0x13))))
      (bi-image "minix3" 71680 (list (bi-at 0x418 (list 0x5A 0x4D))))
      (bi-image "ocfs2" 71680 (list (bi-at 0x2000 "OCFSV2") (bi-at 0x2110 "cluster") (bi-at 0x2150 bi-u)))
      (bi-image "ubifs" 71680 (list (bi-at 0 (list 0x31 0x18 0x10 0x06)) (bi-at 108 bi-u)))))
    (bi-show bi-filled))
```
---
```output
swap: same, swap
swap-old: same, swap
ext2: same, ext2
ext3: same, ext3
ext4: same, ext4
btrfs: same, btrfs
reiser: same, reiserfs
reiser4: same, reiserfs
reiser-old: same, reiserfs
jfs: same, jfs
udf: same, udf
udf16: same, udf
iso: same, iso9660
joliet: same, iso9660
joliet-long: same, iso9660
sierra: same, iso9660
hfs: same, hfs
hfs-wrapper: same, no line
hfsplus: same, hfsplus
f2fs: same, f2fs
f2fs-1.0: same, f2fs
nilfs2: same, nilfs2
nilfs1: same, no type
nilfs-bare: same, no line
ntfs: same, ntfs
cramfs: same, cramfs
romfs: same, romfs
sysv: same, sysv
xenix: same, xenix
minix: same, minix
minix3: same, minix
ocfs2: same, ocfs2
ubifs: same, ubifs
```

### a read cut short

```cu
(do (def bi-short (list
      (bi-image "xfs-512" 512 (list (bi-at 0 "XFSB") (bi-at 108 "small")))
      (bi-image "xfs-592" 592 (list (bi-at 0 "XFSB") (bi-at 108 "small")))
      (bi-image "xfs-1152" 1152 (list (bi-at 0 "XFSB") (bi-at 108 "small")))
      (bi-image "ext-69631" 69631 (list (bi-at 1080 (list 0x53 0xEF)) (bi-at 1144 "short")))
      (bi-image "ext-69632" 69632 (list (bi-at 1080 (list 0x53 0xEF)) (bi-at 1144 "enough")))
      (bi-image "ext-zero" 69632 ())
      ; the copy at 64 MiB is past the end: no btrfs, and the search goes on
      (bi-image "btrfs-short" 71680 (list (bi-at 0x10040 "_BHRfS_M") (bi-at 0x8000 "JFS1")))
      ; a root directory past the end, under 64 KiB and over it
      (bi-image "fat-near" 1024
        (list (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 4)) (bi-at 14 (bi-le 1 2)) (bi-at 16 (list 2)) (bi-at 17 (bi-le 16 2)) (bi-at 19 (bi-le 140 2)) (bi-at 22 (bi-le 1 2)) (bi-at 54 "FAT12   ")))
      (bi-image "fat-far" 1024
        (list (bi-at 11 (bi-le 512 2)) (bi-at 13 (list 4)) (bi-at 14 (bi-le 200 2)) (bi-at 16 (list 2)) (bi-at 17 (bi-le 16 2)) (bi-at 19 (bi-le 640 2)) (bi-at 22 (bi-le 1 2)) (bi-at 39 (list 1 2 3 4)) (bi-at 54 "FAT12   ")))
      (bi-image "fat-sector" 71680 (list (bi-at 11 (bi-le 100 2)) (bi-at 13 (list 4)) (bi-at 54 "FAT12   ")))))
    (bi-show bi-short))
```
---
```output
xfs-512: same, no line
xfs-592: same, no line
xfs-1152: same, xfs
ext-69631: same, no line
ext-69632: same, ext2
ext-zero: same, no line
btrfs-short: same, jfs
fat-near: same, no line
fat-far: same, vfat
fat-sector: same, no line
```

### volumes busybox makes

```cu
(do (def bi-made (list "mk-ext2" "mk-vfat" "mk-minix" "mk-swap"))
    (bi-sh (%str-concat (list "cd /tmp; { for n in ext2 vfat minix swap; do dd if=/dev/zero of=bi-mk-$n bs=1k count=40960; done; "
                              bi-bb " mkfs.ext2 -F -L 'second ext' bi-mk-ext2; " bi-bb " mkfs.vfat -n VFATVOL bi-mk-vfat; "
                              bi-bb " mkfs.minix bi-mk-minix; " bi-bb " mkswap -L swapvol bi-mk-swap; } > bi-log 2>&1")))
    (bi-show bi-made))
```
---
```output
mk-ext2: same, ext2
mk-vfat: same, vfat
mk-minix: same, minix
mk-swap: same, swap
```

## the devices

### a RAID member, by its device's size: one node, then /dev walked with it there, and a floppy's node passed over

```cu
(do (def bi-detach (%str-concat (list "for d in $(" bi-bb " losetup -a 2>/dev/null | grep /tmp/bi-raid | cut -d: -f1); do " bi-bb " losetup -d $d; done; rm -rf /dev/bi-dir")))
    ; 8193 KiB: the superblock is 64 KiB under the last whole 64 KiB
    (set-first! bi-all (pair (bi-image "raid" 8389632
      (list (bi-at 8323072 (append (list 0xFC 0x4E 0x2B 0xA9) ())) (bi-at 8323092 (list 1 2 3 4)) (bi-at 8323124 (List range 5 17)))) (first bi-all)))
    (def bi-up (bi-sh (%str-concat (list "(" bi-detach "; dev=$(" bi-bb " losetup -f) && { [ -b $dev ] || mknod $dev b 7 ${dev#/dev/loop}; } && " bi-bb " losetup $dev /tmp/bi-raid && "
                                         "mkdir /dev/bi-dir && mknod /dev/bi-dir/raid b 7 ${dev#/dev/loop} && mknod /dev/bi-dir/fd0 b 2 0 && "
                                         "ln -s raid /dev/bi-dir/link) > /tmp/bi-log 2>&1"))))
    (if (not (= bi-up 0)) (display (file-read-all "/tmp/bi-log"))
      (do (bi-case "a plain file" (list (bi-f "raid")))
          (bi-case "the device" (list "/dev/bi-dir/raid"))
          (bi-case "a link to it" (list "/dev/bi-dir/link"))
          (def a (bi-x ()))
          (def b (bi-b ()))
          (display (if (string=? a b) "all of /dev: same\n" (%str-concat (list "ours:\n" a "busybox:\n" b))))
          (display (first (List filter (fn (_ l) (Str8 starts? "/dev/bi-dir/" l)) (Str8 split "\n" a)))))))
```
---
```output
a plain file: same, no line
the device: same, linux_raid_member
a link to it: same, linux_raid_member
all of /dev: same
/dev/bi-dir/raid: UUID="01020304-0506-0708-090a-0b0c0d0e0f10" TYPE="linux_raid_member"
```

## the clean-up

### nothing is left behind

```cu
(do (bi-sh bi-detach)
    (map (fn (_ n) (when (file-exists? (bi-f n)) (file-unlink (bi-f n)))) (append (first bi-all) (list "xo" "xe" "bo" "be" "bs" "log")))
    (display "gone"))
```
---
    gone
