; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/blkdiscard.x -- blkdiscard: a block device's sectors discarded
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/blkdiscard.c: DEVICE, opened O_RDWR|O_EXCL, is given the
; BLKDISCARD ioctl (BLKSECDISCARD under -s) over a range of two u64s: the
; offset (-o, 0 unless given) and the length (-l, else the device's size
; by BLKGETSIZE64 less the offset, wrapping as uint64_t does), each read
; as xatoull_sfx reads it with kMG_suffixes.  -f is taken and does
; nothing.  Darwin has none of the requests; there each answers ENOTTY.

(module coreutils/blkdiscard)

(import coreutils/cli cu-opts cu-usage)
(import coreutils/inet inet-set! inet-zeros)
(import coreutils/fsioctl cu-blk-discard cu-blk-getsize64 cu-blk-secdiscard cu-fs-ioctl)
(import coreutils/prims cu-err-label cu-ptr-ref cu-str->ptr file-close file-write libc-strerror
  string-append)
(import coreutils/xatonum cu-ull-sub cu-xatoull-kMG)

(def %bd-die
  (fn (_ msg)
    (do (file-write 2 (%str-concat (list "blkdiscard: " msg "\n")))
        (Err raise (lit blkdiscard) msg ()))))

; S as xatoull_sfx(S, kMG_suffixes) reads it; a word it refuses is said
(def %bd-number
  (fn (_ s)
    (let ((n (cu-xatoull-kMG s)))
      (if (Err err? n) (%bd-die (Err text n)) n))))

(def %bd-run
  (fn (_ o dev)
    (def fd (File open dev (list (lit rdwr) (lit excl))))
    (when (< fd 0)
      (%bd-die (%str-concat (list "can't open '" dev "': " (libc-strerror (Err errno-of fd))))))
    (def offset (%bd-number (let ((s (Opts value o "-o"))) (if (null? s) "0" s))))
    (def length
      (let ((s (Opts value o "-l")))
        (if (not (null? s)) (%bd-number s)
          (let ((size (inet-zeros 8)))
            (def e (cu-fs-ioctl fd cu-blk-getsize64 size))
            (when (not (= e 0)) (%bd-die (string-append "BLKGETSIZE64: " (libc-strerror e))))
            (cu-ull-sub (cu-ptr-ref (cu-str->ptr size) 0 8) offset)))))
    (def range (inet-zeros 16))
    (inet-set! range 0 offset 8)
    (inet-set! range 8 length 8)
    (def secure (Opts on? o "-s"))
    (def e (cu-fs-ioctl fd (if secure cu-blk-secdiscard cu-blk-discard) range))
    (when (not (= e 0))
      (%bd-die (%str-concat (list dev ": " (if secure "BLKSECDISCARD" "BLKDISCARD") " failed: "
                                  (libc-strerror e)))))
    (file-close fd)
    0))

(def cu-blkdiscard
  (fn (_ argv stdin-thunk)
    (let ((o (cu-opts "blkdiscard" argv)))
      (def ops (Opts operands o))
      (if (if (null? ops) #t (not (null? (rest ops))))
        (cu-usage "blkdiscard")
        (guard (e (if (eq? (cu-err-label e) (lit blkdiscard)) 1 (error e)))
          (%bd-run o (first ops)))))))
