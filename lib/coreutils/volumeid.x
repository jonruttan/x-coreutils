; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/volumeid.x -- what a volume holds: its type, label and UUID
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/volume_id: one probe a filesystem, tried in volume_id_probe_all's
; order until one knows the volume.  A probe answers (TYPE LABEL UUID), TYPE nil
; where busybox names none, or nil for a volume that is not its own.
;
; A read that comes up short under 64 KiB ends the whole probing with nothing
; found, whatever a probe had already made of the volume, as id->error does; so
; a volume shorter than the 68 KiB busybox fills its buffer with is only ever
; one of the types tried before that.  Further out a short read fails its probe
; alone.
;
; Where busybox's C would divide by zero or write past the label's 64 bytes on
; a damaged volume, the probe stops short: no FAT with no sectors to a cluster,
; no HFS+ label with a block size of 0, and a romfs name cut at 64.

(module coreutils/volumeid)

(import coreutils/fs3 cu-dev-major)
(import coreutils/fsioctl cu-blk-getsize64 cu-fs-ioctl)
(import coreutils/hash cu-md5-bytes)
(import coreutils/inet inet-zeros)
(import coreutils/prims append byte-at byte-len cu-err-label cu-ptr-ref cu-stat-get cu-str->ptr
  cu-sweep-lines cu-sweep-tick! file-close file-lstat-full file-seek file-write length libc-strerror
  ps-div reverse str-make-raw string=? substring)
(import coreutils/readdir cu-concat-path cu-lstat-type cu-readdir)
(import coreutils/xatonum cu-ull-value)

; volume_id_internal.h: the superblock buffer and the most a seek reads
(def %vd-sb-size 0x11000)
(def %vd-seek-size 0x10000)
(def %vd-label-size 64)
(def %vd-two32 (* 0x10000 0x10000))
(def %vd-two64 (* %vd-two32 %vd-two32))

; N as a uint32_t and as a uint64_t hold it, for N no further under 0 than one
; wrap
(def %vd-u32 (fn (_ n) (% (+ n %vd-two32) %vd-two32)))
(def %vd-u64 (fn (_ n) (% n %vd-two64)))

; --- a volume and its bytes ---------------------------------------------------
;
; A volume is (FD BUFFER COUNT), BUFFER the first COUNT bytes, up to the
; superblock buffer's size.  What a probe reads is a region, (BUFFER BASE LIMIT);
; a byte past LIMIT is 0.

(def %vd-none (fn (_) (Err raise (lit volume-none) "" ())))

; SIZE bytes of FD into a buffer of their own: (BUFFER . COUNT)
(def %vd-read
  (fn (_ fd size)
    (def buf (str-make-raw size))
    (def n (File read fd buf size))
    (pair buf (if (if (number? n) (> n 0) #f) n 0))))

(def %vd-open
  (fn (_ fd)
    (def head (if (= (file-seek fd 0) 0) (%vd-read fd %vd-sb-size) (pair "" 0)))
    (list fd (first head) (rest head))))

; volume_id_get_buffer: LEN bytes at OFF, nil where they cannot be had
(def %vd-at
  (fn (_ v off len)
    (def count (first (rest (rest v))))
    (match
      ((<= (+ off len) %vd-sb-size)
        (if (< count (+ off len)) (%vd-none) (list (first (rest v)) off count)))
      ((> len %vd-seek-size) ())
      ((> off 0x7FFFFFFFFFFFFFFF) ())
      (#t
        (let ((got (if (= (file-seek (first v) off) off) (%vd-read (first v) len) (pair "" 0))))
          (match
            ((= (rest got) len) (list (first got) 0 len))
            ((< off 0x10000) (%vd-none))
            (#t ())))))))

(def %vd-byte
  (fn (_ r i)
    (def at (+ (first (rest r)) i))
    (if (< at (first (rest (rest r)))) (& (byte-at (first r) at) 255) 0)))

; the N-byte unsigned number at I, low byte first, and high byte first
(def %vd-le
  (fn (self r i n)
    (if (= n 0) 0 (+ (%vd-byte r i) (* 256 (self r (+ i 1) (- n 1)))))))
(def %vd-be
  (fn (_ r i n)
    (let go ((k 0) (acc 0))
      (if (= k n) acc (go (+ k 1) (+ (* acc 256) (%vd-byte r (+ i k))))))))

; the N bytes at I, as a list
(def %vd-bytes
  (fn (_ r i n)
    (let go ((k (- n 1)) (acc ()))
      (if (< k 0) acc (go (- k 1) (pair (%vd-byte r (+ i k)) acc))))))

; whether MARK, a string or a list of bytes, is what stands at I
(def %vd-mark?
  (fn (_ r i mark)
    (if (pair? mark)
      (let go ((k i) (bs mark))
        (match
          ((null? bs) #t)
          ((= (%vd-byte r k) (first bs)) (go (+ k 1) (rest bs)))
          (#t #f)))
      (let go ((k 0))
        (match
          ((= k (byte-len mark)) #t)
          ((= (%vd-byte r (+ i k)) (byte-at mark k)) (go (+ k 1)))
          (#t #f))))))

(def %vd-any-mark?
  (fn (self r i marks)
    (match
      ((null? marks) #f)
      ((%vd-mark? r i (first marks)) #t)
      (#t (self r i (rest marks))))))

; --- labels and UUIDs ---------------------------------------------------------

(def %vd-space? (fn (_ c) (if (= c 32) #t (if (>= c 9) (<= c 13) #f))))

; volume_id_set_label_string: BYTES up to a NUL or their COUNTth, less the
; whitespace they end in
(def %vd-label-of
  (fn (_ bytes count)
    (def got
      (let go ((bs bytes) (n count) (acc ()))
        (if (if (null? bs) #t (if (= n 0) #t (= (first bs) 0))) acc
          (go (rest bs) (- n 1) (pair (first bs) acc)))))
    (let go ((acc got))
      (match
        ((null? acc) "")
        ((%vd-space? (first acc)) (go (rest acc)))
        (#t (bytes->str (reverse acc)))))))

(def %vd-label
  (fn (_ r i count) (%vd-label-of (%vd-bytes r i count) count)))

; volume_id_set_unicode16: the UTF-16 at I, COUNT bytes of it, read by WORD
; (%vd-le or %vd-be), as the UTF-8 bytes that fit a buffer of SIZE with its NUL.
; A surrogate is written as a character of its own.
(def %vd-utf8
  (fn (_ r i word count size)
    (let go ((k 0) (j 0) (acc ()))
      (def c (if (<= (+ k 2) count) (word r (+ i k) 2) 0))
      (def n (if (< c 0x80) 1 (if (< c 0x800) 2 3)))
      (def low (| 0x80 (& c 0x3F)))
      (def mid (& (>> c 6) 0x3F))
      (match
        ((if (= c 0) #t (>= (+ j n) size)) (reverse acc))
        ((= n 1) (go (+ k 2) (+ j 1) (pair c acc)))
        ((= n 2) (go (+ k 2) (+ j 2) (pair low (pair (| 0xC0 mid) acc))))
        (#t (go (+ k 2) (+ j 3) (pair low (pair (| 0x80 mid) (pair (| 0xE0 (>> c 12)) acc)))))))))

; volume_id_set_label_unicode16
(def %vd-label16
  (fn (_ r i word count)
    (def bs (%vd-utf8 r i word count (+ %vd-label-size 1)))
    (if (null? bs) "" (bytes->str bs))))

; volume_id_set_uuid: BYTES in hex by DIGITS, a dash before each index in
; DASHES; "" where every byte is 0
(def %vd-hex
  (fn (_ bytes digits dashes)
    (def zero? (let go ((bs bytes)) (if (null? bs) #t (if (= (first bs) 0) (go (rest bs)) #f))))
    (if zero? ""
      (let go ((bs bytes) (k 0) (ds dashes) (acc ()))
        (match
          ((null? bs) (bytes->str (reverse acc)))
          ((if (null? ds) #f (= k (first ds))) (go bs k (rest ds) (pair 45 acc)))
          (#t
            (go (rest bs) (+ k 1) ds
              (pair (byte-at digits (& (first bs) 15))
                (pair (byte-at digits (>> (first bs) 4)) acc)))))))))

(def %vd-dce (fn (_ bytes) (%vd-hex bytes "0123456789abcdef" (list 4 6 8 10))))
(def %vd-dos (fn (_ r i) (%vd-hex (reverse (%vd-bytes r i 4)) "0123456789ABCDEF" (list 2))))
(def %vd-serial (fn (_ r i) (%vd-hex (reverse (%vd-bytes r i 8)) "0123456789ABCDEF" ())))

; --- the probes that match a mark and copy ------------------------------------

; TYPE where one of MARKS stands at MARK-AT in the LEN bytes at OFF, with the
; label of LABEL-LEN bytes at LABEL-AT and the UUID at UUID-AT, each nil for none
(def %vd-plain
  (fn (_ type off len mark-at marks label-at label-len uuid-at)
    (fn (_ v)
      (def r (%vd-at v off len))
      (if (if (null? r) #t (not (%vd-any-mark? r mark-at marks))) ()
        (list type
          (if (null? label-at) "" (%vd-label r label-at label-len))
          (if (null? uuid-at) "" (%vd-dce (%vd-bytes r uuid-at 16))))))))

(def %vd-lfs (%vd-plain "littlefs" 0x10 0x20 0x18 (list "littlefs") () () ()))
(def %vd-squashfs (%vd-plain "squashfs" 0 0x200 0 (list "sqsh" "hsqs" "shsq" "qshs") () () ()))
(def %vd-erofs (%vd-plain "erofs" 1024 128 0 (list (list 0xE2 0xE1 0xF5 0xE0)) 64 16 48))
(def %vd-xfs (%vd-plain "xfs" 0 0x200 0 (list "XFSB") 108 12 32))
(def %vd-bcache
  (%vd-plain "bcache" 0x1000 2256 24
    (list (list 0xC6 0x85 0x73 0xF6 0x4E 0x1A 0x45 0xCA 0x82 0x65 0xF5 0x7F 0x48 0xBA 0x6D 0x81))
    72 32 40))
(def %vd-jfs (%vd-plain "jfs" 0x8000 0x200 0 (list "JFS1") 152 16 136))
(def %vd-cramfs (%vd-plain "cramfs" 0 0x200 0 (list (list 0x45 0x3D 0xCD 0x28)) 48 16 ()))
(def %vd-romfs (%vd-plain "romfs" 0 0x200 0 (list "-rom") 16 %vd-label-size ()))
(def %vd-ocfs2 (%vd-plain "ocfs2" 0x2000 0x200 0 (list "OCFSV2") 272 64 336))
(def %vd-ubifs (%vd-plain "ubifs" 0 128 0 (list (list 0x31 0x18 0x10 0x06)) () () 108))

; --- the probes before the buffer is filled -----------------------------------

; the 0.90 superblock, in the last whole 64 KiB but one of a device of SIZE
; bytes; the first word of its UUID stands apart from the other three
(def %vd-raid
  (fn (_ v size)
    (if (< size 0x10000) ()
      (let ((r (%vd-at v (- (- size (% size 0x10000)) 0x10000) 0x800)))
        (if (if (null? r) #t (not (%vd-mark? r 0 (list 0xFC 0x4E 0x2B 0xA9)))) ()
          (list "linux_raid_member" ""
            (%vd-dce (append (%vd-bytes r 20 4) (%vd-bytes r 52 12)))))))))

(def %vd-luks
  (fn (_ v)
    (def r (%vd-at v 0 592))
    (if (not (%vd-mark? r 0 (list 0x4C 0x55 0x4B 0x53 0xBA 0xBE))) ()
      (list "crypto_LUKS" ""
        ; the text as it stands, up to a NUL
        (let go ((bs (%vd-bytes r 168 36)) (acc ()))
          (match
            ((if (null? bs) #t (= (first bs) 0)) (if (null? acc) "" (bytes->str (reverse acc))))
            (#t (go (rest bs) (pair (first bs) acc)))))))))

; get_attr_volume_id: where the volume's name stands among the COUNT directory
; entries of R, or nil
(def %vd-fat-name
  (fn (_ r count)
    (let go ((k 0))
      (def at (* k 32))
      (def lead (if (< k count) (%vd-byte r at) 0))
      (def attr (if (= lead 0) 0 (%vd-byte r (+ at 11))))
      (match
        ((= lead 0) ())
        ((= lead 0xE5) (go (+ k 1)))
        ((= (& attr 0x3F) 0x0F) (go (+ k 1)))
        ((not (= (& attr 0x18) 0x08)) (go (+ k 1)))
        ((not (= (+ (%vd-le r (+ at 20) 2) (%vd-le r (+ at 26) 2)) 0)) (go (+ k 1)))
        (#t at)))))

; a boot sector with no name of its kind in it, taken for FAT by its values
(def %vd-fat-guess?
  (fn (_ b)
    (def lead (%vd-byte b 0))
    (def spc (%vd-byte b 13))
    (def media (%vd-byte b 21))
    (match
      ((not (if (= lead 0xE9) #t (if (= lead 0xEB) (= (%vd-byte b 2) 0x90) #f))) #f)
      ((= (%vd-le b 26 2) 0) #f)
      ((if (= spc 0) #t (not (= (& spc (- spc 1)) 0))) #f)
      ((if (< media 0xF8) (not (= media 0xF0)) #f) #f)
      (#t (= (%vd-byte b 16) 2)))))

(def %vd-fat?
  (fn (_ b)
    (match
      ((%vd-mark? b 3 "NTFS") #f)
      ((%vd-any-mark? b 82 (list "MSWIN" "FAT32   ")) #t)
      ((%vd-any-mark? b 54 (list "FAT16   " "MSDOS" "FAT12   ")) #t)
      (#t (%vd-fat-guess? b)))))

; FAT's answer: the name found at AT in R, else the boot sector's at LABEL-AT,
; either passed over where it says it is no name
(def %vd-fat-answer
  (fn (_ b r at label-at serial-at)
    (def named? (fn (_ from i) (not (%vd-mark? from i "NO NAME    "))))
    (list "vfat"
      (match
        ((if (null? at) #f (named? r at)) (%vd-label r at 11))
        ((named? b label-at) (%vd-label b label-at 11))
        (#t ""))
      (%vd-dos b serial-at))))

(def %vd-fat-bare (list "vfat" "" ""))

; FAT32's root directory is a cluster chain, followed for at most 99 of them.
; START is the first data sector, FAT where the table starts, in bytes
(def %vd-fat32
  (fn (_ v b start fat ssz)
    (def spc (%vd-byte b 13))
    (def size (* spc ssz))
    (let go ((k 99) (cluster (%vd-le b 44 4)))
      (cu-sweep-tick! cu-sweep-lines)
      (def r (%vd-at v (* (+ start (* (%vd-u32 (- cluster 2)) spc)) ssz) size))
      (def at (if (null? r) () (%vd-fat-name r (ps-div size 32))))
      (def entry (if (if (null? r) #t (not (null? at))) () (%vd-at v (+ fat (* cluster 4)) size)))
      (def after (if (null? entry) 0 (% (%vd-le entry 0 4) 0x10000000)))
      (match
        ((null? r) %vd-fat-bare)
        ((not (null? at)) (%vd-fat-answer b r at 71 67))
        ((null? entry) %vd-fat-bare)
        ((if (= k 1) #t (if (< after 2) #t (> after 0x0FFFFFF6))) (%vd-fat-answer b () () 71 67))
        (#t (go (- k 1) after))))))

(def %vd-fat16
  (fn (_ v b start ssz)
    (def count (%vd-le b 17 2))
    (def r (%vd-at v (%vd-u32 (* start ssz)) (* count 32)))
    (if (null? r) %vd-fat-bare
      (%vd-fat-answer b r (%vd-fat-name r count) 43 39))))

(def %vd-fat-sector?
  (fn (_ ssz)
    (match
      ((= ssz 0x200) #t)
      ((= ssz 0x400) #t)
      ((= ssz 0x800) #t)
      (#t (= ssz 0x1000)))))

(def %vd-vfat
  (fn (_ v)
    (def b (%vd-at v 0 0x200))
    (def ssz (%vd-le b 11 2))
    (def spc (%vd-byte b 13))
    (match
      ((not (%vd-fat? b)) ())
      ((not (%vd-fat-sector? ssz)) ())
      ((= spc 0) ())
      (#t
        (let ((reserved (%vd-le b 14 2))
              (short (%vd-le b 19 2))
              (short-fat (%vd-le b 22 2)))
          (def sectors (if (= short 0) (%vd-le b 32 4) short))
          (def fats (%vd-u32 (* (if (= short-fat 0) (%vd-le b 36 4) short-fat) (%vd-byte b 16))))
          (def dirs (ps-div (+ (* (%vd-le b 17 2) 32) (- ssz 1)) ssz))
          (def start (%vd-u32 (+ reserved fats)))
          (def clusters (ps-div (%vd-u32 (- sectors (%vd-u32 (+ start dirs)))) spc))
          (if (> clusters 0xFFF4)
            (%vd-fat32 v b start (* reserved ssz) ssz)
            (%vd-fat16 v b start ssz)))))))

; the root directory's first 100 entries, for the label and the GUID that
; stands in for the serial number
(def %vd-exfat
  (fn (_ v)
    (def b (%vd-at v 0 111))
    (if (not (%vd-mark? b 3 "EXFAT   ")) ()
      (let ((ssz (<< 1 (& (%vd-byte b 0x6C) 31))))
        (def csz (%vd-u32 (* ssz (<< 1 (& (%vd-byte b 0x6D) 31)))))
        (def root
          (+ (%vd-u32 (* (%vd-le b 0x58 4) ssz))
             (%vd-u32 (* (%vd-u32 (- (%vd-le b 0x60 4) 2)) csz))))
        (let go ((k 0) (label ()) (guid ()))
          (def e
            (if (if (= k 100) #t (if (null? label) #f (not (null? guid)))) ()
              (%vd-at v (+ root (* k 32)) 32)))
          (def kind (if (null? e) 0 (%vd-byte e 0)))
          (match
            ((= kind 0)
              (list "exfat" (if (null? label) "" label)
                (if (if (null? guid) #t (string=? guid "")) (%vd-dos b 0x64) guid)))
            ((= kind 0x83) (go (+ k 1) (%vd-label16 e 2 %vd-le (* 2 (%vd-byte e 1))) guid))
            ((= kind 0xA0) (go (+ k 1) label (%vd-dce (%vd-bytes e 6 16))))
            (#t (go (+ k 1) label guid))))))))

; --- the probes of the filled buffer ------------------------------------------

; the signature ends a page of 4, 8 or 16 KiB
(def %vd-swap
  (fn (_ v)
    (let go ((page 0x1000))
      (def r (if (> page 0x4000) () (%vd-at v (- page 10) 10)))
      (match
        ((null? r) ())
        ((%vd-mark? r 0 "SWAP-SPACE") (list "swap" "" ""))
        ((%vd-any-mark? r 0 (list "SWAPSPACE2" "S1SUSPEND" "S2SUSPEND" "ULSUSPEND"))
          (let ((h (%vd-at v 0 1068)))
            (list "swap" (%vd-label h 1052 16) (%vd-dce (%vd-bytes h 1036 16)))))
        (#t (go (* page 2)))))))

; ext4 by HUGE_FILE or DIR_NLINK, EXTENTS or 64BIT; ext3 by its journal
(def %vd-ext
  (fn (_ v)
    (def r (%vd-at v 0x400 0x200))
    (if (not (%vd-mark? r 56 (list 0x53 0xEF))) ()
      (list
        (match
          ((not (= (+ (& (%vd-byte r 100) 0x28) (& (%vd-byte r 96) 0xC0)) 0)) "ext4")
          ((not (= (& (%vd-byte r 92) 4) 0)) "ext3")
          (#t "ext2"))
        (%vd-label r 120 16)
        (%vd-dce (%vd-bytes r 104 16))))))

; the superblock at 64 KiB and its copy at 64 MiB, both; the copy is read
(def %vd-btrfs
  (let ((copy (%vd-plain "btrfs" 0x4000000 555 64 (list "_BHRfS_M") 299 64 32)))
    (fn (_ v)
      (if (%vd-mark? (%vd-at v 0x10000 555) 64 "_BHRfS_M") (copy v) ()))))

; 3.5 has no label, 3.6 and JR and 4 have; 3.5 stood at 8 KiB as well
(def %vd-reiserfs
  (fn (_ v)
    (def r (%vd-at v 0x10000 0x200))
    (def named (fn (_ label uuid) (list "reiserfs" (%vd-label r label 16) (%vd-dce (%vd-bytes r uuid 16)))))
    (match
      ((%vd-mark? r 52 "ReIsErFs") (list "reiserfs" "" ""))
      ((%vd-any-mark? r 52 (list "ReIsEr2Fs" "ReIsEr3Fs")) (named 100 84))
      ((%vd-mark? r 0 "ReIsEr4") (named 36 20))
      ((%vd-mark? (%vd-at v 0x2000 0x200) 52 "ReIsErFs") (list "reiserfs" "" ""))
      (#t ()))))

(def %vd-nsr (list "NSR02" "NSR03"))

; the block size is how far off the second volume structure descriptor stands,
; or nil
(def %vd-udf-block
  (fn (_ v)
    (let go ((bs 0x800))
      (match
        ((>= bs 0x8000) ())
        ((= (%vd-byte (%vd-at v (+ 0x8000 bs) 0x800) 1) 0) (go (+ bs 0x800)))
        (#t bs)))))

(def %vd-udf-nsr?
  (fn (_ v bs)
    (let go ((k 0))
      (def r (if (= k 64) () (%vd-at v (+ 0x8000 (* k bs)) 0x800)))
      (match
        ((if (null? r) #t (= (%vd-byte r 1) 0)) #f)
        ((%vd-any-mark? r 1 %vd-nsr) #t)
        (#t (go (+ k 1)))))))

; the primary descriptor's label, its characters 8 or 16 bits by its first byte
(def %vd-udf-label
  (fn (_ r)
    (def bits (%vd-byte r 24))
    (match
      ((= bits 8) (%vd-label r 25 31))
      ((= bits 16) (%vd-label16 r 25 %vd-be 31))
      (#t ""))))

; from the anchor in block 256, the list of descriptors, for the primary one
(def %vd-udf-anchor
  (fn (_ v bs)
    (def a (%vd-at v (* 256 bs) 0x200))
    (match
      ((null? a) ())
      ((not (= (%vd-le a 0 2) 2)) (list "udf" "" ""))
      (#t
        (let ((count (ps-div (%vd-le a 16 4) bs)) (loc (%vd-le a 20 4)))
          (let go ((k 0))
            (cu-sweep-tick! cu-sweep-lines)
            (def at (%vd-u32 (+ loc k)))
            (def r (if (>= k count) () (%vd-at v (%vd-u32 (* at bs)) 0x200)))
            (def tag (if (null? r) 0 (%vd-le r 0 2)))
            (match
              ((>= k count) (list "udf" "" ""))
              ((null? r) ())
              ((if (= tag 0) #t (not (= (%vd-le r 12 4) at))) (list "udf" "" ""))
              ((= tag 1) (list "udf" (%vd-udf-label r) ""))
              (#t (go (+ k 1))))))))))

(def %vd-udf
  (fn (_ v)
    (if (not (%vd-any-mark? (%vd-at v 0x8000 0x200) 1
               (append %vd-nsr (list "BEA01" "BOOT2" "CD001" "CDW02" "TEA03")))) ()
      (let ((bs (%vd-udf-block v)))
        (if (if (null? bs) #t (not (%vd-udf-nsr? v bs))) ()
          (%vd-udf-anchor v bs))))))

; a Joliet descriptor's label over the primary one's, unless both start with
; the same 16 characters, where the primary's may be the longer
(def %vd-iso-label
  (fn (_ v primary)
    (let go ((k 0) (off 0x8800))
      (def r (if (= k 16) () (%vd-at v off 0x200)))
      (match
        ; busybox reads another kind again and again until its count is out
        ((if (null? r) #t (not (= (%vd-byte r 0) 2))) primary)
        ((%vd-any-mark? r 88 (list "%/@" "%/C" "%/E"))
          (let ((bs (%vd-utf8 r 40 %vd-be 32 64)))
            (if (if (>= (length bs) 16)
                  (if (>= (byte-len primary) 16)
                    (string=? (substring primary 0 16) (substring (bytes->str bs) 0 16)) #f) #f)
              primary
              (%vd-label-of bs 32))))
        (#t (go (+ k 1) (+ off 0x800)))))))

(def %vd-iso9660
  (fn (_ v)
    (def r (%vd-at v 0x8000 0x200))
    (match
      ((%vd-mark? r 1 "CD001") (list "iso9660" (%vd-iso-label v (%vd-label r 40 32)) ""))
      ((%vd-mark? r 9 "CDROM") (list "iso9660" "" ""))
      (#t ()))))

; hfs_set_uuid: a version 3 UUID, the MD5 of a fixed name and the finder's ID
(def %vd-hfs-uuid
  (fn (_ id)
    (if (string=? (%vd-hex id "0123456789abcdef" ()) "") ""
      (let go ((bs (cu-md5-bytes
                     (append (list 0xB3 0xE2 0x0F 0x39 0xF2 0x92 0x11 0xD6
                                   0x97 0xA4 0x00 0x30 0x65 0x43 0xEC 0xAC) id)))
               (k 0) (acc ()))
        (if (null? bs) (%vd-dce (reverse acc))
          (go (rest bs) (+ k 1)
            (pair (match
                    ((= k 6) (| 0x30 (& (first bs) 0x0F)))
                    ((= k 8) (| 0x80 (& (first bs) 0x3F)))
                    (#t (first bs)))
              acc)))))))

; the volume's block for block BLOCK of the file whose eight extents stand at
; 288 in the volume header R, or nil
(def %vd-hfs-block
  (fn (_ r block)
    (let go ((k 0) (left block))
      (def start (if (= k 8) 0 (%vd-be r (+ 288 (* k 8)) 4)))
      (def count (if (= k 8) 0 (%vd-be r (+ 292 (* k 8)) 4)))
      (match
        ((= count 0) ())
        ((< left count) (+ start left))
        (#t (go (+ k 1) (- left count)))))))

; whether R, a B-tree leaf, starts with a thread record whose parent is the
; root's
(def %vd-hfs-thread?
  (fn (_ r)
    (match
      ((= (%vd-be r 10 2) 0) #f)
      ((not (= (%vd-byte r 8) 0xFF)) #f)
      (#t (= (%vd-be r 16 4) 1)))))

; the root folder's name: the first record of the catalogue's first leaf
(def %vd-hfsplus-label
  (fn (_ v r)
    (def bs (%vd-be r 40 4))
    (def tree (%vd-at v (%vd-u32 (* (%vd-be r 288 4) bs)) 0x2000))
    (match
      ((null? tree) "")
      ((= bs 0) "")
      ((= (%vd-be tree 20 4) 0) "")
      (#t
        (let ((size (%vd-be tree 32 2)))
          (def block (%vd-hfs-block r (ps-div (%vd-u32 (* (%vd-be tree 24 4) size)) bs)))
          (def leaf (if (null? block) () (%vd-at v (%vd-u32 (* block bs)) size)))
          (match
            ((null? leaf) "")
            ((%vd-hfs-thread? leaf) (%vd-label16 leaf 22 %vd-be (* 2 (%vd-be leaf 20 2))))
            (#t "")))))))

; busybox looks for a wrapped HFS+ by the wrapper's own signature, so it knows
; none
(def %vd-hfs
  (fn (_ v)
    (def r (%vd-at v 0x400 0x200))
    (match
      ((%vd-any-mark? r 0 (list "H+" "HX"))
        (let ((uuid (%vd-hfs-uuid (%vd-bytes r 104 8))))
          (list "hfsplus" (%vd-hfsplus-label v r) uuid)))
      ((not (%vd-mark? r 0 "BD")) ())
      ((%vd-mark? r 124 "H+")
        (do (%vd-at v (+ (+ (* (%vd-be r 28 2) 512) 0x400)
                         (%vd-u32 (* (%vd-be r 126 2) (%vd-be r 20 4)))) 0x200)
            ()))
      (#t
        (let ((len (%vd-byte r 36)))
          (list "hfs" (if (< len 28) (%vd-label r 37 len) "")
            (%vd-hfs-uuid (%vd-bytes r 116 8))))))))

; version 1.0 has neither label nor UUID where the later ones have theirs
(def %vd-f2fs
  (fn (_ v)
    (def r (%vd-at v 0x400 0x47C))
    (match
      ((not (%vd-mark? r 0 (list 0x10 0x20 0xF5 0xF2))) ())
      ((%vd-mark? r 4 (list 1 0 0 0)) (list "f2fs" "" ""))
      (#t (list "f2fs" (%vd-label16 r 0x7C %vd-le %vd-label-size) (%vd-dce (%vd-bytes r 0x6C 16)))))))

; a type only for revision 2
(def %vd-nilfs
  (fn (_ v)
    (def r (%vd-at v 0x400 0xF8))
    (if (not (%vd-mark? r 6 (list 0x34 0x34))) ()
      (list (if (= (%vd-le r 0 4) 2) "nilfs2" ())
        (%vd-label r 0xA8 %vd-label-size) (%vd-dce (%vd-bytes r 0x98 16))))))

; the $VOLUME_NAME among the attributes of the SIZE-byte $Volume record R; the
; last one counts
(def %vd-ntfs-name
  (fn (_ r size)
    (let go ((at (%vd-le r 20 2)) (label ""))
      (def type (%vd-le r at 4))
      (def len (%vd-le r (+ at 4) 4))
      (def after (+ at len))
      (match
        ((if (= len 0) #t (if (>= after size) #t (= type (- %vd-two32 1)))) label)
        ((= type 0x60)
          (let ((n (%vd-le r (+ at 16) 4)))
            (go after
              (%vd-label16 r (+ at (%vd-le r (+ at 20) 2)) %vd-le
                (if (> n %vd-label-size) %vd-label-size n)))))
        (#t (go after label))))))

; $Volume is the MFT's fourth record; a record's size is a count of clusters,
; or a power of two by its negative
(def %vd-ntfs
  (fn (_ v)
    (def b (%vd-at v 0 0x200))
    (if (not (%vd-mark? b 3 "NTFS")) ()
      (let ((cluster (* (%vd-byte b 13) (%vd-le b 11 2))) (n (%vd-byte b 64)))
        (def size (if (< n 128) (* n cluster) (<< 1 (& (- 256 n) 31))))
        (def r
          (if (= size 0) ()
            (%vd-at v (%vd-u64 (+ (* (%vd-le b 48 8) cluster) (%vd-u32 (* 3 size)))) size)))
        (list "ntfs"
          (if (if (null? r) #t (not (%vd-mark? r 0 "FILE"))) "" (%vd-ntfs-name r size))
          (%vd-serial b 72))))))

; TYPE where MAGIC, either way about, stands MAGIC-AT past one of the three
; block sizes, SKEW further on, with a name of six bytes at NAME-AT
(def %vd-sysv-at
  (fn (_ v type magic skew magic-at name-at)
    (let go ((off 0x200))
      (def r (if (> off 0x800) () (%vd-at v (+ off skew) 0x200)))
      (match
        ((null? r) ())
        ((%vd-any-mark? r magic-at (list magic (reverse magic))) (list type (%vd-label r name-at 6) ""))
        (#t (go (* off 2)))))))

(def %vd-sysv
  (fn (_ v)
    (def r (%vd-sysv-at v "sysv" (list 0xFD 0x18 0x7E 0x20) 0 504 440))
    (if (null? r) (%vd-sysv-at v "xenix" (list 0x00 0x2B 0x55 0x44) 0x18 1016 632) r)))

(def %vd-minix
  (fn (_ v)
    (def r (%vd-at v 0x400 0x200))
    (if (if (%vd-any-mark? r 16 (list (list 0x7F 0x13) (list 0x8F 0x13) (list 0x68 0x24) (list 0x78 0x24))) #t
          (%vd-mark? r 24 (list 0x5A 0x4D)))
      (list "minix" "" "")
      ())))

; --- volume_id_probe_all ------------------------------------------------------

(def %vd-first-probes
  (list %vd-luks %vd-vfat %vd-exfat %vd-lfs %vd-squashfs %vd-erofs %vd-xfs %vd-bcache))
(def %vd-filled-probes
  (list %vd-swap %vd-ext %vd-btrfs %vd-reiserfs %vd-jfs %vd-udf %vd-iso9660 %vd-hfs %vd-f2fs
        %vd-nilfs %vd-ntfs %vd-cramfs %vd-romfs %vd-sysv %vd-minix %vd-ocfs2 %vd-ubifs))

(def %vd-try
  (fn (self v probes)
    (if (null? probes) ()
      (let ((got ((first probes) v)))
        (if (null? got) (self v (rest probes)) got)))))

(def %vd-probe
  (fn (_ v size)
    (def raid (if (= size 0) () (%vd-raid v size)))
    (def early (if (null? raid) (%vd-try v %vd-first-probes) raid))
    (if (not (null? early)) early
      (do (%vd-at v 0 %vd-sb-size)
          (%vd-try v %vd-filled-probes)))))

; BLKGETSIZE64 of FD, 0 where it is no block device
(def %vd-device-size
  (fn (_ fd)
    (def buf (inet-zeros 8))
    (if (= (cu-fs-ioctl fd cu-blk-getsize64 buf) 0) (cu-ull-value (cu-ptr-ref (cu-str->ptr buf) 0 8)) 0)))

; get_label_uuid: (TYPE LABEL UUID) for the volume at PATH, a device or a file,
; or nil where it does not open or nothing is known of it
(def cu-volume-id
  (fn (_ path)
    (def fd (File open path (lit rdonly)))
    (if (< fd 0) ()
      (let ((got (guard (e (if (eq? (cu-err-label e) (lit volume-none)) () (error e)))
                   (%vd-probe (%vd-open fd) (%vd-device-size fd)))))
        (file-close fd)
        (if (if (null? got) #t (if (null? (first got)) (string=? (%str-concat (rest got)) "") #f)) () got)))))

; the entries (PATH TYPE LABEL UUID) of those of PATHS that hold a known volume
(def cu-volumes-of
  (fn (_ paths)
    (let go ((ps paths) (acc ()))
      (if (null? ps) (reverse acc)
        (do (cu-sweep-tick! cu-sweep-lines)
            (let ((got (cu-volume-id (first ps))))
              (go (rest ps) (if (null? got) acc (pair (pair (first ps) got) acc)))))))))

; --- the devices under /dev ---------------------------------------------------

(def %vd-warn
  (fn (_ applet path errno)
    (file-write 2 (%str-concat (list applet ": " path ": " (libc-strerror errno) "\n")))))

; uuidcache_check_device: a block device but a floppy (major 2), or a UBI
; character device; a link to one is none
(def %vd-device?
  (fn (_ path type name)
    (match
      ((eq? type (lit block))
        (not (= (cu-dev-major (cu-stat-get (file-lstat-full path) (lit rdev))) 2)))
      ((eq? type (lit char)) (if (>= (byte-len name) 3) (string=? (substring name 0 3) "ubi") #f))
      (#t #f))))

; recursive_action: PATH's devices put before ACC, last first, a directory
; walked in readdir's order; what cannot be read is said under APPLET's name.
; busybox has a directory open while it looks at the entries, and here it is
; closed by then: macOS's /dev/fd lists that descriptor, and the lstat of it
; is EBADF (9, sys/errno.h), which no other path gives and nothing is said of
(def %vd-walk
  (fn (self applet path name acc)
    (def type (cu-lstat-type path))
    (cu-sweep-tick! cu-sweep-lines)
    (match
      ((number? type) (do (when (not (= type 9)) (%vd-warn applet path type)) acc))
      ((not (eq? type (lit dir))) (if (%vd-device? path type name) (pair path acc) acc))
      (#t
        (let ((fd (File open path (list (lit rdonly) (lit directory)))))
          (if (< fd 0) (do (%vd-warn applet path (Err errno-of fd)) acc)
            (do (file-close fd)
                (let go ((ns (cu-readdir path)) (acc acc))
                  (match
                    ((null? ns) acc)
                    ((if (string=? (first ns) ".") #t (string=? (first ns) "..")) (go (rest ns) acc))
                    (#t (go (rest ns) (self applet (cu-concat-path path (first ns)) (first ns) acc))))))))))))

; uuidcache_init: the entries of every device under /dev
(def cu-volumes
  (fn (_ applet) (cu-volumes-of (reverse (%vd-walk applet "/dev" "dev" ())))))
