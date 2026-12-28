; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/xatonum.x -- numbers as libbb's xatonum reads them
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; libbb/xatonum_template.c's xstrtoull_range_sfx at base 10, 0..ULLONG_MAX,
; with one of libbb/xatonum.c's suffix tables: what xatoull_sfx(s,
; kmg_i_suffixes) and xatoull_sfx(s, kMG_suffixes) answer; and xatou, the
; same over unsigned int with no suffixes.  The count is kept as the bits
; of an unsigned long long in a 64-bit word, so a value past 2^63-1 is the
; negative number C reads in an off_t.

(module coreutils/xatonum)

(import coreutils/prims byte-at byte-len cu-int->str cu-member-s? substring)

(def %xn-two64 (* 0x100000000 0x100000000))
(def %xn-ullong-max (- %xn-two64 1))
(def %xn-llong-max 0x7FFFFFFFFFFFFFFF)

; kmg_i_suffixes, libbb/xatonum.c
(def %xn-kmg-i
  (list (pair (list "KiB" "kiB" "K" "k") 1024)
        (pair (list "MiB" "miB" "M" "m") 1048576)
        (pair (list "GiB" "giB" "G" "g") 1073741824)
        (pair (list "KB") 1000)
        (pair (list "MB") 1000000)
        (pair (list "GB") 1000000000)))

; kMG_suffixes, libbb.h: cwbkMG_suffixes from its kB on, libbb/xatonum.c
(def %xn-kmg
  (list (pair (list "kB" "kD" "KB" "KD") 1000)
        (pair (list "k" "K") 1024)
        (pair (list "MB" "MD") 1000000)
        (pair (list "M") 1048576)
        (pair (list "GB" "GD") 1000000000)
        (pair (list "G") 1073741824)))

; the multiplier TAIL names in the suffix table TABLE: 1 for none, nil
; where no suffix is TAIL
(def %xn-scale
  (fn (_ tail table)
    (if (= (byte-len tail) 0) 1
      (let go ((ss table))
        (match
          ((null? ss) ())
          ((cu-member-s? tail (first (first ss))) (rest (first ss)))
          (#t (go (rest ss))))))))

(def %xn-digit? (fn (_ c) (if (>= c 48) (<= c 57) #f)))

; where the digits S starts with end
(def %xn-digits-end
  (fn (_ s)
    (def n (byte-len s))
    (let go ((i 0)) (if (if (< i n) (%xn-digit? (byte-at s i)) #f) (go (+ i 1)) i))))

; the count S's first END bytes spell
(def %xn-digits-value
  (fn (_ s end)
    (let go ((i 0) (acc 0))
      (if (< i end) (go (+ i 1) (+ (* acc 10) (- (byte-at s i) 48))) acc))))

(def %xn-invalid
  (fn (_ s) (Err make (lit number) (%str-concat (list "invalid number '" s "'")) ())))

; S's count under the suffix table TABLE, as a 64-bit word's bits, or the
; Err libbb would die with: no sign, no leading space and at least one
; digit, then a suffix or nothing.  strtoull's overflow is an invalid
; number; a suffix that carries the count past ULLONG_MAX is out of range.
(def %xn-xatoull-sfx
  (fn (_ s table)
    (def n (byte-len s))
    (def end (%xn-digits-end s))
    (def v (%xn-digits-value s end))
    (def scale (%xn-scale (substring s end n) table))
    (match
      ((if (= end 0) #t (if (> v %xn-ullong-max) #t (null? scale)))
        (%xn-invalid s))
      ((> (* v scale) %xn-ullong-max)
        (Err make (lit number)
          (%str-concat (list "number " s " is not in 0.." (cu-int->str %xn-ullong-max) " range")) ()))
      (#t (cu-ull-bits (* v scale))))))

; xatoull_sfx(S, kmg_i_suffixes)
(def cu-xatoull-kmg (fn (_ s) (%xn-xatoull-sfx s %xn-kmg-i)))

; xatoull_sfx(S, kMG_suffixes)
(def cu-xatoull-kMG (fn (_ s) (%xn-xatoull-sfx s %xn-kmg)))

(def %xn-uint-max (- (* 0x10000 0x10000) 1))

; S's count as xatou reads it, or the Err libbb would die with: digits and
; nothing more, no sign and no leading space.  Past UINT_MAX is strtoul's
; ERANGE, an invalid number, as the range xatou checks is the whole type.
(def cu-xatou
  (fn (_ s)
    (def end (%xn-digits-end s))
    (def v (%xn-digits-value s end))
    (if (if (= end 0) #t (if (< end (byte-len s)) #t (> v %xn-uint-max)))
      (%xn-invalid s)
      v)))

; the 64-bit word holding unsigned V
(def cu-ull-bits (fn (_ v) (if (> v %xn-llong-max) (- v %xn-two64) v)))

; the unsigned count the 64-bit word W holds
(def cu-ull-value (fn (_ w) (if (< w 0) (+ w %xn-two64) w)))

; the unsigned decimal of the 64-bit word W, as %llu prints it
(def cu-ull->str (fn (_ w) (cu-int->str (cu-ull-value w))))

; the 64-bit word holding A - B, both 64-bit words, wrapped as uint64_t
; arithmetic wraps
(def cu-ull-sub
  (fn (_ a b)
    (def d (- (cu-ull-value a) (cu-ull-value b)))
    (cu-ull-bits (if (< d 0) (+ d %xn-two64) d))))

; xatoull(S): no suffix
(def cu-xatoull (fn (_ s) (%xn-xatoull-sfx s ())))
