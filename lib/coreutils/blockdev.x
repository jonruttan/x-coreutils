; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/blockdev.x -- blockdev: a block device's ioctls by name
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; util-linux/blockdev.c: OPTION BLOCKDEV, read by hand -- one --name from
; bdcmd_names, the number --setbsz and --setra take (xatoi_positive), then
; the one device, opened O_RDONLY.  The name's ioctl is given a u64 on the
; stack, 1 for --setro, the number for --setbsz, 0 otherwise (--setra's
; number goes by value), and what the kernel left there is printed as the
; name's type reads it: an int, an unsigned long or a u64, --getsz's
; shifted down to 512-byte sectors.  Darwin has none of the requests;
; there each answers ENOTTY.

(module coreutils/blockdev)

(import coreutils/cli cu-usage)
(import coreutils/fsioctl cu-blk-bszget cu-blk-bszset cu-blk-flsbuf cu-blk-getsize
  cu-blk-getsize64 cu-blk-raget cu-blk-raset cu-blk-roget cu-blk-roset cu-blk-rrpart
  cu-blk-sszget cu-fs-ioctl)
(import coreutils/inet inet-set! inet-zeros)
(import coreutils/prims byte-len cu-err-label cu-int->str cu-ptr-ref cu-str->ptr file-close file-write
  libc-strerror string-append string=? substring)
(import coreutils/strings cu-range-number)
(import coreutils/xatonum cu-ull->str)

; bdcmd_names with bdcmd_ioctl and bdcmd_flags: each name, its request, the
; type its value is read as (nil for one that prints nothing)
(def %bk-cmds
  (list (list "setro" cu-blk-roset ())
        (list "setrw" cu-blk-roset ())
        (list "getro" cu-blk-roget (lit int))
        (list "getss" cu-blk-sszget (lit int))
        (list "getbsz" cu-blk-bszget (lit int))
        (list "setbsz" cu-blk-bszset ())
        (list "getsz" cu-blk-getsize64 (lit sectors))
        (list "getsize" cu-blk-getsize (lit ulong))
        (list "getsize64" cu-blk-getsize64 (lit u64))
        (list "getra" cu-blk-raget (lit ulong))
        (list "setra" cu-blk-raset ())
        (list "flushbufs" cu-blk-flsbuf ())
        (list "rereadpt" cu-blk-rrpart ())))

(def %bk-usage (fn (_) (Err raise (lit blockdev-usage) "" ())))

(def %bk-die
  (fn (_ msg)
    (do (file-write 2 (%str-concat (list "blockdev: " msg "\n")))
        (Err raise (lit blockdev) msg ()))))

; find_cmd: the row --NAME names, or the usage
(def %bk-find
  (fn (_ word)
    (def name (if (if (>= (byte-len word) 2) (string=? (substring word 0 2) "--") #f)
                (substring word 2 (byte-len word)) ()))
    (let go ((cs %bk-cmds))
      (match
        ((if (null? name) #t (null? cs)) (%bk-usage))
        ((string=? (first (first cs)) name) (first cs))
        (#t (go (rest cs)))))))

; S as xatoi_positive reads it; a word it refuses is said by then
(def %bk-number
  (fn (_ s)
    (let ((n (cu-range-number "blockdev" s 0 0x7FFFFFFF)))
      (if (null? n) (Err raise (lit blockdev) s ()) n))))

; the stack's u64 as KIND reads it: an int sign-extended, an unsigned long
; of the platform's width, a u64, or a u64 in 512-byte sectors
(def %bk-text
  (fn (_ buf kind)
    (def p (cu-str->ptr buf))
    (match
      ((eq? kind (lit int))
        (let ((v (& (cu-ptr-ref p 0 4) 0xFFFFFFFF)))
          (cu-int->str (if (> v 0x7FFFFFFF) (- v 0x100000000) v))))
      ((eq? kind (lit ulong))
        (if (= %word-size 8) (cu-ull->str (cu-ptr-ref p 0 8))
          (cu-int->str (& (cu-ptr-ref p 0 4) 0xFFFFFFFF))))
      ((eq? kind (lit sectors))
        (cu-int->str (& (>> (cu-ptr-ref p 0 8) 9) 0x7FFFFFFFFFFFFF)))
      (#t (cu-ull->str (cu-ptr-ref p 0 8))))))

(def %bk-run
  (fn (_ argv)
    (when (if (null? argv) #t (null? (rest argv))) (%bk-usage))
    (def cmd (%bk-find (first argv)))
    (def name (first cmd))
    (def user? (if (string=? name "setbsz") #t (string=? name "setra")))
    (def value
      (match
        (user? (%bk-number (first (rest argv))))
        ((string=? name "setro") 1)
        (#t 0)))
    (def ops (if user? (rest (rest argv)) (rest argv)))
    (when (if (null? ops) #t (not (null? (rest ops)))) (%bk-usage))
    (def dev (first ops))
    (def fd (File open dev (lit rdonly)))
    (when (< fd 0)
      (%bk-die (%str-concat (list "can't open '" dev "': " (libc-strerror (Err errno-of fd))))))
    (def buf (inet-zeros 8))
    (inet-set! buf 0 value 8)
    ; BLKRASET takes the value itself, not a pointer to it
    (def e (cu-fs-ioctl fd (first (rest cmd)) (if (string=? name "setra") value buf)))
    (when (not (= e 0)) (%bk-die (%str-concat (list dev ": " (libc-strerror e)))))
    (def kind (first (rest (rest cmd))))
    (unless (null? kind) (file-write 1 (string-append (%bk-text buf kind) "\n")))
    (file-close fd)
    0))

(def cu-blockdev
  (fn (_ argv stdin-thunk)
    (guard (e (match
                ((eq? (cu-err-label e) (lit blockdev-usage)) (cu-usage "blockdev"))
                ((eq? (cu-err-label e) (lit blockdev)) 1)
                (#t (error e))))
      (%bk-run argv))))
