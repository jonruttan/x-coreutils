; # x-coreutils -- the small tools, as applets
;
; ## lib/coreutils/chattr.x -- chattr: a file's ext2 attributes changed
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; e2fsprogs/chattr.c.  The words before the first FILE are read by hand,
; not by getopt: each starts with -, + or =, and its letters are attributes
; to remove, add or set.  In a - word R, V, f, v and p are options instead,
; v and p each taking the next word as their number.  Every FILE is then
; given its version, project ID and flags; a FILE that fails is said and
; passed over, and the status is 0.

(module coreutils/chattr)

(import coreutils/cli cu-usage)
(import coreutils/fsioctl cu-fs-attrs cu-fs-dirsync cu-fs-getflags cu-fs-getxattr
  cu-fs-ioctl cu-fs-setflags cu-fs-setversion cu-fs-setxattr)
(import coreutils/inet inet-set! inet-zeros)
(import coreutils/prims byte-at byte-len cu-err-label cu-ptr-ref cu-str->ptr
  cu-sweep-steps cu-sweep-tick! file-close file-list-dir file-write filter libc-strerror
  string-append)
(import coreutils/xatonum cu-xatou)

; the OPT_ bits of chattr.c
(def %ch-add 1)
(def %ch-rem 2)
(def %ch-set 4)
(def %ch-set-ver 8)
(def %ch-set-proj 16)

; the state a run carries, as chattr.c's struct globals: version, the
; attributes to add, those to remove, the OPT_ bits, project ID, -R
(def %ch-version 0)
(def %ch-af 1)
(def %ch-rf 2)
(def %ch-flags 3)
(def %ch-projid 4)
(def %ch-recursive 5)

(def %ch-or! (fn (_ g at bits) (vec-set! g at (| (vec-ref g at) bits))))

(def %ch-usage (fn (_) (Err raise (lit chattr-usage) "" ())))

(def %ch-die
  (fn (_ msg)
    (do (file-write 2 (%str-concat (list "chattr: " msg "\n")))
        (Err raise (lit chattr) msg ()))))

(def %ch-warn
  (fn (_ msg) (file-write 2 (%str-concat (list "chattr: " msg "\n")))))

(def %ch-number
  (fn (_ s) (let ((n (cu-xatou s))) (if (Err err? n) (%ch-die (Err text n)) n))))

; the bit letter C names: e2attr_flags_sname_chattr starts past s
(def %ch-flag-of
  (fn (_ c)
    (let go ((as (rest cu-fs-attrs)))
      (match
        ((null? as) (%ch-usage))
        ((= (first (first as)) c) (rest (first as)))
        (#t (go (rest as)))))))

(def %ch-modifier?
  (fn (_ w)
    (if (> (byte-len w) 0)
      (let ((c (byte-at w 0))) (if (= c #\-) #t (if (= c #\+) #t (= c #\=))))
      #f)))

; decode_arg: WS's first word read into G; the words after it, past any v
; and p took
(def %ch-decode
  (fn (_ ws g)
    (def arg (first ws))
    (def n (byte-len arg))
    (def rem? (= (byte-at arg 0) #\-))
    (when (= (byte-at arg 0) #\+) (%ch-or! g %ch-flags %ch-add))
    (when (= (byte-at arg 0) #\=) (%ch-or! g %ch-flags %ch-set))
    (let go ((i 1) (more (rest ws)))
      (if (>= i n) more
        (let ((c (byte-at arg i)))
          (match
            ((if rem? (= c #\R) #f) (do (vec-set! g %ch-recursive #t) (go (+ i 1) more)))
            ((if rem? (if (= c #\V) #t (= c #\f)) #f) (go (+ i 1) more))
            ((if rem? (if (= c #\v) #t (= c #\p)) #f)
              (if (null? more) (%ch-usage)
                (do (if (= c #\v)
                      (do (vec-set! g %ch-version (%ch-number (first more)))
                          (%ch-or! g %ch-flags %ch-set-ver))
                      (do (vec-set! g %ch-projid (%ch-number (first more)))
                          (%ch-or! g %ch-flags %ch-set-proj)))
                    (go (+ i 1) (rest more)))))
            (#t
              (do (when rem? (%ch-or! g %ch-flags %ch-rem))
                  (%ch-or! g (if rem? %ch-rf %ch-af) (%ch-flag-of c))
                  (go (+ i 1) more)))))))))

(def %ch-type
  (fn (_ st)
    (let ((e (filter (fn (_ kv) (eq? (first kv) (lit file-type))) st)))
      (if (null? e) () (rest (first e))))))

(def %ch-fails
  (fn (_ what name e) (%ch-warn (%str-concat (list what " on " name ": " (libc-strerror e))))))

(def %ch-u32 (fn (_ buf) (cu-ptr-ref (cu-str->ptr buf) 0 4)))

; the version, project ID and flags G names, on the open FD of NAME, a TYPE
(def %ch-apply
  (fn (_ fd name type g)
    (def opts (vec-ref g %ch-flags))
    (unless (= (& opts %ch-set-ver) 0)
      (let ((v (inet-zeros 8)))
        (inet-set! v 0 (vec-ref g %ch-version) 4)
        (let ((e (cu-fs-ioctl fd cu-fs-setversion v)))
          (unless (= e 0) (%ch-fails "setting version" name e)))))
    (unless (= (& opts %ch-set-proj) 0)
      (let ((x (inet-zeros 28)))
        (let ((e (cu-fs-ioctl fd cu-fs-getxattr x)))
          (if (not (= e 0)) (%ch-fails "getting project ID" name e)
            (do (inet-set! x 12 (vec-ref g %ch-projid) 4)
                (let ((e2 (cu-fs-ioctl fd cu-fs-setxattr x)))
                  (unless (= e2 0) (%ch-fails "setting project ID" name e2))))))))
    (def buf (inet-zeros 8))
    (def got
      (if (= (& opts %ch-set) 0)
        (let ((e (cu-fs-ioctl fd cu-fs-getflags buf)))
          (if (not (= e 0)) (do (%ch-fails "getting flags" name e) ())
            (let ((f (%ch-u32 buf)))
              (def kept (| (- f (& f (vec-ref g %ch-rf))) (vec-ref g %ch-af)))
              (if (eq? type (lit dir)) kept (- kept (& kept cu-fs-dirsync))))))
        (vec-ref g %ch-af)))
    (unless (null? got)
      (do (inet-set! buf 0 got 4)
          (let ((e (cu-fs-ioctl fd cu-fs-setflags buf)))
            (unless (= e 0) (%ch-fails "setting flags" name e)))))))

; concat_path_file: DIR and N with one / between
(def %ch-join
  (fn (_ dir n)
    (def k (byte-len dir))
    (if (if (> k 0) (= (byte-at dir (- k 1)) #\/) #f)
      (string-append dir n)
      (%str-concat (list dir "/" n)))))

; change_attributes: NAME given G, and under -R what a directory holds
(def %ch-change
  (fn (self name g)
    (cu-sweep-tick! cu-sweep-steps)
    ; a failed lstat's errno, for the C library's own text of it, as
    ; perror gives
    (def st (guard (e (Assoc get (lit errno) (e data))) (File lstat name)))
    (if (number? st)
      (%ch-warn (%str-concat (list "can't stat '" name "': " (libc-strerror st))))
      (let ((type (%ch-type st)))
        (when (if (eq? type (lit file)) #t (if (eq? type (lit link)) #t (eq? type (lit dir))))
          (let ((fd (File open name (list (lit rdonly) (lit nonblock) (lit noctty) (lit nofollow)))))
            (if (< fd 0)
              (%ch-warn (%str-concat (list "can't open '" name "': " (libc-strerror (Err errno-of fd)))))
              (do (%ch-apply fd name type g) (file-close fd))))
          (when (if (vec-ref g %ch-recursive) (eq? type (lit dir)) #f)
            (map (fn (_ n) (unless (if (string=? n ".") #t (string=? n "..")) (self (%ch-join name n) g)))
              (guard (_ ()) (file-list-dir name)))))))))

(def cu-chattr
  (fn (_ argv stdin-thunk)
    (def g (vec-build 6 (fn (_ i) (if (= i %ch-recursive) #f 0))))
    (guard (e (match
                ((eq? (cu-err-label e) (lit chattr-usage)) (cu-usage "chattr"))
                ((eq? (cu-err-label e) (lit chattr)) 1)
                (#t (error e))))
      (let go ((ws argv))
        (match
          ((null? ws) (%ch-usage))
          ((%ch-modifier? (first ws)) (go (%ch-decode ws g)))
          (#t
            (do (def opts (vec-ref g %ch-flags))
                (when (if (= (& opts %ch-set) 0) #f (not (= (& opts (| %ch-add %ch-rem)) 0)))
                  (%ch-die "= is incompatible with - and +"))
                (unless (= (& (vec-ref g %ch-rf) (vec-ref g %ch-af)) 0)
                  (%ch-die "can't set and unset a flag"))
                (when (= opts 0) (%ch-die "must use -v, -p, =, - or +"))
                (map (fn (_ name) (%ch-change name g)) ws)
                0)))))))
